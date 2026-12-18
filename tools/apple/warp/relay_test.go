package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"io"
	"net"
	"sync/atomic"
	"testing"
	"time"
)

func negotiate(t *testing.T, cmd byte, secret string, d dialer) net.Conn {
	t.Helper()
	local, peer := net.Pipe()
	t.Cleanup(func() { local.Close() })
	local.SetDeadline(time.Now().Add(2 * time.Second))
	go serve(context.Background(), peer, "key", d)
	local.Write([]byte{5, 2, 0, 2})
	if !bytes.Equal(read(local, 2), []byte{5, 2}) {
		t.Fatal("method")
	}
	local.Write(append([]byte{1, 4, 'm', 'p', 'g', 'c', byte(len(secret))}, secret...))
	reply := read(local, 2)
	if secret != "key" {
		if !bytes.Equal(reply, []byte{1, 1}) {
			t.Fatal("auth accepted")
		}
		return local
	}
	if !bytes.Equal(reply, []byte{1, 0}) {
		t.Fatal("credentials")
	}
	local.Write([]byte{5, cmd, 0, 1, 192, 0, 2, 1, 0, 80})
	return local
}
func echo(ctx context.Context, network, addr string) (net.Conn, error) {
	a, b := net.Pipe()
	go func() { defer b.Close(); io.Copy(b, b) }()
	return a, nil
}
func TestRejectUnauthenticated(t *testing.T) {
	negotiate(t, 1, "bad", nil)
}
func TestTCP(t *testing.T) {
	c := negotiate(t, 1, "key", echo)
	if r := read(c, 10); r == nil || r[1] != 0 {
		t.Fatal("connect")
	}
	c.Write([]byte("test"))
	if string(read(c, 4)) != "test" {
		t.Fatal("tcp")
	}
}
func TestTracker(t *testing.T) {
	c := negotiate(t, 3, "key", echo)
	reply := read(c, 10)
	if reply == nil || reply[1] != 0 {
		t.Fatal("associate")
	}
	u, err := net.DialUDP("udp4", nil, &net.UDPAddr{IP: net.IP(reply[4:8]), Port: int(binary.BigEndian.Uint16(reply[8:]))})
	if err != nil {
		t.Fatal(err)
	}
	defer u.Close()
	u.SetDeadline(time.Now().Add(2 * time.Second))
	for _, step := range []byte{0, 1} {
		msg := []byte{0, 0, 0, 1, 192, 0, 2, 1, 0, 80, step}
		u.Write(msg)
		if !bytes.Equal(read(u, len(msg)), msg) {
			t.Fatal("tracker datagram")
		}
	}
}
func TestFailClosed(t *testing.T) {
	life, stop := context.WithCancel(context.Background())
	var closed atomic.Int32
	r := &route{ctx: life, stop: stop, shutdown: func() {
		if mp_warp_active() != 0 {
			t.Error("route advertised during fallback")
		}
		closed.Add(1)
	}}
	current.Store(r)
	if mp_warp_active() != 1 {
		t.Fatal("missing route")
	}
	r.close()
	r.close()
	if mp_direct_allowed() != 0 || closed.Load() != 1 || life.Err() == nil || mp_warp_active() != 0 {
		t.Fatal("fallback")
	}
}

func TestDirectLimitedToOneViewing(t *testing.T) {
	if mp_direct_allowed() != 0 {
		t.Fatal("default direct")
	}
	for range 3 {
		if !begin(true, nil) {
			t.Fatal("consent")
		}
	}
	for range 2 {
		mp_warp_end()
		if mp_direct_allowed() != 1 {
			t.Fatal("premature end")
		}
	}
	mp_warp_end()
	if mp_direct_allowed() != 0 || mp_warp_active() != 0 {
		t.Fatal("permission persisted")
	}
}
func TestMissingTunnelBlocksNewProbe(t *testing.T) {
	users = 1
	defer func() { users = 0 }()
	if begin(false, make([]byte, 160)) || mp_direct_allowed() != 0 {
		t.Fatal("unprotected probe")
	}
}
