package core

import (
	"testing"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

const nekoPickTestUrl = "http://check.invalid/"

// lateProvider hands out its members once load is called, like a provider
// that is still being downloaded when the picks are restored.
type lateProvider struct {
	cp.ProxyProvider
	loaded bool
}

func (p *lateProvider) Proxies() []constant.Proxy {
	if !p.loaded {
		return nil
	}
	return p.ProxyProvider.Proxies()
}

func (p *lateProvider) Version() uint32 {
	if !p.loaded {
		return 0
	}
	return p.ProxyProvider.Version() + 1
}

// deadProxy has failed its last check, like a server the filter cut off.
type deadProxy struct{ constant.Proxy }

func (deadProxy) AliveForTestUrl(string) bool { return false }

func nekoMembers(t *testing.T, name string, members ...constant.Proxy) cp.ProxyProvider {
	t.Helper()
	health := provider.NewHealthCheck(members, "", 0, 0, true, nil)
	pd, err := provider.NewCompatibleProvider(name, members, health)
	if err != nil {
		t.Fatal(err)
	}
	return pd
}

func nekoCascade(t *testing.T, providers ...cp.ProxyProvider) constant.Proxy {
	t.Helper()
	group, err := outboundgroup.NewFallback(
		outboundgroup.GroupCommonOption{Name: "Cascade", URL: nekoPickTestUrl},
		outboundgroup.FallbackOption{},
		nil,
		providers,
	)
	if err != nil {
		t.Fatal(err)
	}
	proxy := adapter.NewProxy(group)
	tunnel.UpdateProxies(map[string]constant.Proxy{"Cascade": proxy}, nil)
	t.Cleanup(func() {
		tunnel.UpdateProxies(nil, nil)
		patchSelectGroup(nil)
	})
	return proxy
}

// The subscription no longer has the server the app remembers: the group has
// to look for a live one, not sit on its dead first member.
func TestNekoLostPickLeavesTheFallbackLookingForALiveServer(t *testing.T) {
	cascade := nekoCascade(t, nekoMembers(t, "own", deadProxy{namedProxy("first")}, namedProxy("second")))

	patchSelectGroup(map[string]string{"Cascade": "a server the profile dropped"})

	if got := groupNow(t, cascade); got != "second" {
		t.Fatalf("Cascade runs on %q, want the live server", got)
	}
}

func TestNekoPickTheFallbackHasIsRestored(t *testing.T) {
	cascade := nekoCascade(t, nekoMembers(t, "own", namedProxy("first"), namedProxy("second")))

	patchSelectGroup(map[string]string{"Cascade": "second"})

	if got := groupNow(t, cascade); got != "second" {
		t.Fatalf("Cascade runs on %q, want the restored pick", got)
	}
}

func TestNekoPickWaitsForTheProviderThatBringsIt(t *testing.T) {
	late := &lateProvider{ProxyProvider: nekoMembers(t, "late", namedProxy("late server"))}
	cascade := nekoCascade(t, nekoMembers(t, "own", namedProxy("first")), late)

	patchSelectGroup(map[string]string{"Cascade": "late server"})
	restoreAwaitedPicks()
	if got := groupNow(t, cascade); got != "first" {
		t.Fatalf("Cascade runs on %q before the provider has loaded", got)
	}

	late.loaded = true
	restoreAwaitedPicks()
	if got := groupNow(t, cascade); got != "late server" {
		t.Fatalf("Cascade runs on %q, want the pick its provider brought", got)
	}
}

func TestNekoPickMadeMeanwhileBeatsTheAwaitedOne(t *testing.T) {
	late := &lateProvider{ProxyProvider: nekoMembers(t, "late", namedProxy("late server"))}
	cascade := nekoCascade(t, nekoMembers(t, "own", namedProxy("first"), namedProxy("second")), late)

	patchSelectGroup(map[string]string{"Cascade": "late server"})
	if message := handleChangeProxy(&ChangeProxyParams{GroupName: "Cascade", ProxyName: "second"}).Message; message != "" {
		t.Fatal(message)
	}
	late.loaded = true
	restoreAwaitedPicks()

	if got := groupNow(t, cascade); got != "second" {
		t.Fatalf("Cascade runs on %q, want what the person picked last", got)
	}
}
