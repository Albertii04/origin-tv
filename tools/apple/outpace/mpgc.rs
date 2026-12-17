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

async fn serve(cid: String, token: String, status: Arc<AtomicI32>) -> Option<()> {
    let provider = AceProvider::new(Arc::new(Identity::generate()), 0).with_seeding_enabled(false);
    let mut source = timeout(Duration::from_secs(60), async {
        let mut src = provider.open(&format!("cid:{cid}")).await.ok()?;
        let first = src.next().await?;
        Some((src, first))
    })
    .await
    .ok()??;
    let listener = TcpListener::bind("127.0.0.1:0").await.ok()?;
    status.store(listener.local_addr().ok()?.port().into(), Ordering::Release);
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
