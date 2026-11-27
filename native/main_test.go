package main

import (
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/amnezia-vpn/amneziawg-go/v3/conn"
	"github.com/amnezia-vpn/amneziawg-go/v3/device"
	"github.com/amnezia-vpn/amneziawg-go/v3/tun/netstack"
)

func testKey() string {
	return base64.StdEncoding.EncodeToString(make([]byte, 32))
}

func amneziaConfig(extra string) string {
	return "[Interface]\n" +
		"PrivateKey = " + testKey() + "\n" +
		"Address = 10.8.1.2/32\n" +
		"Jc = 4\nJmin = 40\nJmax = 70\nS1 = 30\nS2 = 40\n" +
		"H1 = 1234\nH2 = 2345\nH3 = 3456\nH4 = 4567\n" +
		extra +
		"\n[Peer]\n" +
		"PublicKey = " + testKey() + "\n" +
		"AllowedIPs = 0.0.0.0/0, ::/0\n" +
		"Endpoint = 1.2.3.4:51820\n" +
		"PersistentKeepalive = 25\n"
}

func TestAmneziaConfigParses(t *testing.T) {
	cfg, err := parseConfig(amneziaConfig(""))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if err := resolveEndpoint(cfg); err != nil {
		t.Fatalf("resolveEndpoint: %v", err)
	}
	ipc := cfg.ipc.String()
	for _, want := range []string{
		"jc=4", "jmin=40", "jmax=70", "s1=30", "s2=40", "h1=1234", "h4=4567",
		"persistent_keepalive_interval=25", "endpoint=1.2.3.4:51820",
	} {
		if !strings.Contains(ipc, want+"\n") {
			t.Errorf("ipc missing %q:\n%s", want, ipc)
		}
	}
	if len(cfg.ignored) != 0 {
		t.Errorf("unexpected ignored keys: %v", cfg.ignored)
	}
	if len(cfg.dns) != 1 || cfg.dns[0].String() != "1.1.1.1" {
		t.Errorf("expected default DNS 1.1.1.1, got %v", cfg.dns)
	}
	if len(cfg.addresses) != 1 || cfg.addresses[0].String() != "10.8.1.2" {
		t.Errorf("unexpected addresses: %v", cfg.addresses)
	}
}

func TestWgQuickExtrasAreIgnored(t *testing.T) {
	extra := "DNS = 1.1.1.1, 8.8.8.8\nTable = off\nPreUp = echo hi\nPostUp = route add\nJ1 = 5\nMTU = 1280\n"
	cfg, err := parseConfig(amneziaConfig(extra))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	ipc := cfg.ipc.String()
	for _, banned := range []string{"table=", "preup=", "postup=", "j1=", "mtu=", "dns="} {
		if strings.Contains(ipc, banned) {
			t.Errorf("ipc must not contain %q:\n%s", banned, ipc)
		}
	}
	joined := strings.Join(cfg.ignored, ",")
	for _, want := range []string{"table", "preup", "postup", "j1"} {
		if !strings.Contains(joined, want) {
			t.Errorf("ignored keys missing %q (got %v)", want, cfg.ignored)
		}
	}
	if cfg.mtu != 1280 {
		t.Errorf("MTU not applied: %d", cfg.mtu)
	}
	if len(cfg.dns) != 2 {
		t.Errorf("expected 2 DNS servers, got %v", cfg.dns)
	}
	if !strings.Contains(successMessage(cfg, defaultProxyPort), "table") {
		t.Errorf("success message should mention skipped keys: %s", successMessage(cfg, defaultProxyPort))
	}
}

func TestMissingRequiredFields(t *testing.T) {
	if _, err := parseConfig("[Interface]\nPrivateKey = " + testKey() + "\nAddress = 10.0.0.2/32\n"); err == nil {
		t.Fatal("expected an error for an incomplete config")
	}
}

func TestHexKeysAccepted(t *testing.T) {
	const hexKey = "0000000000000000000000000000000000000000000000000000000000000000"
	source := "[Interface]\nPrivateKey = " + hexKey + "\nAddress = 10.0.0.2/32\nDNS = 1.1.1.1\n" +
		"[Peer]\nPublicKey = " + hexKey + "\nAllowedIPs = 0.0.0.0/0\nEndpoint = 1.2.3.4:51820\n"
	cfg, err := parseConfig(source)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !strings.Contains(cfg.ipc.String(), "private_key="+hexKey) {
		t.Errorf("hex key not converted: %s", cfg.ipc.String())
	}
}

func TestCommentsIgnored(t *testing.T) {
	source := "# leading comment\n[Interface]\nPrivateKey = " + testKey() + " # inline\n" +
		"Address = 10.0.0.2/32 ; trailing\nDNS = 1.1.1.1\n" +
		"[Peer]\nPublicKey = " + testKey() + "\nAllowedIPs = 0.0.0.0/0\nEndpoint = 1.2.3.4:51820\n"
	if _, err := parseConfig(source); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
}

// TestEndpointHostnameResolved проверяет, что домен в Endpoint превращается в IP:
// amneziawg-go не принимает имена в UAPI-ключе endpoint.
func TestEndpointHostnameResolved(t *testing.T) {
	source := "[Interface]\nPrivateKey = " + testKey() + "\nAddress = 10.0.0.2/32\nDNS = 1.1.1.1\n" +
		"[Peer]\nPublicKey = " + testKey() + "\nAllowedIPs = 0.0.0.0/0\nEndpoint = localhost:51820\n"
	cfg, err := parseConfig(source)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if err := resolveEndpoint(cfg); err != nil {
		t.Fatalf("resolveEndpoint: %v", err)
	}
	if !strings.Contains(cfg.ipc.String(), "endpoint=127.0.0.1:51820") {
		t.Errorf("ожидался endpoint=127.0.0.1:51820, получено:\n%s", cfg.ipc.String())
	}
}

// TestProxyStateFormats проверяет чтение proxy.pid: новый формат "PID PORT" и старый "PID".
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
}

// TestRepositoriesManifestKey сверяет ID расширения с алгоритмом Chrome.
func TestRepositoriesManifestKey(t *testing.T) {
	path := filepath.Join("..", "extension", "manifest.json")
	data, err := os.ReadFile(path)
	if err != nil {
		t.Skip("extension/manifest.json недоступен")
	}
	var manifest extensionSigningKey
	if err := json.Unmarshal(data, &manifest); err != nil {
		t.Fatalf("manifest: %v", err)
	}
	id, err := extensionIDFromKey(manifest.Key)
	if err != nil {
		t.Fatalf("extensionIDFromKey: %v", err)
	}
	if id != "akjpnipbkblfnofcjkpakgkihnkhpamb" {
		t.Fatalf("неожиданный ID расширения: %s", id)
	}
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

func TestIpcSetAcceptsParsedConfig(t *testing.T) {
	cfg, err := parseConfig(amneziaConfig(""))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	assertIpcAccepted(t, cfg)
}

// TestLocalProfiles разбирает реальные профили из AMNEZIA_TEST_PROFILES
// (список путей, разделитель — двоеточие). Сами конфиги в репозиторий не попадают.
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
