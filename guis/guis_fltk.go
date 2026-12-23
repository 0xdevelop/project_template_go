//go:build gui

package guis

import (
	"context"
	"errors"
	"runtime"

	"github.com/0xdevelop/fltk2go"
	"github.com/0xdevelop/fltk2go/fltk_bridge"
	"github.com/0xdevelop/fltk2go/uikit/appevent"
	"github.com/0xdevelop/fltk2go/uikit/menubar"
	"github.com/0xdevelop/fltk2go/uikit/tray"
	"github.com/0xdevelop/project_template_go/ability"
	"github.com/0xdevelop/project_template_go/api/api_executer"
	"github.com/0xdevelop/project_template_go/resources"
	"github.com/0xdevelop/xjbBox/xjb_log"
)

const (
	guiWindowWidth  = 420
	guiWindowHeight = 176
)

// Compiled 表示当前二进制是否编入原生窗口。
func Compiled() bool { return true }

// guiCheckAPI 调用默认注册的 test，协议错误和业务失败都返回 false。
func guiCheckAPI(ctx context.Context) bool {
	result, err := api_executer.APIExecuter(ctx, api_executer.ToolsCallMethod, map[string]interface{}{
		"name":      ability.MethodTest,
		"arguments": map[string]interface{}{},
	}, "")
	return err == nil && result != nil && !result.IsError
}

// Run 在主线程处理窗口和托盘，退出请求与系统信号共用 ctx 的取消路径。
func Run(ctx context.Context, cancel context.CancelFunc, title string) error {
	if !fltk2go.Lock() {
		return errors.New("FLTK lock failed")
	}
	defer fltk2go.Unlock()
	fltk_bridge.SetScheme("gtk+")

	win := guiNewCenteredWindow(title)
	status := fltk_bridge.NewBox(fltk_bridge.DOWN_BOX, 20, 24, 380, 58, "关闭窗口后服务继续运行，可从系统托盘恢复。")
	status.SetAlign(fltk_bridge.ALIGN_LEFT | fltk_bridge.ALIGN_INSIDE | fltk_bridge.ALIGN_WRAP)

	hideButton := fltk_bridge.NewButton(20, 112, 110, 32, "隐藏窗口")

	checkButton := fltk_bridge.NewButton(150, 112, 120, 32, "检查 API")
	checkButton.SetCallback(func() {
		if !guiCheckAPI(ctx) {
			status.SetLabel("test 调用失败")
			return
		}
		status.SetLabel("test 调用成功")
	})

	exitButton := fltk_bridge.NewButton(290, 112, 110, 32, "退出程序")
	exitButton.SetCallback(cancel)

	win.End()
	win.Show()
	defer win.Hide()
	show := func() {
		if ctx.Err() == nil {
			win.Show()
		}
	}
	appevent.OnReopen(show)
	defer appevent.OnReopen(nil)
	appevent.OnQuit(cancel)
	defer appevent.OnQuit(nil)

	onClose := func() {
		win.Hide()
		xjb_log.LogInfof("GUI window hidden; services keep running")
	}
	icon, err := tray.NewUISystemTray(resources.AppIconPNG)
	if err != nil {
		xjb_log.LogWarnf("system tray unavailable: %v", err)
		if runtime.GOOS == "darwin" {
			status.SetLabel("系统托盘不可用，可从 Dock 恢复窗口。")
		} else {
			hideButton.Deactivate()
			// 没有恢复入口时，让关窗提示用户最小化，避免窗口永久隐藏。
			onClose = func() { status.SetLabel("系统托盘不可用，请使用系统最小化按钮。") }
			onClose()
		}
	} else {
		defer icon.Close()
		icon.OnClick(show)
		if err := icon.SetTooltip(title); err != nil {
			xjb_log.LogWarnf("system tray tooltip: %v", err)
		}
		if err := icon.SetMenu([]menubar.MenuItem{
			{Title: "显示窗口", Callback: show},
			{Title: "退出程序", Callback: cancel},
		}); err != nil {
			xjb_log.LogWarnf("system tray menu: %v", err)
		}
	}
	win.SetCallback(onClose)
	hideButton.SetCallback(onClose)
	xjb_log.LogInfof("GUI window opened")
	stopQuit := context.AfterFunc(ctx, fltk2go.Quit)
	defer stopQuit()
	fltk2go.RunUntilQuit()
	return nil
}

func guiNewCenteredWindow(title string) *fltk_bridge.Window {
	x, y := 80, 48
	if fltk_bridge.ScreenCount() > 0 {
		screen := fltk_bridge.ScreenNum(0, 0)
		wx, wy, ww, wh := fltk_bridge.ScreenWorkArea(screen)
		if ww > guiWindowWidth {
			x = wx + (ww-guiWindowWidth)/2
		}
		if wh > guiWindowHeight {
			y = wy + (wh-guiWindowHeight)/2
		}
	}
	return fltk_bridge.NewWindowWithPosition(x, y, guiWindowWidth, guiWindowHeight, title)
}
