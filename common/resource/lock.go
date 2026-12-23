//go:build linux || darwin || windows

package resource

import (
	"context"
	"os"
	"time"
)

func lock(ctx context.Context, path string) (func(), error) {
	// Never unlink lock files: another process might already hold the same inode.
	f, err := openStateFile(path, os.O_CREATE|os.O_RDWR)
	if err != nil {
		return nil, err
	}
	for {
		err = resourceTryLock(f)
		if err == nil {
			return func() { resourceUnlock(f); _ = f.Close() }, nil
		}
		if err != resourceLockBusy {
			f.Close()
			return nil, err
		}
		timer := time.NewTimer(20 * time.Millisecond)
		select {
		case <-ctx.Done():
			timer.Stop()
			f.Close()
			return nil, ctx.Err()
		case <-timer.C:
		}
	}
}
