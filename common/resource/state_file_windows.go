package resource

import (
	"errors"
	"os"

	"golang.org/x/sys/windows"
)

// 内部文件先核验已打开的句柄，再允许截断或续写。
func openStateFile(name string, flags int) (*os.File, error) {
	// 追加句柄也需要读取文件属性以核对硬链接数。
	if flags&os.O_WRONLY != 0 {
		flags = flags&^os.O_WRONLY | os.O_RDWR
	}
	f, err := os.OpenFile(name, flags&^os.O_TRUNC|windows.O_FILE_FLAG_OPEN_REPARSE_POINT, 0600)
	if err != nil {
		return nil, err
	}
	var info windows.ByHandleFileInformation
	err = windows.GetFileInformationByHandle(windows.Handle(f.Fd()), &info)
	if err == nil && (info.FileAttributes&(windows.FILE_ATTRIBUTE_REPARSE_POINT|windows.FILE_ATTRIBUTE_DIRECTORY) != 0 || info.NumberOfLinks != 1) {
		err = errors.New("unsafe internal resource staging file")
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

func openResourceFile(name string) (*os.File, error) { return os.Open(name) }
