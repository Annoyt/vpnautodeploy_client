package core

import (
	"context"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

// testedProvider counts the rounds of tests its group asks for. A round under a group takes no time here: the group
// holds a mutex through it, and synctest does not move the clock past a mutex.
type testedProvider struct {
	cp.ProxyProvider
	rounds atomic.Int32
	lasts  time.Duration
	round  func()
}

func (p *testedProvider) HealthCheck() {
	p.rounds.Add(1)
	time.Sleep(p.lasts)
	if p.round != nil {
		p.round()
	}
}

func gatedCascade(t *testing.T, providers ...cp.ProxyProvider) constant.Proxy {
	t.Helper()
	group := nekoCascade(t, providers...)
	gateNekoGroups(&config.Config{Proxies: map[string]constant.Proxy{"Cascade": group}})
	t.Cleanup(func() { nekoGates.Store(nil) })
	return group
}

// nekoApps dials as that many apps would, each a second after its last answer.
func nekoApps(t *testing.T, group constant.Proxy, apps int, lasts time.Duration) {
	t.Helper()
	end := time.Now().Add(lasts)
	var all sync.WaitGroup
	for range apps {
		all.Go(func() {
			for time.Now().Before(end) {
				_ = nekoDial(t, group)
				time.Sleep(time.Second)
			}
		})
	}
	all.Wait()
}

func TestNekoFailuresTestTheServersLessAndLess(t *testing.T) {
	for name, answer := range map[string]func(context.Context) error{"silent": nekoStaysSilent, "refusing": nekoRefuses} {
		for _, apps := range []int{1, 20} {
			t.Run(fmt.Sprintf("%s server, %d apps", name, apps), func(t *testing.T) {
				synctest.Test(t, func(t *testing.T) {
					provider := &testedProvider{ProxyProvider: nekoMembers(t, "own", newDialedServer("server", answer))}
					group := gatedCascade(t, provider)

					nekoApps(t, group, apps, 30*time.Minute)

					if rounds := provider.rounds.Load(); rounds < 25 || rounds > 35 {
						t.Errorf("half an hour of failures asked for %d rounds of tests, want pauses growing to a minute", rounds)
					}
				})
			})
		}
	}
}

func TestNekoThirdFailureInARowTestsTheServers(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		closes := func(context.Context) error { return io.ErrUnexpectedEOF }
		provider := &testedProvider{ProxyProvider: nekoMembers(t, "own", newDialedServer("server", closes))}
		group := gatedCascade(t, provider)

		for range 3 {
			_ = nekoDial(t, group)
		}
		synctest.Wait()

		if rounds := provider.rounds.Load(); rounds != 1 {
			t.Errorf("%d rounds, want the group to look for another server as soon as this one rests", rounds)
		}
	})
}

func TestNekoAnsweredTestKeepsThePauseShort(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		server := newDialedServer("server", nekoRefuses)
		provider := &testedProvider{ProxyProvider: nekoMembers(t, "own", server), lasts: time.Second}
		provider.round = func() { server.tests.Store(&[]constant.DelayHistory{{Time: time.Now(), Delay: 80}}) }
		gate := &nekoCheckGate{ProxyProvider: provider}

		for range 5 {
			gate.HealthCheck()
			time.Sleep(nekoShortestCheckPause)
		}

		if rounds := provider.rounds.Load(); rounds != 5 {
			t.Errorf("%d rounds, want one after every shortest pause while a server answers", rounds)
		}
	})
}

func TestNekoGroupsShareARunningRound(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		provider := &testedProvider{ProxyProvider: nekoMembers(t, "own", newDialedServer("server", nekoRefuses)), lasts: 8 * time.Second}
		gate := &nekoCheckGate{ProxyProvider: provider}
		go gate.HealthCheck()
		time.Sleep(time.Second)
		started := time.Now()

		gate.HealthCheck()

		if waited := time.Since(started); waited != 7*time.Second || provider.rounds.Load() != 1 {
			t.Errorf("second group waited %v for %d rounds, want the end of the running one", waited, provider.rounds.Load())
		}
	})
}

