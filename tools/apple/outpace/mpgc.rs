//! Single-use loopback transport for the tvOS player. No daemon or remote control API.
use crate::{ace_provider::AceProvider, provider::StreamProvider};
use ace_wire::identity::Identity;
use std::{
    sync::{
        atomic::{AtomicI32, Ordering},
        Arc,
    },
    time::Duration,
};
use tokio::{
    io::{AsyncReadExt, AsyncWriteExt},
    net::TcpListener,
    sync::oneshot,
    time::timeout,
};

pub struct Session {
    status: Arc<AtomicI32>,
    cancel: oneshot::Sender<()>,
}

fn has_video(buf: &[u8]) -> bool {
    // Look for a video PES start on the same transport PID twice, allowing adaptation fields.
    let mut previous = None;
    for packet in buf.chunks_exact(188) {
        if packet[0] != 0x47 || packet[1] & 0xc0 != 0x40 || packet[3] & 0x10 == 0 {
            continue;
        }
        let offset = if packet[3] & 0x20 == 0 {
            4
        } else {
            5 + packet[4] as usize
        };
        if offset + 4 > 188
            || packet[offset..offset + 3] != [0, 0, 1]
            || packet[offset + 3] & 0xf0 != 0xe0
        {
            continue;
        }
        let pid = (packet[1] & 31, packet[2]);
        if previous == Some(pid) {
            return true;
        }
        previous = Some(pid);
    }
    false
}

// Read ISO 639 descriptors from complete, single-packet program maps. Absence of
// a descriptor (or a fragmented PMT) must not be interpreted as Spanish.
fn audio_tag(buf: &[u8]) -> i32 {
    let mut other = false;
    for ts in buf.chunks_exact(188) {
        if ts[0] != 0x47 || ts[1] & 0xc0 != 0x40 || ts[3] & 0x10 == 0 {
            continue;
        }
        let p = if ts[3] & 0x20 == 0 {
            4
        } else {
            5 + ts[4] as usize
        };
        if p >= ts.len() {
            continue;
        }
        let Some(table) = ts.get(p + 1 + ts[p] as usize..) else {
            continue;
        };
        if table.len() < 16 || table[0] != 2 || table[1] & 0xf0 != 0xb0 {
            continue;
        }
        let length = |bytes: &[u8]| ((bytes[0] as usize & 15) << 8) + bytes[1] as usize;
        let size = 3 + length(&table[1..]);
        if size > table.len() || size < 16 {
            continue;
        }
        let mut i = 12 + length(&table[10..]);
        while i + 5 <= size - 4 {
            let end = i + 5 + length(&table[i + 3..]);
            if end > size - 4 {
                break;
            }
            if matches!(table[i], 3 | 4 | 15 | 17 | 129 | 135 | 6) {
                let mut d = i + 5;
                while d + 2 <= end {
                    let next = d + 2 + table[d + 1] as usize;
                    if next > end {
                        break;
                    }
                    if table[d] == 10 {
                        for code in table[d + 2..next].chunks_exact(4) {
                            match &code[..3] {
                                b"spa" | b"esp" => return 2,
                                b"und" | b"mul" | b"qaa" => (),
                                _ => other = true,
                            }
                        }
                    }
                    d = next;
                }
            }
            i = end;
        }
    }
    if other {
        0
    } else {
        1
    }
}

async fn serve(cid: String, token: String, status: Arc<AtomicI32>) -> Option<()> {
    let provider = AceProvider::new(Arc::new(Identity::generate()), 0).with_seeding_enabled(false);
    let mut source = timeout(Duration::from_secs(60), async {
        let mut src = provider.open(&format!("cid:{cid}")).await.ok()?;
        // Race on usable video data, not on peer count or descriptor lookup.
        // Keep the entire prefix for the player, including the first keyframe.
        let mut first = Vec::new();
        loop {
            let chunk = src.next().await?;
            if first.len() + chunk.len() > 6 * 1024 * 1024 {
                return None;
            }
            first.extend_from_slice(&chunk);
            if first.len() >= 384 * 1024 && has_video(&first) {
                break;
            }
        }
        Some((src, first))
    })
    .await
    .ok()??;
    let listener = TcpListener::bind("127.0.0.1:0").await.ok()?;
    let port = i32::from(listener.local_addr().ok()?.port());
    status.store(port | (audio_tag(&source.1) << 16), Ordering::Release);
    let mut client = timeout(Duration::from_secs(20), async {
        let (mut client, _) = listener.accept().await.ok()?;
        let mut data = [0; 8192];
        let mut n = 0;
        while !data[..n].windows(4).any(|s| s == b"\r\n\r\n") {
            let count = client.read(&mut data[n..]).await.ok()?;
            if count == 0 {
                return None;
            }
            n += count;
        }
        if !data[..n].starts_with(format!("GET /{token}.ts HTTP/").as_bytes()) {
            return None;
        }
        Some(client)
    })
    .await
    .ok()??;
    drop(listener);
    client.write_all(b"HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n").await.ok()?;
    client.write_all(&source.1).await.ok()?;
    while let Ok(Some(bytes)) = timeout(Duration::from_secs(30), source.0.next()).await {
        if !matches!(
            timeout(Duration::from_secs(10), client.write_all(&bytes)).await,
            Ok(Ok(()))
        ) {
            break;
        }
    }
    source.0.shutdown().await;
    Some(())
}

// The caller owns the handle and serializes start/status/stop on the main queue.
#[no_mangle]
pub unsafe extern "C" fn mpgc_ace_start(id: *const u8, key: *const u8) -> *mut Session {
    let cid = std::slice::from_raw_parts(id, 40);
    let token = std::slice::from_raw_parts(key, 32);
    if !cid.iter().chain(token).all(u8::is_ascii_hexdigit) {
        return std::ptr::null_mut();
    }
    let cid = String::from_utf8_lossy(cid).into_owned();
    let token = String::from_utf8_lossy(token).into_owned();
    let (cancel, stop) = oneshot::channel();
    let status = Arc::new(AtomicI32::new(0));
    let state = status.clone();
    if std::thread::Builder::new()
        .name("mpgc-live".into())
        .stack_size(4 * 1024 * 1024)
        .spawn(move || {
            let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                if let Ok(rt) = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                {
                    rt.block_on(async {
                    tokio::select! { _ = stop => {}, _ = serve(cid, token, state.clone()) => {} }
                });
                    rt.shutdown_timeout(Duration::from_secs(1));
                }
            }));
            state.store(-1, Ordering::Release);
        })
        .is_err()
    {
        return std::ptr::null_mut();
    }
    Box::into_raw(Box::new(Session { status, cancel }))
}

#[no_mangle]
pub unsafe extern "C" fn mpgc_ace_status(session: &Session) -> i32 {
    session.status.load(Ordering::Acquire)
}

#[no_mangle]
pub unsafe extern "C" fn mpgc_ace_stop(session: *mut Session) {
    let _ = Box::from_raw(session).cancel.send(());
}
