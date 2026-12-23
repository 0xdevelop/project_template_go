//go:build unix

package resource

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"syscall"
	"testing"
	"time"
)

func TestFIFOResourceAndStateRefuseWithoutBlocking(t *testing.T) {
	path := filepath.Join(t.TempDir(), "fifo")
	if err := syscall.Mkfifo(path, 0600); err != nil {
		t.Fatal(err)
	}
	done := make(chan []error, 1)
	go func() {
		resourceErr := verifyContext(context.Background(), path, File{})
		f, stateErr := openStateFile(path, os.O_RDONLY)
		if f != nil {
			f.Close()
		}
		done <- []error{resourceErr, stateErr}
	}()
	select {
	case errs := <-done:
		if !errors.Is(errs[0], ErrIntegrity) || errs[1] == nil {
			t.Fatalf("unexpected FIFO errors: %v", errs)
		}
	case <-time.After(time.Second):
		t.Fatal("FIFO open blocked")
	}
}
