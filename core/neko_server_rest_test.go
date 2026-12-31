package core

import (
	"context"
	"errors"
	"io"
	"net"
	"net/netip"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

var errNekoRefused = errors.New("connect: connection refused")

func nekoRefuses(context.Context) error { return errNekoRefused }

func nekoStaysSilent(ctx context.Context) error {
	<-ctx.Done()
	return ctx.Err()
}

func nekoAnswers(context.Context) error { return nil }

// dialedServer counts the dials that reach it and answers them as told.
type dialedServer struct {
	constant.Proxy
	kind    constant.AdapterType
	alive   atomic.Bool
	dials   atomic.Int32
	packets atomic.Int32
	answer  atomic.Pointer[func(context.Context) error]
	tests   atomic.Pointer[[]constant.DelayHistory]
}

func newDialedServer(name string, answer func(context.Context) error) *dialedServer {
	server := &dialedServer{Proxy: namedProxy(name), kind: constant.Vless}
	server.answer.Store(&answer)
	return server
}

func (s *dialedServer) Type() constant.AdapterType { return s.kind }

func (s *dialedServer) AliveForTestUrl(string) bool { return s.alive.Load() }

func (s *dialedServer) DelayHistory() []constant.DelayHistory {
	if tests := s.tests.Load(); tests != nil {
		return *tests
	}
	return nil
}

func (s *dialedServer) DialContext(ctx context.Context, _ *constant.Metadata) (constant.Conn, error) {
	s.dials.Add(1)
	if err := (*s.answer.Load())(ctx); err != nil {
		return nil, err
	}
	near, far := net.Pipe()
	go func() { _, _ = io.Copy(io.Discard, far) }()
	return outbound.NewConn(near, s), nil
}

func (s *dialedServer) ListenPacketContext(ctx context.Context, _ *constant.Metadata) (constant.PacketConn, error) {
	s.packets.Add(1)
	return nil, (*s.answer.Load())(ctx)
}

// A dial as the tunnel makes it, with the tunnel's own five seconds.
func nekoDial(t *testing.T, proxy constant.Proxy) error {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	conn, err := proxy.DialContext(ctx, &constant.Metadata{})
	if err == nil {
		_ = conn.Close()
	}
	return err
}

func nekoPutToRest(t *testing.T, server *nekoServer) {
	t.Helper()
	for range nekoRestAfter {
		if err := nekoDial(t, server); !errors.Is(err, errNekoRefused) {
			t.Fatalf("dial = %v, want the server's own refusal", err)
		}
	}
}

func TestNekoAppsDoNotStormADeadServer(t *testing.T) {
	for name, answer := range map[string]func(context.Context) error{"silent": nekoStaysSilent, "refusing": nekoRefuses} {
		t.Run(name, func(t *testing.T) {
			keepTunnel(t)
			synctest.Test(t, func(t *testing.T) {
				server := newDialedServer("server", answer)
				group := nekoCascade(t, nekoMembers(t, "own", server))
				proxies := map[string]constant.Proxy{"GLOBAL": group}
				gateNekoGroups(&config.Config{Proxies: proxies})
				tunnel.UpdateProxies(proxies, nil)
				tunnel.SetMode(tunnel.Global)
				tunnel.OnRunning()

				for range 300 {
					app, inbound := net.Pipe()
					go tunnel.Tunnel.HandleTCPConn(inbound, &constant.Metadata{
						NetWork: constant.TCP, Type: constant.TUN, DstIP: netip.MustParseAddr("192.0.2.1"), DstPort: 443,
					})
					go func() { _, _ = io.Copy(io.Discard, app) }()
					time.Sleep(2 * time.Second)
				}
				time.Sleep(constant.DefaultTCPTimeout)

				if dials := server.dials.Load(); dials < 30 || dials > 70 {
					t.Errorf("300 connections of apps in ten minutes dialed the dead server %d times, want a try every 10-15 s", dials)
				}
			})
		})
	}
}

func TestNekoRestingServerIsHeldNotDialed(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		nekoPutToRest(t, server)
		for range 4 {
			time.Sleep(nekoLongestRest)
			if err := nekoDial(t, server); !errors.Is(err, errNekoRefused) {
				t.Fatalf("the trial after a rest = %v, want it to reach the server", err)
			}
		}
		dialed.dials.Store(0)
		started := time.Now()

		err := nekoDial(t, server)

		var resting *nekoRestingError
		if !errors.As(err, &resting) || !errors.Is(err, errNekoRefused) {
			t.Errorf("held dial = %v, want a rest that names what failed", err)
		}
		if held := time.Since(started); held != 5*time.Second || dialed.dials.Load() != 0 {
			t.Errorf("held for %v with %d dials, want to wait like on a silent server and not to knock", held, dialed.dials.Load())
		}
	})
}

