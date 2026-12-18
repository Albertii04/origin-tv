// Included inside resolver.rs only in a disposable copy of the pinned engine.
// Run each case in a fresh process: proxy::install is intentionally one-shot.
#[cfg(test)]
mod mpgc_privacy {
    use super::Resolver;
    use crate::{discover, proxy, socks5};
    use ace_tracker::codec::{AnnounceEvent, TransferState};
    use std::net::{SocketAddr, SocketAddrV4};
    use std::sync::{
        atomic::{AtomicUsize, Ordering},
        Arc,
    };
    use std::time::Duration;
    use tokio::{
        net::{TcpListener, UdpSocket},
        time::timeout,
    };

    fn v4(addr: SocketAddr) -> SocketAddrV4 {
        match addr {
            SocketAddr::V4(a) => a,
            _ => unreachable!(),
        }
    }

    fn install(addr: SocketAddr, mode: &str) {
        assert!(addr.ip().is_loopback());
        let url = format!("socks5://{addr}");
        proxy::install(&proxy::ProxySettings::from_values(Some(&url), Some(mode)).unwrap());
    }

    #[tokio::test]
    async fn relay_then_outage() {
        let target = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = v4(target.local_addr().unwrap());
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let proxy_addr = relay.local_addr().unwrap();
        install(proxy_addr, "on");
        assert!(proxy::skip_dht() && proxy::skip_self_announce());
        let task = tokio::spawn(socks5::tests::serve_one(
            relay,
            socks5::tests::FakeProxy {
                require_auth: false,
                reply: 0,
                relay: None,
            },
        ));
        let peer = proxy::connect_peer(addr).await.unwrap();
        let (socket, seen) = timeout(Duration::from_secs(2), target.accept())
            .await
            .unwrap()
            .unwrap();
        assert_eq!(peer.get_ref().peer_addr().unwrap(), proxy_addr);
        assert_ne!(peer.get_ref().local_addr().unwrap(), seen);
        drop((socket, peer));
        timeout(Duration::from_secs(2), task)
            .await
            .unwrap()
            .unwrap();
        // The relay is gone but the destination is still reachable.
        assert!(proxy::connect_peer(addr).await.is_err());
        assert!(proxy::connect_host("127.0.0.1", addr.port()).await.is_err());
        assert!(timeout(Duration::from_millis(150), target.accept())
            .await
            .is_err());
    }

    #[tokio::test]
    async fn fallback_starts_direct() {
        let target = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        install(relay.local_addr().unwrap(), "fallback");
        assert_eq!(proxy::path(), "direct");
        let peer = proxy::connect_peer(v4(target.local_addr().unwrap()))
            .await
            .unwrap();
        let (_, seen) = timeout(Duration::from_secs(2), target.accept())
            .await
            .unwrap()
            .unwrap();
        assert_eq!(peer.get_ref().local_addr().unwrap(), seen);
    }

    #[tokio::test]
    async fn tracker_lookup_and_udp_refusal() {
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        install(relay.local_addr().unwrap(), "on");
        let tracker = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let addr = tracker.local_addr().unwrap();
        let lookups = Arc::new(AtomicUsize::new(0));
        let counter = lookups.clone();
        let resolver = Resolver::new(Arc::new(move |host| {
            assert_eq!(host, "tracker.invalid:7000");
            counter.fetch_add(1, Ordering::SeqCst);
            Ok(vec![addr])
        }));
        let trackers = discover::resolve_trackers_with_resolver(
            &["udp://tracker.invalid:7000/announce".into()],
            discover::TrackerPolicy {
                allow_non_global: true,
            },
            &resolver,
        )
        .await;
        let trackers = if std::env::var("MPGC_DNS_TEST").as_deref() == Ok("numeric") {
            assert!(trackers.is_empty());
            let numeric = discover::resolve_trackers_with_resolver(
                &[format!("udp://{addr}/announce")],
                discover::TrackerPolicy {
                    allow_non_global: true,
                },
                &resolver,
            )
            .await;
            assert_eq!(lookups.load(Ordering::SeqCst), 0);
            numeric
        } else {
            assert_eq!(lookups.load(Ordering::SeqCst), 1);
            trackers
        };
        assert_eq!(trackers, vec![v4(addr)]);
        let task = tokio::spawn(socks5::tests::serve_one(
            relay,
            socks5::tests::FakeProxy {
                require_auth: false,
                reply: socks5::REPLY_COMMAND_NOT_SUPPORTED,
                relay: None,
            },
        ));
        let reply = proxy::tracker_announce(
            trackers[0],
            &[1; 20],
            &[2; 20],
            5,
            TransferState {
                downloaded: 0,
                left: 1,
                uploaded: 0,
            },
            AnnounceEvent::Started,
        )
        .await;
        assert_eq!(reply, Some(vec![])); // None would request a direct retry.
        assert!(!proxy::udp_trackers_enabled());
        task.await.unwrap();
        assert!(
            timeout(Duration::from_millis(150), tracker.recv_from(&mut [0; 64]))
                .await
                .is_err()
        );
    }
}
