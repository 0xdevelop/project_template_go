//go:build gui

package guis

import (
	"path/filepath"
	"testing"

	"github.com/0xdevelop/project_template_go/api"
	"github.com/0xdevelop/project_template_go/config"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
	"github.com/0xdevelop/xjbBox/xjb_storage"
)

// 窗口上的检查按钮走进程内调用：服务没启动时失败，启动后成功，不依赖任何网络端口。
func TestGUICheckAPIFollowsTheRunningService(t *testing.T) {
	if guiCheckAPI(t.Context()) {
		t.Fatal("check passed before the API services started")
	}
	storage, err := xjb_storage.New(xjb_storage.XJBStorageDBTypeSqlite, xjb_storage.XJBStorageConfig{
		Sqlite: &xjb_storage.XJBStorageConfigSqlite{Path: filepath.Join(t.TempDir(), "gui.db")},
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = storage.Close() })
	db, err := storage.DB(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if err = xjb_api_services.StartAPIServices(api.Options(&config.FileConfig{ApiCfg: &xjb_api_services.XJBAPIConfig{}}, db)); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(xjb_api_services.StopAPIServices)
	if !guiCheckAPI(t.Context()) {
		t.Fatal("registered test method failed")
	}
}
