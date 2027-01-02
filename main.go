package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"time"

	"github.com/0xdevelop/project_template_go/ability"
	"github.com/0xdevelop/project_template_go/api"
	"github.com/0xdevelop/project_template_go/common"
	"github.com/0xdevelop/project_template_go/common/app_path"
	"github.com/0xdevelop/project_template_go/config"
	"github.com/0xdevelop/project_template_go/custom_cmd"
	"github.com/0xdevelop/project_template_go/frontend"
	"github.com/0xdevelop/project_template_go/frontend/test_ui"
	"github.com/0xdevelop/project_template_go/guis"
	"github.com/0xdevelop/xjbBox"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
	"github.com/0xdevelop/xjbBox/xjb_cmd"
	"github.com/0xdevelop/xjbBox/xjb_log"
	"github.com/0xdevelop/xjbBox/xjb_storage"
)

var (
	mRunMode       = ""
	mGitCommitHash = ""
	mGitCommitTime = ""
	mPackageOS     = ""
	mPackageTime   = ""
	mGoVersion     = ""
)

func setupApp() {
	runMode := xjbBox.RunModeDebug
	switch mRunMode {
	case "debug":
		runMode = xjbBox.RunModeDebug
	case "test":
		runMode = xjbBox.RunModeTest
	case "release":
		runMode = xjbBox.RunModeRelease
	default:
		runMode = xjbBox.RunModeDebug
	}

	config.CurrentApp = config.NewApp(
		config.ProjectName,
		config.ProjectBundleID,
		fmt.Sprintf("%s service",
			config.ProjectName,
		),
		runMode,
	)

	if config.CurrentApp.CurrentRunMode == xjbBox.RunModeDebug {
		cmdMap := map[string]string{
			"git_commit_hash": "git show -s --format=%H",
			"git_commit_time": "git show -s --format=\"%ci\" | cut -d ' ' -f 1,2 | sed 's/ /_/'",
			"build_os":        "go env GOOS",
			"go_version":      "go version | awk '{print $3}'",
		}
		cmdRes := xjb_cmd.RunWith(cmdMap)

		if cmdRes != nil {
			mGitCommitHash = cmdRes["git_commit_hash"]
			mGitCommitTime = cmdRes["git_commit_time"]
			mPackageOS = cmdRes["build_os"]
			mGoVersion = cmdRes["go_version"]
			mPackageTime = time.Now().UTC().Format("2006-01-02_15:04:05")
		}
	}

	root, err := app_path.ExecutableDir()
	if err != nil {
		panic("cannot resolve executable resource root")
	}
	dataRoot, err := app_path.DataRoot(root, config.ProjectName)
	if err != nil {
		panic("cannot resolve writable data root")
	}
	config.CurrentApp.AppRunAsDir = root
	config.CurrentApp.AppLogPath = filepath.Join(dataRoot, "logs")
	config.CurrentApp.AppConfigFilePath = filepath.Join(dataRoot, "conf/config.yaml")

	config.CurrentApp.GitCommitHash = mGitCommitHash
	config.CurrentApp.GitCommitTime = mGitCommitTime
	config.CurrentApp.GoVersion = mGoVersion
	config.CurrentApp.PackageOS = mPackageOS
	config.CurrentApp.PackageTime = mPackageTime

	custom_cmd.HandleCustomCmds(os.Args, config.CurrentApp)

	if !app_path.InMacAppBundle(root) {
		if runMode == xjbBox.RunModeDebug {
			config.CurrentApp.AppConfigFilePath = "./example_files/config_local.yaml"
		} else if !guis.Compiled() {
			config.CurrentApp.AppConfigFilePath = "./conf/config.yaml"
		}
	}
	if err := os.MkdirAll(config.CurrentApp.AppLogPath, 0755); err != nil {
		panic("cannot create log directory")
	}

	xjbBox.SetupXJB(config.CurrentApp.AppName,
		config.CurrentApp.CurrentRunMode,
		config.CurrentApp.AppLogPath,
		30,
		xjb_log.XJBLogSaveHours,
		config.CurrentApp.HTTPRequestTimeOut,
	)
}

func main() {
	runtime.LockOSThread()

	setupApp()

	if !run() {
		os.Exit(1)
	}
}

// run 启动服务并等到退出。启动失败或 panic 时返回 false，进程以非 0 退出。
func run() bool {
	defer common.PanicHandler()

	config.SyncConfigFile(func(err error) {
		if err != nil {
			xjb_log.LogErrorf("config file not loaded，stop proc：%v", err)
			os.Exit(1)
		}
	})
	if config.GlobalConfig == nil {
		xjb_log.LogErrorf("config file loaded，but config file is null, stop proc")
		os.Exit(1)
	}

	storage := xjb_storage.Instance()
	if err := storage.OpenWithConfig(xjb_storage.XJBStorageDBTypeUnknown, config.GlobalConfig.StorageConfig()); err != nil {
		xjb_log.LogErrorf("storage open failed: %v", err)
		return false
	}
	defer func() {
		if err := storage.Close(); err != nil {
			xjb_log.LogErrorf("storage close failed: %v", err)
		}
	}()
	db, err := storage.DB(context.Background())
	if err != nil {
		xjb_log.LogErrorf("primary database unavailable: %v", err)
		return false
	}
	if err = db.AutoMigrate(ability.Models()...); err != nil {
		xjb_log.LogErrorf("business tables migrate failed: %v", err)
		return false
	}
	if err = xjb_api_services.StartAPIServices(api.Options(config.GlobalConfig, db)); err != nil {
		xjb_log.LogErrorf("api services start failed: %v", err)
		return false
	}
	defer xjb_api_services.StopAPIServices()
	if config.CurrentApp.CurrentRunMode != xjbBox.RunModeRelease {
		test_ui.LoadTestWeb()
	}
	frontendServer, err := frontend.FrontendServicesStart(config.GlobalConfig.FrontendCfg)
	if err != nil {
		xjb_log.LogErrorf("frontend start failed: %v", err)
		return false
	}
	if frontendServer != nil {
		defer func() {
			ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			if err := frontendServer.Shutdown(ctx); err != nil {
				xjb_log.LogErrorf("frontend shutdown failed: %v", err)
			}
		}()
	}
	guiCfg := config.GlobalConfig.GuiCfg
	if !guis.Compiled() || (guiCfg != nil && !guiCfg.Enabled) {
		common.LoadSigHandle(nil, nil)
		return true
	}
	ctx, stop := common.NotifyExitContext()
	defer stop()
	common.LogDebugStartup()
	if err := guis.Run(ctx, stop, config.ProjectName); err != nil {
		xjb_log.LogErrorf("gui stopped: %v", err)
		return false
	}
	return true
}
