package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/amnezia-vpn/amneziawg-go/v3/conn"
	"github.com/amnezia-vpn/amneziawg-go/v3/device"
	"github.com/amnezia-vpn/amneziawg-go/v3/tun/netstack"
)

// TestProxyStateFormats проверяет чтение proxy.pid: формат "PID PORT" и старый "PID".
func TestProxyStateFormats(t *testing.T) {
	dir := t.TempDir()
	if err := writeProxyState(dir, 4321, 1083); err != nil {
		t.Fatalf("writeProxyState: %v", err)
	}
	pid, port, err := readProxyState(dir)
	if err != nil {
		t.Fatalf("readProxyState: %v", err)
	}
	if pid != 4321 || port != 1083 {
		t.Fatalf("неверное состояние: pid=%d port=%d", pid, port)
	}

	if err := os.WriteFile(filepath.Join(dir, "proxy.pid"), []byte("4321\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	pid, port, err = readProxyState(dir)
	if err != nil {
		t.Fatalf("readProxyState (старый формат): %v", err)
	}
	if pid != 4321 || port != defaultProxyPort {
		t.Fatalf("старый формат: pid=%d port=%d", pid, port)
	}

	if err := os.WriteFile(filepath.Join(dir, "proxy.pid"), []byte("garbage\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, _, err := readProxyState(dir); err == nil {
		t.Fatal("мусор в proxy.pid должен давать ошибку")
	}
}

// TestIpcSetAcceptsParsedConfig прогоняет конфиг через настоящий device.IpcSet:
// именно здесь всплывают неподдерживаемые ключи и неверный endpoint.
func TestIpcSetAcceptsParsedConfig(t *testing.T) {
	cfg, err := parseConfig(amneziaConfig(""))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	assertIpcAccepted(t, cfg)
}

func assertIpcAccepted(t *testing.T, cfg *wgConfig) {
	t.Helper()
	if err := resolveEndpoint(cfg); err != nil {
		t.Fatalf("resolveEndpoint: %v", err)
	}
	tun, _, err := netstack.CreateNetTUN(cfg.addresses, cfg.dns, cfg.mtu)
	if err != nil {
		t.Fatalf("CreateNetTUN: %v", err)
	}
	dev := device.NewDevice(tun, conn.NewDefaultBind(), device.NewLogger(device.LogLevelSilent, ""))
	defer dev.Close()
	if err := dev.IpcSet(cfg.ipc.String()); err != nil {
		t.Fatalf("IpcSet отклонил конфиг: %v", err)
	}
	if err := dev.Up(); err != nil {
		t.Fatalf("device.Up: %v", err)
	}
}

// TestLocalProfiles разбирает реальные профили из AMNEZIA_TEST_PROFILES
// (список путей через os.PathListSeparator). Сами конфиги в репозиторий не попадают.
func TestLocalProfiles(t *testing.T) {
	list := os.Getenv("AMNEZIA_TEST_PROFILES")
	if list == "" {
		t.Skip("AMNEZIA_TEST_PROFILES не задан")
	}
	for _, path := range filepath.SplitList(list) {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		content, err := os.ReadFile(path)
		if err != nil {
			t.Errorf("%s: %v", path, err)
			continue
		}
		cfg, err := parseConfig(string(content))
		if err != nil {
			t.Errorf("%s: разбор не удался: %v", path, err)
			continue
		}
		if len(cfg.addresses) == 0 || len(cfg.dns) == 0 {
			t.Errorf("%s: пустые Address или DNS", path)
		}
		t.Logf("%s: адреса=%v dns=%v mtu=%d пропущено=%v", filepath.Base(path), cfg.addresses, cfg.dns, cfg.mtu, cfg.ignored)
		assertIpcAccepted(t, cfg)
	}
}
