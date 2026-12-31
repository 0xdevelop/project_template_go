// Package app_path 按程序所在位置解析数据和资源路径，不改变当前目录和环境变量。
package app_path

import (
	"errors"
	"os"
	"path/filepath"
)

func ExecutableDir() (string, error) {
	path, err := os.Executable()
	if err != nil {
		return "", err
	}
	path, err = filepath.EvalSymlinks(path)
	if err != nil {
		return "", err
	}
	return filepath.Dir(path), nil
}
func Resolve(root, path string) (string, error) {
	if !filepath.IsAbs(root) {
		return "", errors.New("executable resource root must be absolute")
	}
	if path == "" {
		return "", nil
	}
	if filepath.IsAbs(path) {
		return filepath.Clean(path), nil
	}
	return filepath.Join(root, path), nil
}
