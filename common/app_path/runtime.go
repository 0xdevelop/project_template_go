package app_path

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
)

// InMacAppBundle 判断可执行目录是否为 macOS 应用包的 Contents/MacOS。
func InMacAppBundle(dir string) bool {
	contents := filepath.Dir(dir)
	return runtime.GOOS == "darwin" && filepath.Base(dir) == "MacOS" &&
		filepath.Base(contents) == "Contents" && strings.HasSuffix(filepath.Base(filepath.Dir(contents)), ".app")
}

// DataRoot 返回日志和相对数据文件的根目录。macOS 应用包使用用户配置目录。
func DataRoot(executableDir, projectName string) (string, error) {
	if !InMacAppBundle(executableDir) {
		return executableDir, nil
	}
	configDir, err := os.UserConfigDir()
	if err != nil {
		return "", err
	}
	if projectName == "" {
		return "", os.ErrInvalid
	}
	return filepath.Join(configDir, projectName), nil
}
