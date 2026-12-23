//go:build !gui

package guis

import "context"

// Compiled 表示当前二进制是否编入原生窗口。
func Compiled() bool { return false }

// Run 在未编入窗口的构建中立即返回。
func Run(context.Context, context.CancelFunc, string) error { return nil }
