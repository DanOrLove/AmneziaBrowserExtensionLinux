//go:build !linux

package main

import "syscall"

// Файл нужен только чтобы go vet/go test собирались вне Linux.
// Реальный запуск туннеля поддерживается только на Linux (см. process_linux.go).

func detachedProcessAttributes() *syscall.SysProcAttr { return nil }

func processAlive(pid int) bool { return false }
