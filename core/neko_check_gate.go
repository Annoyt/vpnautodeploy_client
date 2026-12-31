// NekoVPN (Annoyt/vpnautodeploy_client): failed connections may ask for a test of the servers only so often.
// Why, and what it was measured to save: docs/IDLE-CPU.md.

package core

import (
	"slices"
	"sync"
	"sync/atomic"
	"time"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
)

const (
	nekoShortestCheckPause = 10 * time.Second
	nekoLongestCheckPause  = time.Minute
)

var nekoGates atomic.Pointer[[]*nekoCheckGate]

// nekoCheckGate is a provider as the groups see it.
type nekoCheckGate struct {
	cp.ProxyProvider
	own map[constant.Proxy]*nekoServer

	mu      sync.Mutex
	running chan struct{}
	round   int
	pause   time.Duration
	opensAt time.Time

	membersMu sync.Mutex
	members   []constant.Proxy
	version   uint32
}

func (g *nekoCheckGate) Proxies() []constant.Proxy {
	g.membersMu.Lock()
	defer g.membersMu.Unlock()
	version := g.Version()
	if g.members == nil || g.version != version {
		g.version, g.members = version, nil
		for _, proxy := range g.ProxyProvider.Proxies() {
			if server, ok := g.own[proxy]; ok {
				proxy = server
			} else if restsNekoServer(proxy) {
				proxy = newNekoServer(proxy)
			}
			g.members = append(g.members, proxy)
		}
	}
	return g.members
}

// HealthCheck is what a group calls after failed dials; the timer and the host's own tests do not pass here.
func (g *nekoCheckGate) HealthCheck() {
	g.mu.Lock()
	if running := g.running; running != nil {
		g.mu.Unlock()
		<-running
		return
	}
	started := time.Now()
	if started.Before(g.opensAt) {
		g.mu.Unlock()
		return
	}
	running, round := make(chan struct{}), g.round
	g.running = running
	g.mu.Unlock()

	g.ProxyProvider.HealthCheck()
	answered := slices.ContainsFunc(g.ProxyProvider.Proxies(), func(proxy constant.Proxy) bool {
		return nekoAnsweredSince(proxy, started)
	})

	g.mu.Lock()
	defer g.mu.Unlock()
	g.running = nil
	close(running)
	if g.round != round {
		return
	}
	if answered {
		g.pause = 0
	}
	g.pause = min(max(g.pause*2, nekoShortestCheckPause), nekoLongestCheckPause)
	g.opensAt = time.Now().Add(g.pause)
}

func (g *nekoCheckGate) open() {
	g.mu.Lock()
	g.round++
	g.pause, g.opensAt = 0, time.Time{}
	g.mu.Unlock()

	g.eachServer((*nekoServer).wake)
}

func (g *nekoCheckGate) eachServer(do func(*nekoServer)) {
	for _, proxy := range g.Proxies() {
		if server, ok := proxy.(*nekoServer); ok {
			do(server)
		}
	}
}

// Providers returns the group's own slice, so what is put there is what the group dials and tests through.
func gateNekoGroups(cfg *config.Config) {
	own := map[constant.Proxy]*nekoServer{}
	for _, proxy := range cfg.Proxies {
		if restsNekoServer(proxy) {
			own[proxy] = newNekoServer(proxy)
		}
	}
	gates := map[cp.ProxyProvider]*nekoCheckGate{}
	all := []*nekoCheckGate{}
	for _, proxy := range cfg.Proxies {
		group, ok := proxy.Adapter().(outboundgroup.ProxyGroup)
		if !ok {
			continue
		}
		providers := group.Providers()
		for i, provider := range providers {
			gate := gates[provider]
			if gate == nil {
				gate = &nekoCheckGate{ProxyProvider: provider, own: own}
				gates[provider] = gate
				all = append(all, gate)
			}
			providers[i] = gate
		}
	}
	nekoGates.Store(&all)
}

// forgetNekoFailures is for a new network or a new start: what failed before says nothing about now.
func forgetNekoFailures() {
	for _, gate := range runningNekoGates() {
		gate.open()
	}
}

// noteNekoTest sends the dials held at a server back to their group, which picks anew after a test passed or this
// server failed its own.
func noteNekoTest(name string, delay uint16) {
	for _, gate := range runningNekoGates() {
		gate.eachServer(func(server *nekoServer) {
			if delay > 0 || server.Name() == name {
				server.tell()
			}
		})
	}
}

func runningNekoGates() []*nekoCheckGate {
	if gates := nekoGates.Load(); gates != nil {
		return *gates
	}
	return nil
}
