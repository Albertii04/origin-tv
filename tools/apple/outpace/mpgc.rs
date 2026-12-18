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

// Shared by concurrent signal probes. Registration and trace run off the UI thread.
#[cfg(any(target_os = "ios", target_os = "tvos"))]
struct Route;
#[cfg(any(target_os = "ios", target_os = "tvos"))]
impl Route {
    fn enter(direct: bool) -> Option<Self> {
        unsafe extern "C" {
            fn mp_warp_begin(url: *mut u8, len: i32, direct: i32) -> i32;
        }
        let mut buf = [0u8; 160];
        if unsafe { mp_warp_begin(buf.as_mut_ptr(), buf.len() as i32, direct as i32) } == 0 {
            return None;
        }
        let guard = Self;
        if buf[0] != 0 {
            static INSTALL: std::sync::Once = std::sync::Once::new();
            INSTALL.call_once(|| {
                let url = std::ffi::CStr::from_bytes_until_nul(&buf).unwrap().to_str().unwrap();
                let settings = ace_swarm::proxy::ProxySettings::from_values(Some(url), Some("on")).unwrap();
                ace_swarm::proxy::install(&settings);
            });
        }
        if !direct && ace_swarm::proxy::active().is_none() {
            return None;
        }
        Some(guard)
    }
}
#[cfg(any(target_os = "ios", target_os = "tvos"))]
impl Drop for Route {
    fn drop(&mut self) {
        unsafe extern "C" { fn mp_warp_end(); }
        unsafe { mp_warp_end() }
    }
}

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

// DVB TDT/TOT on PID 0x14 carries UTC, unlike MPEG PTS which is relative.
// Some sources strip SI tables entirely. An absent/invalid clock is inconclusive.
fn delayed_clock(buf: &[u8], now: u64) -> bool {
    fn bcd(byte: u8, limit: u8) -> Option<u64> {
        let v = (byte >> 4) * 10 + (byte & 15);
        (byte & 15 < 10 && v < limit).then_some(u64::from(v))
    }
    for p in buf.chunks_exact(188) {
        if p[0] != 0x47 || p[1] & 0xdf != 0x40 || p[2] != 0x14 || p[3] & 0xd0 != 0x10 {
            continue;
        }
        let pos = if p[3] & 0x20 == 0 { 4 } else { 5 + p[4] as usize };
        let Some(&offset) = p.get(pos) else { continue };
        let Some(s) = p.get(pos + 1 + offset as usize..) else { continue };
        if s.len() < 8 || !matches!(s[0], 0x70 | 0x73) || s[1] & 0x80 != 0 || s[2] < 5 {
            continue;
        }
        let day = u64::from(u16::from_be_bytes([s[3], s[4]]));
        let (Some(h), Some(m), Some(sec)) = (bcd(s[5], 24), bcd(s[6], 60), bcd(s[7], 60)) else { continue };
        if day < 40587 { continue; }
        let stamp = (day - 40587) * 86400 + h * 3600 + m * 60 + sec;
        // Reject delayed broadcasts, not a headend with an unset clock.
        return (900..86400).contains(&now.saturating_sub(stamp));
    }
    false
}

// No inbound peer listener is started by the embedded player. The signed
// handshake reads a process-global port, not the argument to AceProvider::new.
fn live_provider() -> AceProvider {
    ace_swarm::engine_profile::set_listen_port(0);
    AceProvider::new(Arc::new(Identity::generate()), 0).with_seeding_enabled(false)
}

async fn serve(cid: String, token: String, status: Arc<AtomicI32>) -> Option<()> {
    let provider = live_provider();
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
        // A swarm can keep serving a cached prefix long after the broadcast stops.
        // Wait for the live edge to move, without consuming the player's first frame.
        let edge = || src.stats().livepos.and_then(|p| p.head.or(p.last));
        if let Some(initial) = edge() {
            for _ in 0..48 {
                tokio::time::sleep(Duration::from_millis(250)).await;
                if edge().is_some_and(|head| head > initial) {
                    break;
                }
            }
            if edge() == Some(initial) {
                status.store(-2, Ordering::Release);
                return None;
            }
        }
        Some((src, first))
    })
    .await
    .ok()??;
    let listener = TcpListener::bind("127.0.0.1:0").await.ok()?;
    let port = i32::from(listener.local_addr().ok()?.port());
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default();
    let delayed = i32::from(delayed_clock(&source.1, now.as_secs()));
    status.store(port | (audio_tag(&source.1) << 16) | (delayed << 24), Ordering::Release);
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
pub unsafe extern "C" fn mpgc_ace_start(id: *const u8, key: *const u8, direct_once: i32) -> *mut Session {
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
                #[cfg(any(target_os = "ios", target_os = "tvos"))]
                let Some(_route) = Route::enter(direct_once == 1) else {
                    state.store(-3, Ordering::Release);
                    return;
                };
                if let Ok(rt) = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                {
                    rt.block_on(async {
                        let lost = async {
                            #[cfg(any(target_os = "ios", target_os = "tvos"))]
                            if direct_once != 1 {
                                unsafe extern "C" { fn mp_warp_active() -> i32; }
                                while unsafe { mp_warp_active() } != 0 {
                                    tokio::time::sleep(Duration::from_millis(100)).await;
                                }
                                return;
                            }
                            std::future::pending::<()>().await;
                        };
                        tokio::select! {
                            biased;
                            _ = stop => {},
                            _ = lost => state.store(-3, Ordering::Release),
                            _ = serve(cid, token, state.clone()) => {}
                        }
                    });
                    #[cfg(any(target_os = "ios", target_os = "tvos"))]
                    if direct_once != 1 {
                        unsafe extern "C" { fn mp_warp_active() -> i32; }
                        if unsafe { mp_warp_active() } == 0 { state.store(-3, Ordering::Release); }
                    }
                    rt.shutdown_timeout(Duration::from_secs(1));
                }
            }));
            // Preserve the more specific stalled-broadcast result for the UI.
            if state.load(Ordering::Acquire) > -2 {
                state.store(-1, Ordering::Release);
            }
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

#[cfg(test)]
mod tests {
    use super::delayed_clock;
    #[test]
    fn embedded_listener_is_not_advertised() {
        let _provider = super::live_provider();
        let hello = ace_wire::extended::OutgoingExtendedHandshake {
            ace_metadata_version: 1,
            ut_metadata_id: 2,
            mi: None,
            node: ace_swarm::engine_profile::node_fields(),
            peer_ip: None,
            metadata_size: None,
        };
        let payload = hello.sign_and_encode(&super::Identity::generate());
        let parsed = ace_wire::extended::ExtendedHandshake::parse(&payload).unwrap();
        let ace_wire::bencode::Bencode::Dict(fields) = parsed.raw else { panic!("handshake") };
        assert_eq!(fields[b"p".as_slice()].as_int(), Some(0));
        crate::alog!("MPGC_PRIVATE_LOG_TEST {}", 42);
    }
    #[test]
    fn only_a_valid_old_dvb_clock_is_rejected() {
        let mut packet = [0xff; 188];
        packet[..13].copy_from_slice(&[0x47, 0x40, 0x14, 0x10, 0, 0x70, 0x70, 5, 0xea, 0x60, 0x10, 0x30, 0]);
        let at = (60000 - 40587) * 86400 + 10 * 3600 + 30 * 60;
        assert!(!delayed_clock(&packet, at + 50));
        assert!(delayed_clock(&packet, at + 3 * 3600));
        packet[11] = 0x6a;
        assert!(!delayed_clock(&packet, at + 3 * 3600));
        assert!(!delayed_clock(&[], at));
    }
}
