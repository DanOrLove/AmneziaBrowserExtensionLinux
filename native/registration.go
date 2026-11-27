package main

import (
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

const nativeHostName = "com.amnezia.browser_vpn"

type extensionSigningKey struct {
	Key string `json:"key"`
}

type nativeHostManifest struct {
	Name           string   `json:"name"`
	Description    string   `json:"description"`
	Path           string   `json:"path"`
	Type           string   `json:"type"`
	AllowedOrigins []string `json:"allowed_origins"`
}

// browserConfigDirs — каталоги профилей браузеров на Chromium внутри XDG_CONFIG_HOME.
// Имена совпадают с путями, которые браузеры читают на Linux:
// ~/.config/google-chrome/NativeMessagingHosts/ и т.д.
var browserConfigDirs = []struct {
	Dir         string
	Executables []string
}{
	{Dir: "google-chrome", Executables: []string{"google-chrome", "google-chrome-stable"}},
	{Dir: "google-chrome-for-testing", Executables: []string{"google-chrome-for-testing"}},
	{Dir: "google-chrome-beta", Executables: []string{"google-chrome-beta"}},
	{Dir: "google-chrome-dev", Executables: []string{"google-chrome-dev", "google-chrome-unstable"}},
	{Dir: "google-chrome-unstable", Executables: []string{"google-chrome-unstable"}},
	{Dir: "chromium", Executables: []string{"chromium", "chromium-browser"}},
	{Dir: "microsoft-edge", Executables: []string{"microsoft-edge", "microsoft-edge-stable"}},
	{Dir: filepath.Join("BraveSoftware", "Brave-Browser"), Executables: []string{"brave-browser", "brave-browser-stable"}},
	{Dir: "vivaldi", Executables: []string{"vivaldi", "vivaldi-stable"}},
}

// extensionIDFromKey повторяет алгоритм Chrome: SHA-256 от ключа расширения,
// первые 16 байт, каждый полубайт превращается в букву a..p.
func extensionIDFromKey(publicKey string) (string, error) {
	key, err := base64.StdEncoding.DecodeString(strings.TrimSpace(publicKey))
	if err != nil || len(key) == 0 {
		return "", errors.New("manifest.json расширения должен содержать корректный base64-ключ key")
	}
	checksum := sha256.Sum256(key)
	builder := make([]byte, 0, 32)
	for _, value := range checksum[:16] {
		builder = append(builder, 'a'+value>>4, 'a'+value&0x0f)
	}
	return string(builder), nil
}

func configHomeDir() (string, error) {
	if configHome := os.Getenv("XDG_CONFIG_HOME"); configHome != "" && filepath.IsAbs(configHome) {
		return configHome, nil
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return "", fmt.Errorf("cannot locate the current user's home directory: %w", err)
	}
	return filepath.Join(home, ".config"), nil
}

func browserIsPresent(configHome, dir string, executables []string) bool {
	if _, err := os.Stat(filepath.Join(configHome, dir)); err == nil {
		return true
	}
	for _, executable := range executables {
		if _, err := exec.LookPath(executable); err == nil {
			return true
		}
	}
	return false
}

// nativeHostManifestPaths возвращает файлы манифестов Native Messaging.
// При установке берутся только найденные браузеры; если не найден ни один,
// манифест пишется для всех известных путей, чтобы заработать после первого
// запуска браузера. При удалении возвращаются все пути.
func nativeHostManifestPaths(all bool) ([]string, error) {
	configHome, err := configHomeDir()
	if err != nil {
		return nil, err
	}
	manifestName := nativeHostName + ".json"
	paths := make([]string, 0, len(browserConfigDirs))
	for _, browser := range browserConfigDirs {
		if !all && !browserIsPresent(configHome, browser.Dir, browser.Executables) {
			continue
		}
		paths = append(paths, filepath.Join(configHome, browser.Dir, "NativeMessagingHosts", manifestName))
	}
	if len(paths) == 0 && !all {
		return nativeHostManifestPaths(true)
	}
	return paths, nil
}

func registerNativeHost(uninstall bool) error {
	if uninstall {
		paths, err := nativeHostManifestPaths(true)
		if err != nil {
			return err
		}
		removed := 0
		for _, path := range paths {
			if removeErr := os.Remove(path); removeErr == nil {
				removed++
			} else if !errors.Is(removeErr, os.ErrNotExist) {
				return fmt.Errorf("cannot remove Native Messaging manifest %q: %w", path, removeErr)
			}
		}
		fmt.Printf("Native Messaging registration removed (files deleted: %d).\n", removed)
		return nil
	}

	paths, err := nativeHostManifestPaths(false)
	if err != nil {
		return err
	}
	executable, err := os.Executable()
	if err != nil {
		return fmt.Errorf("cannot locate the native host: %w", err)
	}
	if resolved, resolveErr := filepath.EvalSymlinks(executable); resolveErr == nil {
		executable = resolved
	}
	executable, err = filepath.Abs(executable)
	if err != nil {
		return fmt.Errorf("cannot resolve the native host path: %w", err)
	}

	// ID берём из установленной копии расширения: <app>/native/../extension/manifest.json
	extensionManifest := filepath.Join(filepath.Dir(executable), "..", "extension", "manifest.json")
	keyBytes, err := os.ReadFile(extensionManifest)
	if err != nil {
		return fmt.Errorf("cannot read extension/manifest.json (%s): %w", extensionManifest, err)
	}
	var extension extensionSigningKey
	if err := json.Unmarshal(keyBytes, &extension); err != nil {
		return fmt.Errorf("cannot parse extension/manifest.json: %w", err)
	}
	extensionID, err := extensionIDFromKey(extension.Key)
	if err != nil {
		return err
	}

	manifestBytes, err := json.Marshal(nativeHostManifest{
		Name:           nativeHostName,
		Description:    "Local AmneziaWG SOCKS5 tunnel for Chromium on Linux",
		Path:           executable,
		Type:           "stdio",
		AllowedOrigins: []string{"chrome-extension://" + extensionID + "/"},
	})
	if err != nil {
		return fmt.Errorf("cannot create Native Messaging manifest: %w", err)
	}
	if err := os.Chmod(executable, 0o700); err != nil {
		return fmt.Errorf("cannot make the native host executable: %w", err)
	}

	written := make([]string, 0, len(paths))
	for _, path := range paths {
		if mkdirErr := os.MkdirAll(filepath.Dir(path), 0o700); mkdirErr != nil {
			fmt.Fprintf(os.Stderr, "warning: cannot create %q: %v\n", filepath.Dir(path), mkdirErr)
			continue
		}
		if writeErr := os.WriteFile(path, manifestBytes, 0o600); writeErr != nil {
			fmt.Fprintf(os.Stderr, "warning: cannot write %q: %v\n", path, writeErr)
			continue
		}
		written = append(written, path)
	}
	if len(written) == 0 {
		return errors.New("cannot write any Native Messaging manifest; check permissions in the browser configuration directories")
	}

	fmt.Printf("Native Messaging host registered for the current user (%d directories):\n", len(written))
	for _, path := range written {
		fmt.Printf("  %s\n", path)
	}
	fmt.Printf("Extension ID: %s\n", extensionID)
	fmt.Printf("Host path:    %s\n", executable)
	return nil
}