func TestNekoHeldDialTriesOnceTheRestIsOver(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		nekoPutToRest(t, server)
		answer := nekoAnswers
		dialed.answer.Store(&answer)
		started := time.Now()

		if err := nekoDial(t, server); err != nil || time.Since(started) != nekoShortestRest {
			t.Errorf("dial = %v after %v, want it served right after the rest", err, time.Since(started))
		}
	})
}

// mihomo stores the verdict just after the hook, within the tunnel's own pause before it asks the group again.
func TestNekoTestThatMovesTheGroupFreesHeldDials(t *testing.T) {
	for name, verdict := range map[string]struct {
		server string
		delay  uint16
	}{"another server passed": {"live", 80}, "its own test failed": {"dead", 0}} {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				dead, live := newDialedServer("dead", nekoRefuses), newDialedServer("live", nekoAnswers)
				dead.alive.Store(verdict.delay == 0)
				live.alive.Store(verdict.delay == 0)
				group := gatedCascade(t, nekoMembers(t, "own", dead, live))
				for range nekoRestAfter {
					_ = nekoDial(t, group)
				}
				time.AfterFunc(500*time.Millisecond, func() {
					dead.alive.Store(false)
					live.alive.Store(true)
					adapter.UrlTestHook("http://check.invalid/", verdict.server, verdict.delay, false)
				})
				started := time.Now()

				first, second := nekoDial(t, group), nekoDial(t, group)

				var resting *nekoRestingError
				if !errors.As(first, &resting) || second != nil || time.Since(started) != 500*time.Millisecond {
					t.Errorf("dials = %v, then %v after %v, want the live server as soon as it is known", first, second, time.Since(started))
				}
			})
		})
	}
}

func TestNekoServerThatIsBackServesEveryoneHeld(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		nekoPutToRest(t, server)
		time.Sleep(nekoShortestRest)
		answer := func(context.Context) error {
			time.Sleep(300 * time.Millisecond)
			return nil
		}
		dialed.answer.Store(&answer)

		started := time.Now()
		results := make(chan error)
		for range 10 {
			go func() { results <- nekoDial(t, server) }()
		}
		for range 10 {
			if err := <-results; err != nil {
				t.Errorf("dial to a server that is back = %v", err)
			}
		}

		if took := time.Since(started); took > time.Second {
			t.Errorf("everyone was served after %v, want right after the trial", took)
		}
		if dials := dialed.dials.Load(); dials != nekoRestAfter+10 {
			t.Errorf("server dialed %d times, want one trial and nine dials after it", dials)
		}
	})
}

func TestNekoPassedTestEndsTheRest(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		dialed.tests.Store(&[]constant.DelayHistory{{Time: time.Now(), Delay: 80}})
		time.Sleep(time.Millisecond)
		nekoPutToRest(t, server)
		answer := nekoAnswers
		dialed.answer.Store(&answer)

		if _, hold := server.conns.enter(t.Context()); hold == nil {
			t.Fatal("a test older than the failures ended the rest")
		}
		dialed.tests.Store(&[]constant.DelayHistory{{Time: time.Now(), Delay: 80}})
		started := time.Now()

		if err := nekoDial(t, server); err != nil || time.Since(started) != 0 {
			t.Errorf("dial after a passed test = %v after %v, want it served at once", err, time.Since(started))
		}
	})
}

// Twenty connections that were out together when the server died are one piece of news.
func TestNekoFailuresOfOneMomentMakeOneRest(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoStaysSilent)
		server := newNekoServer(dialed)
		for range 20 {
			go func() { _ = nekoDial(t, server) }()
		}
		time.Sleep(5*time.Second + nekoShortestRest)
		synctest.Wait()

		if _, hold := server.conns.enter(t.Context()); hold != nil {
			t.Errorf("server still rests, for %v in all", server.conns.pause)
		}
	})
}

func TestNekoDialOutOfTimeLeavesTheTrialToAFreshOne(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		nekoPutToRest(t, server)
		time.Sleep(nekoShortestRest)
		late, cancel := context.WithTimeout(t.Context(), nekoTrialTime-time.Millisecond)
		defer cancel()

		if _, hold := server.conns.enter(late); hold == nil {
			t.Error("a dial with no time for a slow handshake took the trial")
		}
		time.Sleep(nekoTrialIdle)
		if _, hold := server.conns.enter(late); hold != nil {
			t.Error("nobody fresher came, and the dial still may not try")
		}
	})
}

