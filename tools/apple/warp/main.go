package main

/*
#cgo LDFLAGS: -framework Foundation -framework Security
int warp_read(void *, int);
int warp_save(void *, int);
*/
import "C"
import (
	"context"
	"crypto/rand"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"net"
	"net/http"
	"sync"
	"sync/atomic"
	"time"
	"unsafe"

	"mpgc.tv/bridge/warp"
)

type route struct {
	ctx      context.Context
	stop     context.CancelFunc
	tunnel   *warp.Tunnel
	shutdown func()
}

var current atomic.Pointer[route]
var lock sync.Mutex
var users int
var direct atomic.Bool
var url string
var cooldown time.Time
var account *warp.Account

func open(ctx context.Context) *warp.Tunnel {
	var buf [4096]byte
	n := int(C.warp_read(unsafe.Pointer(&buf[0]), 4096))
	if n < 0 || time.Now().Before(cooldown) {
		return nil
	}
	if account == nil {
		var a warp.Account
		if n == 0 {
			cooldown = time.Now().Add(10 * time.Minute)
			reg, cancel := context.WithTimeout(ctx, 4*time.Second)
			defer cancel()
			client := &http.Client{Transport: &http.Transport{DisableKeepAlives: true}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
			fresh, err := warp.Register(reg, client, warp.APIURL)
			if err != nil {
				return nil
			}
			b, _ := json.Marshal(fresh)
			if C.warp_save(unsafe.Pointer(&b[0]), C.int(len(b))) == 0 {
				return nil
			}
			a = fresh
			cooldown = time.Time{}
		} else if json.Unmarshal(buf[:n], &a) != nil {
			return nil
		}
		if len(a.PrivateKey) != 32 || len(a.PeerPublicKey) != 32 || !a.Address.Is4() {
			return nil
		}
		account = &a
	}
	for _, ep := range warp.Endpoints(*account) {
		if ctx.Err() != nil {
			break
		}
		if t, err := warp.Up(ctx, *account, ep, warp.TraceCheck); err == nil {
			account.LastEndpoint = ep
			return t
		}
	}
	cooldown = time.Now().Add(1 * time.Second)
	return nil
}

func (r *route) close() {
	if current.CompareAndSwap(r, nil) {
		r.stop()
		r.shutdown()
	}
}
func (r *route) monitor() {
	ticker := time.NewTicker(20 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-r.ctx.Done():
			return
		case <-ticker.C:
			ctx, cancel := context.WithTimeout(r.ctx, 5*time.Second)
			err := warp.TraceCheck(ctx, r.tunnel.Net())
			cancel()
			if err != nil {
				r.close()
				return
			}
		}
	}
}

// A closed tunnel must leave Outpace in proxy mode, never in direct mode.
// Only a fresh group of handles with explicit one-view consent can go direct.
//
//export mp_direct_allowed
func mp_direct_allowed() C.int {
	if direct.Load() {
		return 1
	}
	return 0
}

//export mp_warp_lookup
func mp_warp_lookup(host *C.char, length C.int) C.uint {
	r := current.Load()
	if r == nil || length < 1 || length > 255 {
		return 0
	}
	ctx, cancel := context.WithTimeout(r.ctx, 3*time.Second)
	defer cancel()
	ips, err := r.tunnel.Net().LookupContextHost(ctx, C.GoStringN(host, length))
	if err == nil {
		for _, ip := range ips {
			if v := net.ParseIP(ip).To4(); v != nil {
				return C.uint(binary.BigEndian.Uint32(v))
			}
		}
	}
	return 0
}

func begin(once bool, dst []byte) bool {
	deadline := time.Now().Add(3 * time.Second)
	lock.Lock()
	defer lock.Unlock()
	for users > 0 && direct.Load() != once {
		if time.Now().After(deadline) {
			return false
		}
		lock.Unlock()
		time.Sleep(25 * time.Millisecond)
		lock.Lock()
	}
	if once {
		direct.Store(true)
		users++
		return true
	}
	if users == 0 {
		if url == "" {
			ln, err := net.Listen("tcp4", "127.0.0.1:0")
			if err != nil {
				return false
			}
			var secret [24]byte
			rand.Read(secret[:])
			pass := hex.EncodeToString(secret[:])
			url = "socks5://mpgc:" + pass + "@" + ln.Addr().String()
			go accept(ln, pass)
		}
		if len(url)+1 > len(dst) {
			return false
		}
		ctx, cancel := context.WithTimeout(context.Background(), 11*time.Second)
		t := open(ctx)
		cancel()
		if t == nil {
			return false
		}
		life, stop := context.WithCancel(context.Background())
		r := &route{life, stop, t, t.Close}
		current.Store(r)
		go r.monitor()
	}
	if current.Load() == nil || len(url)+1 > len(dst) {
		return false
	}
	copy(dst, url+"\x00")
	users++
	return true
}

//export mp_warp_begin
func mp_warp_begin(out *C.char, size C.int, once C.int) C.int {
	if begin(once == 1, unsafe.Slice((*byte)(unsafe.Pointer(out)), int(size))) {
		return 1
	}
	return 0
}

//export mp_warp_end
func mp_warp_end() {
	lock.Lock()
	defer lock.Unlock()
	users--
	if users == 0 {
		direct.Store(false)
		if r := current.Load(); r != nil {
			r.close()
		}
	}
}

//export mp_warp_active
func mp_warp_active() C.int {
	if current.Load() != nil {
		return 1
	}
	return 0
}

func main() {}
