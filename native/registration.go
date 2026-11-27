package main

import (
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"os"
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

// nativeHostManifestPaths возвращает файлы манифестов Native Messaging для
// браузеров на Chromium текущего пользователя.
func nativeHostManifestPaths() ([]string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return nil, fmt.Errorf("cannot locate the current user's home directory: %w", err)
	}
	configHome := os.Getenv("XDG_CONFIG_HOME")
	if configHome == "" || !filepath.IsAbs(configHome) {
		configHome = filepath.Join(home, ".config")
	}
	manifestName := nativeHostName + ".json"
	browsers := []string{
		"google-chrome",
		"google-chrome-for-testing",
		"chromium",
		"microsoft-edge",
		filepath.Join("BraveSoftware", "Brave-Browser"),
		"vivaldi",
	}
	paths := make([]string, 0, len(browsers))
	for _, browser := range browsers {
		paths = append(paths, filepath.Join(configHome, browser, "NativeMessagingHosts", manifestName))
	}
	return paths, nil
}

func registerNativeHost(uninstall bool) error {
	paths, err := nativeHostManifestPaths()
	if err != nil {
		return err
	}

	if uninstall {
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
