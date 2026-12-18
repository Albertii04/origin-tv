package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"io"
	"net/netip"
	"strings"
	"testing"
	"time"

	"golang.org/x/crypto/curve25519"
	"golang.zx2c4.com/wireguard/conn"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun/netstack"
	"mpgc.tv/bridge/warp"
)

// Ephemeral WireGuard peer, no Cloudflare registration or public tracker.
func TestWireGuardLoopback(t *testing.T) {
	key := func() ([]byte, []byte) {
		raw := make([]byte, 32)
		rand.Read(raw)
		pub, err := curve25519.X25519(raw, curve25519.Basepoint)
		if err != nil {
			t.Fatal(err)
		}
		return raw, pub
	}
	sk, spub := key()
	ck, cpub := key()
	remote := netip.MustParseAddr("192.0.2.1")
	client := netip.MustParseAddr("192.0.2.2")
	tun, stack, err := netstack.CreateNetTUN([]netip.Addr{remote}, nil, 1280)
	if err != nil {
		t.Fatal(err)
	}
	srv := device.NewDevice(tun, conn.NewDefaultBind(), device.NewLogger(device.LogLevelSilent, ""))
	defer srv.Close()
	cfg := fmt.Sprintf("private_key=%s\nlisten_port=0\npublic_key=%s\nallowed_ip=%s/32\n", hex.EncodeToString(sk), hex.EncodeToString(cpub), client)
	if srv.IpcSet(cfg) != nil || srv.Up() != nil {
		t.Fatal("server")
	}
	status, _ := srv.IpcGet()
	var port string
	for _, line := range strings.Split(status, "\n") {
		if strings.HasPrefix(line, "listen_port=") {
			port = strings.TrimPrefix(line, "listen_port=")
		}
	}
	addr := netip.AddrPortFrom(remote, 80)
	tcp, err := stack.ListenTCPAddrPort(addr)
	if err != nil {
		t.Fatal(err)
	}
	defer tcp.Close()
	go func() {
		for range 2 {
			c, e := tcp.Accept()
			if e != nil {
				return
			}
			io.Copy(c, c)
			c.Close()
		}
	}()
	udp, err := stack.ListenUDPAddrPort(addr)
	if err != nil {
		t.Fatal(err)
	}
	defer udp.Close()
	go func() {
		var data [100]byte
		n, src, e := udp.ReadFrom(data[:])
		if e == nil {
			udp.WriteTo(data[:n], src)
		}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	tunnel, err := warp.Up(ctx, warp.Account{PrivateKey: ck, PeerPublicKey: spub, Address: client}, "127.0.0.1:"+port, func(ctx context.Context, n *netstack.Net) error {
		for _, proto := range []string{"tcp4", "udp4"} {
			c, e := n.DialContext(ctx, proto, addr.String())
			if e != nil {
				return e
			}
			defer c.Close()
			c.SetDeadline(time.Now().Add(2 * time.Second))
			c.Write([]byte("warp"))
			if string(read(c, 4)) != "warp" {
				return fmt.Errorf("no %s echo", proto)
			}
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	defer tunnel.Close()
	c := negotiate(t, 1, "key", tunnel.Net().DialContext)
	if r := read(c, 10); r == nil || r[1] != 0 {
		t.Fatal("tunneled connect")
	}
	c.Write([]byte("hello"))
	if string(read(c, 5)) != "hello" {
		t.Fatal("tunneled SOCKS")
	}
	c.Close()
}
