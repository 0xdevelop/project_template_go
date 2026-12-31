//go:build unix

package resource

import (
	"errors"
	"os"
	"syscall"
)

// openStateFile 打开内部暂存文件，软链接、多重硬链接和非普通文件返回错误。
func openStateFile(name string, flags int) (*os.File, error) {
	f, err := os.OpenFile(name, (flags&^os.O_TRUNC)|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0600)
	if err != nil {
		return nil, err
	}
	info, err := f.Stat()
	if err == nil {
		st, ok := info.Sys().(*syscall.Stat_t)
		if !info.Mode().IsRegular() || !ok || st.Nlink != 1 {
			err = errors.New("unsafe internal resource staging file")
		}
	}
	if err == nil && flags&os.O_TRUNC != 0 {
		err = f.Truncate(0)
	}
	if err != nil {
		f.Close()
		return nil, err
	}
	return f, nil
}

func openResourceFile(name string) (*os.File, error) {
	return os.OpenFile(name, os.O_RDONLY|syscall.O_NONBLOCK, 0)
}
