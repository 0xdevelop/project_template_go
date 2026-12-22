package config

import (
	"github.com/0xdevelop/xjbBox"
	"github.com/0xdevelop/xjbBox/xjb_app"
)

var (
	CurrentApp *ExtendApp
)

type ExtendApp struct {
	*xjb_app.App
	APIPort  int
	MCPPort  int
	GRPCPort int
}

func NewApp(appName, bundleID, description string, runMode xjbBox.RunMode) *ExtendApp {
	app := &ExtendApp{
		App: xjb_app.NewApp(appName, ProjectVersion, bundleID, description, runMode),
	}

	return app
}
