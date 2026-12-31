// NekoVPN (Annoyt/vpnautodeploy_client): a server that does not answer is left alone for a while.
// Why, and what it was measured to save: docs/IDLE-CPU.md.

package core

import (
	"context"
	"errors"
	"slices"
	"sync"
	"time"

	"github.com/metacubex/mihomo/common/callback"
	N "github.com/metacubex/mihomo/common/net"
	"github.com/metacubex/mihomo/constant"
)

const (
	nekoRestAfter    = 3
	nekoShortestRest = time.Second
	nekoLongestRest  = 10 * time.Second

	nekoTrialTime  = 3 * time.Second // a trial needs this much left of its dial's time
	nekoTrialLease = 5 * time.Second // and keeps the others waiting no longer than this
	nekoTrialIdle  = time.Second     // when no fresher dial has come by then, one with less time left may try
)

// nekoServer is a server as its groups see it; the server's own tests dial past it. Packets rest apart: a server
// without UDP must not lose its connections to them.
type nekoServer struct {
	constant.Proxy
	conns, packets nekoRest
}

func newNekoServer(proxy constant.Proxy) *nekoServer {
	server := &nekoServer{Proxy: proxy}
	for _, rest := range server.rests() {
		rest.proxy, rest.news = proxy, make(chan struct{})
	}
	return server
}

func (s *nekoServer) rests() [2]*nekoRest { return [...]*nekoRest{&s.conns, &s.packets} }

// A dial through these types reaches only the server; a WireGuard or a SOCKS one may as well fail over its destination.
func restsNekoServer(proxy constant.Proxy) bool {
	switch proxy.Type() {
	case constant.Shadowsocks, constant.ShadowsocksR, constant.Snell:
		return true
	default:
		return nekoPacketsReachServer(proxy)
	}
}

func nekoPacketsReachServer(proxy constant.Proxy) bool {
	switch proxy.Type() {
	case constant.Vless, constant.Vmess, constant.Trojan, constant.AnyTLS,
		constant.Hysteria, constant.Hysteria2, constant.Tuic:
		return true
	default:
		return false
	}
}

func (s *nekoServer) DialContext(ctx context.Context, metadata *constant.Metadata) (constant.Conn, error) {
	round, err := s.conns.admit(ctx)
	if err != nil {
		return nil, err
	}
	conn, err := s.Proxy.DialContext(ctx, metadata)
	settle := func(err error) error {
		return s.settle(&s.conns, round, err, errors.Is(ctx.Err(), context.Canceled))
	}
	if err == nil && N.NeedHandshake(conn) {
		return callback.NewFirstWriteCallBackConn(conn, func(err error) { _ = settle(err) }), nil
	}
	return conn, settle(err)
}

func (s *nekoServer) ListenPacketContext(ctx context.Context, metadata *constant.Metadata) (constant.PacketConn, error) {
	if !nekoPacketsReachServer(s) {
		return s.Proxy.ListenPacketContext(ctx, metadata)
	}
	round, err := s.packets.admit(ctx)
	if err != nil {
		return nil, err
	}
	conn, err := s.Proxy.ListenPacketContext(ctx, metadata)
	// The outbound looks the destination up before it turns to the server.
	return conn, s.settle(&s.packets, round, err, !metadata.Resolved() || errors.Is(ctx.Err(), context.Canceled))
}

func (s *nekoServer) settle(rest *nekoRest, round int, err error, unasked bool) error {
	switch {
	case err == nil:
		s.wake()
	case unasked:
		rest.passOn(round)
	case rest.fail(round, err):
		return &nekoRestingError{err}
	}
	return err
}

func (s *nekoServer) wake() {
	for _, rest := range s.rests() {
		rest.wake()
	}
}

func (s *nekoServer) tell() {
	for _, rest := range s.rests() {
		rest.tell()
	}
}

type nekoRestingError struct{ cause error }

// A group tests its servers at once on "connection refused"; other failures have to come five in eight seconds, and
// around a server at rest they do not.
func (e *nekoRestingError) Error() string {
	return "connection refused: server rests after " + e.cause.Error()
}

func (e *nekoRestingError) Unwrap() error { return e.cause }

// nekoRest lets one dial at a time try a server that failed several in a row, with growing pauses between them.
type nekoRest struct {
	proxy constant.Proxy

	mu       sync.Mutex
	round    int
	failures int
	cause    error
	failedAt time.Time
	pause    time.Duration
	opensAt  time.Time
	news     chan struct{}
}

type nekoHold struct {
	cause   error
	news    <-chan struct{}
	reopens time.Duration
}

// Waking a core that is otherwise asleep costs more than the dial it saves, so a held dial does not poll. After news of
// another server it goes back to the tunnel, which asks the group again.
func (r *nekoRest) admit(ctx context.Context) (round int, err error) {
	for told := false; ; {
		round, hold := r.enter(ctx)
		if hold == nil {
			return round, nil
		}
		if told {
			return 0, &nekoRestingError{hold.cause}
		}
		var reopens <-chan time.Time
		if hold.reopens > 0 {
			reopens = time.After(hold.reopens)
		}
		select {
		case <-hold.news:
			told = true
		case <-reopens:
		case <-ctx.Done():
			return 0, &nekoRestingError{hold.cause}
		}
	}
}

func (r *nekoRest) enter(ctx context.Context) (round int, hold *nekoHold) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.failures >= nekoRestAfter && nekoAnsweredSince(r.proxy, r.failedAt) {
		r.wakeLocked()
	}
	if r.failures < nekoRestAfter {
		return r.round, nil
	}
	now := time.Now()
	hold = &nekoHold{cause: r.cause, news: r.news}
	deadline, limited := ctx.Deadline()
	if now.Before(r.opensAt) {
		if !limited || deadline.Sub(r.opensAt) >= nekoTrialTime {
			hold.reopens = r.opensAt.Sub(now)
		}
		return 0, hold
	}
	if limited && deadline.Sub(now) < nekoTrialTime && now.Sub(r.opensAt) < nekoTrialIdle {
		return 0, hold
	}
	r.opensAt = now.Add(nekoTrialLease)
	return r.round, nil
}

func (r *nekoRest) fail(round int, err error) (rests bool) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if round != r.round {
		return false
	}
	r.failures++
	r.cause, r.failedAt = err, time.Now()
	if r.failures < nekoRestAfter {
		return false
	}
	r.round++
	r.pause = min(max(r.pause*2, nekoShortestRest), nekoLongestRest)
	r.opensAt = r.failedAt.Add(r.pause)
	return true
}

// passOn leaves the trial to the next dial: this one ended before the server had its say.
func (r *nekoRest) passOn(round int) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if round == r.round && r.failures >= nekoRestAfter {
		r.opensAt = time.Now()
		r.tellLocked()
	}
}

func (r *nekoRest) wake() {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.wakeLocked()
}

func (r *nekoRest) wakeLocked() {
	r.round++
	if r.failures > 0 {
		r.failures, r.pause = 0, 0
		r.tellLocked()
	}
}

func (r *nekoRest) tell() {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.failures >= nekoRestAfter {
		r.tellLocked()
	}
}

func (r *nekoRest) tellLocked() {
	close(r.news)
	r.news = make(chan struct{})
}

func nekoAnsweredSince(proxy constant.Proxy, since time.Time) bool {
	return slices.ContainsFunc(proxy.DelayHistory(), func(test constant.DelayHistory) bool {
		return test.Delay > 0 && !test.Time.Before(since)
	})
}
