package resource

import (
	"os"

	"golang.org/x/sys/windows"
)

const resourceLockBusy = windows.ERROR_LOCK_VIOLATION

// 锁文件不存数据，各进程统一锁住偏移 0 的一个字节。
func resourceTryLock(f *os.File) error {
	return windows.LockFileEx(windows.Handle(f.Fd()), windows.LOCKFILE_EXCLUSIVE_LOCK|windows.LOCKFILE_FAIL_IMMEDIATELY, 0, 1, 0, &windows.Overlapped{})
}

func resourceUnlock(f *os.File) {
	_ = windows.UnlockFileEx(windows.Handle(f.Fd()), 0, 1, 0, &windows.Overlapped{})
}
