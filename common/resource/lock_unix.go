//go:build linux || darwin

package resource

import (
	"os"
	"syscall"
)

const resourceLockBusy = syscall.EWOULDBLOCK

func resourceTryLock(f *os.File) error {
	return syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
}

func resourceUnlock(f *os.File) {
	_ = syscall.Flock(int(f.Fd()), syscall.LOCK_UN)
}