func TestNekoAbandonedTrialDoesNotHoldTheServer(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		nekoPutToRest(t, server)
		time.Sleep(nekoShortestRest)
		answer := nekoStaysSilent
		dialed.answer.Store(&answer)
		abandoned, cancel := context.WithCancel(t.Context())
		time.AfterFunc(time.Second, func() {
			back := nekoAnswers
			dialed.answer.Store(&back)
			cancel()
		})
		go func() { _, _ = server.DialContext(abandoned, &constant.Metadata{}) }()
		time.Sleep(time.Millisecond)
		started := time.Now()

		if err := nekoDial(t, server); err != nil || time.Since(started) > time.Second {
			t.Errorf("dial = %v after %v, want the trial passed on at once", err, time.Since(started))
		}
	})
}

func nekoPacketDial(t *testing.T, proxy constant.Proxy, metadata *constant.Metadata) error {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	_, err := proxy.ListenPacketContext(ctx, metadata)
	return err
}

func TestNekoPacketsRestApartFromConnections(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		dialed := newDialedServer("server", nekoRefuses)
		server := newNekoServer(dialed)
		for range 300 {
			go func() { _ = nekoPacketDial(t, server, &constant.Metadata{DstIP: netip.MustParseAddr("192.0.2.1")}) }()
			time.Sleep(2 * time.Second)
		}
		time.Sleep(constant.DefaultUDPTimeout)
		if dials := dialed.packets.Load(); dials < 30 || dials > 70 {
			t.Errorf("300 calls in ten minutes dialed the dead server %d times, want a try every 10-15 s", dials)
		}
		if _, hold := server.conns.enter(t.Context()); hold != nil {
			t.Error("a server without UDP lost its connections to it")
		}

		answer := nekoAnswers
		dialed.answer.Store(&answer)
		if err := nekoDial(t, server); err != nil {
			t.Fatal(err)
		}
		started := time.Now()
		if err := nekoPacketDial(t, server, &constant.Metadata{}); err != nil || time.Since(started) != 0 {
			t.Errorf("packets = %v after %v, want them served as soon as the server answered a connection", err, time.Since(started))
		}
	})
}

func TestNekoUnknownDestinationSaysNothingOfTheServer(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		server := newNekoServer(newDialedServer("server", nekoRefuses))
		for range 10 {
			_ = nekoPacketDial(t, server, &constant.Metadata{Host: "unknown.invalid"})
		}
		if server.packets.failures != 0 {
			t.Errorf("%d failed lookups counted against the server", server.packets.failures)
		}
	})
}

type lateHandshakeServer struct {
	*dialedServer
	failure error
}

func (s *lateHandshakeServer) DialContext(ctx context.Context, metadata *constant.Metadata) (constant.Conn, error) {
	conn, err := s.dialedServer.DialContext(ctx, metadata)
	return &lateHandshakeConn{Conn: conn, failure: s.failure}, err
}

type lateHandshakeConn struct {
	constant.Conn
	failure error
}

func (c *lateHandshakeConn) NeedHandshake() bool { return true }

func (c *lateHandshakeConn) Write(b []byte) (int, error) { return len(b), c.failure }

func TestNekoServerFailsWithItsFirstBytes(t *testing.T) {
	server := newNekoServer(&lateHandshakeServer{newDialedServer("server", nekoAnswers), io.ErrUnexpectedEOF})
	for range nekoRestAfter {
		conn, err := server.DialContext(t.Context(), &constant.Metadata{})
		if err != nil {
			t.Fatal(err)
		}
		_, _ = conn.Write([]byte("hello"))
		_ = conn.Close()
	}

	if _, hold := server.conns.enter(t.Context()); hold == nil || !errors.Is(hold.cause, io.ErrUnexpectedEOF) {
		t.Errorf("hold = %+v, want a server that drops every handshake to rest", hold)
	}
}

func TestNekoRestIsOnlyForServersADialSpeaksOf(t *testing.T) {
	for kind, want := range map[constant.AdapterType]bool{
		constant.Vless: true, constant.Hysteria2: true, constant.Shadowsocks: true,
		constant.Direct: false, constant.Reject: false, constant.WireGuard: false, constant.Socks5: false,
		constant.Selector: false, constant.Fallback: false,
	} {
		server := newDialedServer("server", nekoAnswers)
		server.kind = kind
		if got := restsNekoServer(server); got != want {
			t.Errorf("%s rests = %v, want %v", kind, got, want)
		}
	}
}