func TestNekoNewNetworkOrStartForgetsWhatFailed(t *testing.T) {
	for name, event := range map[string]func(){"network": handleNetworkChanged, "start": handleStartListener} {
		t.Run(name, func(t *testing.T) {
			withCurrentConfig(t, nil)
			t.Cleanup(func() { isRunning.Store(false) })
			synctest.Test(t, func(t *testing.T) {
				server := newDialedServer("server", nekoRefuses)
				provider := &testedProvider{ProxyProvider: nekoMembers(t, "own", server)}
				group := gatedCascade(t, provider)
				nekoApps(t, group, 5, time.Minute)
				rounds := provider.rounds.Load()
				answer := nekoAnswers
				server.answer.Store(&answer)

				event()

				started := time.Now()
				if err := nekoDial(t, group); err != nil || time.Since(started) > 0 {
					t.Errorf("first dial after it = %v after %v", err, time.Since(started))
				}
				for _, gate := range runningNekoGates() {
					gate.HealthCheck()
				}
				if got := provider.rounds.Load(); got != rounds+1 {
					t.Errorf("%d rounds after it, want a new one at once", got-rounds)
				}
			})
		})
	}
}

const nekoGatedProfile = `
proxies:
  - {name: one, type: vless, server: 192.0.2.1, port: 443, uuid: 00000000-0000-0000-0000-000000000001}
  - {name: two, type: vless, server: 192.0.2.2, port: 443, uuid: 00000000-0000-0000-0000-000000000001}
proxy-providers:
  spare:
    type: inline
    payload:
      - {name: three, type: vless, server: 192.0.2.3, port: 443, uuid: 00000000-0000-0000-0000-000000000001}
proxy-groups:
  - {name: VPN, type: select, proxies: [Calls, one, DIRECT], use: [spare]}
  - {name: Calls, type: select, proxies: [one, two], use: [spare]}
rules: ['MATCH,VPN']
`

// mihomo asks a group's providers for its servers and its tests; were Providers to return a copy, both would pass us by.
func TestNekoAppliedProfileRestsTheServersOfEveryGroup(t *testing.T) {
	home := t.TempDir()
	previous := constant.Path.HomeDir()
	constant.SetHomeDir(home)
	t.Cleanup(func() {
		constant.SetHomeDir(previous)
		nekoGates.Store(nil)
	})
	withCurrentConfig(t, nil)
	keepTunnel(t)
	if err := os.WriteFile(filepath.Join(home, "config.yaml"), []byte(nekoGatedProfile), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := applyConfig(&SetupParams{}); err != nil {
		t.Fatal(err)
	}

	proxies := tunnel.Proxies()
	seen := map[string]map[string]constant.Proxy{}
	for _, name := range []string{"VPN", "Calls", globalProxyName} {
		group, ok := proxies[name].Adapter().(outboundgroup.ProxyGroup)
		if !ok {
			t.Fatalf("%s is not a group", name)
		}
		for _, provider := range group.Providers() {
			if _, ok := provider.(*nekoCheckGate); !ok {
				t.Errorf("%s tests %s past the gate", name, provider.Name())
			}
		}
		seen[name] = map[string]constant.Proxy{}
		for _, proxy := range group.Proxies() {
			seen[name][proxy.Name()] = proxy
			_, rests := proxy.(*nekoServer)
			if want := proxy.Type() == constant.Vless; rests != want {
				t.Errorf("%s in %s rests = %v, want %v", proxy.Name(), name, rests, want)
			}
		}
	}
	for _, server := range []string{"one", "three"} {
		if seen["VPN"][server] == nil || seen["VPN"][server] != seen["Calls"][server] {
			t.Errorf("groups keep their own count of failures for %s", server)
		}
	}
}
