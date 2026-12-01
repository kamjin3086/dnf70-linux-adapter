//go:build windows

// Read-only 32-bit probe, built with GOOS=windows GOARCH=386 go build.
package main

import (
	"fmt"
	"os"
	"syscall"
)

func main() {
	cp, _, _ := syscall.NewLazyDLL("kernel32.dll").NewProc("GetACP").Call()
	report := fmt.Sprintf("Win32 GetACP: %d\n", cp)
	fmt.Print(report)
	if err := os.WriteFile(`Z:\test\acp-result.txt`, []byte(report), 0600); err != nil {
		panic(err)
	}
	if cp != 936 {
		os.Exit(1)
	}
}
