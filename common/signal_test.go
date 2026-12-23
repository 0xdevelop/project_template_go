//go:build unix

package common

import (
	"bufio"
	"context"
	"fmt"
	"os"
	"os/exec"
	"syscall"
	"testing"
	"time"
)

func TestNotifyExitContextReturnsAfterOneSignal(t *testing.T) {
	if os.Getenv("PROJECT_TEMPLATE_SIGNAL_CHILD") == "1" {
		ctx, stop := NotifyExitContext()
		defer stop()
		fmt.Println("ready")
		<-ctx.Done()
		return
	}
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestNotifyExitContextReturnsAfterOneSignal$")
	cmd.Env = append(os.Environ(), "PROJECT_TEMPLATE_SIGNAL_CHILD=1")
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	scanner := bufio.NewScanner(stdout)
	if !scanner.Scan() || scanner.Text() != "ready" {
		cancel()
		t.Errorf("child did not register exit signals: %v", scanner.Err())
	} else if err := cmd.Process.Signal(syscall.SIGTERM); err != nil {
		cancel()
		t.Errorf("send SIGTERM: %v", err)
	}
	if err := cmd.Wait(); err != nil {
		t.Fatalf("child did not return after one signal: %v", err)
	}
}
