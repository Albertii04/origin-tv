package main

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/binary"
	"io"
	"net"
	"strconv"
	"time"
)

type dialer func(context.Context, string, string) (net.Conn, error)

func accept(ln net.Listener, pass string) {
	slots := make(chan struct{}, 256)
	for {
		c, err := ln.Accept()
		if err != nil {
			return
		}
		r := current.Load()
		if r == nil {
			c.Close()
			continue
		}
		select {
		case slots <- struct{}{}:
			go func() {
				defer func() { <-slots }()
				serve(r.ctx, c, pass, r.tunnel.Net().DialContext)
			}()
		default:
			c.Close()
		}
	}
}
func read(c net.Conn, n int) []byte {
	b := make([]byte, n)
	if _, err := io.ReadFull(c, b); err != nil {
		return nil
	}
	return b
}
func field(c net.Conn) []byte {
	n := read(c, 1)
	if n == nil {
		return nil
	}
	return read(c, int(n[0]))
}
func serve(ctx context.Context, c net.Conn, pass string, dial dialer) {
	defer c.Close()
	stop := context.AfterFunc(ctx, func() { c.Close() })
	defer stop()
	c.SetDeadline(time.Now().Add(8 * time.Second))
	if !bytes.Equal(read(c, 1), []byte{5}) || !bytes.Contains(field(c), []byte{2}) {
		return
	}
	c.Write([]byte{5, 2})
	if !bytes.Equal(read(c, 1), []byte{1}) || string(field(c)) != "mpgc" || subtle.ConstantTimeCompare(field(c), []byte(pass)) != 1 {
		c.Write([]byte{1, 1})
		return
	}
	c.Write([]byte{1, 0})
	h := read(c, 4)
	if h == nil || h[0] != 5 || h[2] != 0 {
		return
	}
	var host string
	switch h[3] {
	case 1:
		host = net.IP(read(c, 4)).String()
	case 3:
		host = string(field(c))
	default:
		return
	}
	p := read(c, 2)
	if p == nil || host == "" {
		return
	}
	if h[1] == 3 {
		associate(ctx, c, dial)
		return
	}
	if h[1] != 1 {
		return
	}
	d, cancel := context.WithTimeout(ctx, 7*time.Second)
	defer cancel()
	remote, err := dial(d, "tcp4", net.JoinHostPort(host, strconv.Itoa(int(binary.BigEndian.Uint16(p)))))
	if err != nil {
		c.Write([]byte{5, 4, 0, 1, 0, 0, 0, 0, 0, 0})
		return
	}
	defer remote.Close()
	c.SetDeadline(time.Time{})
	c.Write([]byte{5, 0, 0, 1, 127, 0, 0, 1, 0, 0})
	go func() { io.Copy(remote, c); remote.Close() }()
	io.Copy(c, remote)
}

// Outpace uses one IPv4 association for a BEP-15 connect/announce pair.
func associate(ctx context.Context, c net.Conn, dial dialer) {
	u, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		return
	}
	defer u.Close()
	port := u.LocalAddr().(*net.UDPAddr).Port
	c.Write([]byte{5, 0, 0, 1, 127, 0, 0, 1, byte(port >> 8), byte(port)})
	deadline := time.Now().Add(12 * time.Second)
	u.SetDeadline(deadline)
	c.SetDeadline(deadline)
	go func() { io.Copy(io.Discard, c); u.Close() }()
	var remote net.Conn
	var client *net.UDPAddr
	var header []byte
	var b [8192]byte
	for {
		n, src, err := u.ReadFromUDP(b[:])
		if err != nil || n <= 10 || !bytes.Equal(b[:4], []byte{0, 0, 0, 1}) {
			return
		}
		if remote == nil {
			client = src
			header = bytes.Clone(b[:10])
			addr := net.JoinHostPort(net.IP(header[4:8]).String(), strconv.Itoa(int(binary.BigEndian.Uint16(header[8:]))))
			remote, err = dial(ctx, "udp4", addr)
			if err != nil {
				return
			}
			defer remote.Close()
			remote.SetDeadline(deadline)
		}
		if src.Port != client.Port || !src.IP.Equal(client.IP) || !bytes.Equal(header, b[:10]) {
			continue
		}
		if _, err = remote.Write(b[10:n]); err != nil {
			return
		}
		n, err = remote.Read(b[10:])
		if err != nil {
			return
		}
		if _, err = u.WriteToUDP(b[:10+n], client); err != nil {
			return
		}
	}
}
