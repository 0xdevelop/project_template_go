package custom_cmd

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"github.com/0xdevelop/project_template_go/config"
	"github.com/mouuff/go-rocket-update/pkg/provider"
)

func executablePath(app *config.ExtendApp) (string, error) {
	if app != nil && app.AppRunAsDir != "" {
		p := filepath.Join(app.AppRunAsDir, app.AppName)
		if st, err := os.Stat(p); err == nil && !st.IsDir() {
			if app.AppRunAsDir == "/"+app.AppName && exec.Command("/usr/bin/dpkg-query", "--search", p).Run() == nil {
				return "", fmt.Errorf("%s 由 dpkg 管理，请使用 APT 升级或回退", p)
			}
			return p, nil
		}
	}
	return os.Executable()
}

func extractExactFile(zipPath, wantName, destPath string) error {
	p, err := provider.Decompress(zipPath)
	if err != nil {
		return err
	}
	if err := p.Open(); err != nil {
		return err
	}
	defer p.Close()

	var found string
	err = p.Walk(func(info *provider.FileInfo) error {
		base := filepath.Base(info.Path)
		if info.Mode.IsRegular() && base == wantName {
			found = info.Path
		}
		return nil
	})
	if err != nil {
		return err
	}
	if found == "" {
		return fmt.Errorf("package has no file named exactly %q", wantName)
	}
	fmt.Printf("extract %s -> %s\n", found, destPath)
	return p.Retrieve(found, destPath)
}

func extractOptionalService(zipPath, serviceName, destPath string) (bool, error) {
	p, err := provider.Decompress(zipPath)
	if err != nil {
		return false, err
	}
	if err := p.Open(); err != nil {
		return false, err
	}
	defer p.Close()

	var found string
	err = p.Walk(func(info *provider.FileInfo) error {
		if info.Mode.IsRegular() && filepath.Base(info.Path) == serviceName {
			found = info.Path
		}
		return nil
	})
	if err != nil {
		return false, err
	}
	if found == "" {
		return false, nil
	}
	if err := os.MkdirAll(filepath.Dir(destPath), 0755); err != nil {
		return false, err
	}
	fmt.Printf("extract unit %s -> %s\n", found, destPath)
	if err := p.Retrieve(found, destPath); err != nil {
		return false, err
	}
	return true, nil
}

const serviceStartTimeout = time.Minute

func systemUnitPath(appName string) string {
	if v := strings.TrimSpace(os.Getenv("PROJECT_TEMPLATE_GO_SYSTEMD_PATH")); v != "" {
		return filepath.Join(v, appName+".service")
	}
	return filepath.Join("/etc/systemd/system", appName+".service")
}

// restartService 重启服务，等到进程开始监听端口才算成功。systemctl restart 在进程拉起后就返回，不代表启动成功。
func restartService(appName string) error {
	unit := appName + ".service"
	fmt.Printf("systemctl restart %s\n", unit)
	cmd := exec.Command("systemctl", "restart", unit)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("systemctl restart: %w", err)
	}
	for deadline := time.Now().Add(serviceStartTimeout); time.Now().Before(deadline); time.Sleep(time.Second) {
		if exec.Command("systemctl", "is-active", "--quiet", unit).Run() != nil {
			return fmt.Errorf("%s exited during startup, see journalctl -u %s", unit, unit)
		}
		pid, _ := exec.Command("systemctl", "show", "-p", "MainPID", "--value", unit).Output()
		listening, err := exec.Command("ss", "-Hltnp").Output()
		if err != nil {
			return fmt.Errorf("ss -Hltnp: %w", err)
		}
		if strings.Contains(string(listening), "pid="+strings.TrimSpace(string(pid))+",") {
			return nil
		}
	}
	return fmt.Errorf("%s is not listening after %s", unit, serviceStartTimeout)
}

// restoreExecutable 换回备份的程序并重启，返回的错误写明失败原因和旧版是否已恢复运行。
func restoreExecutable(appName, bak, exe string, cause error) error {
	fmt.Printf("start failed; restoring %s\n", bak)
	if err := os.Rename(bak, exe); err != nil {
		return fmt.Errorf("%w; restore failed: %v", cause, err)
	}
	if err := restartService(appName); err != nil {
		return fmt.Errorf("%w; previous version restored but not running: %v", cause, err)
	}
	return fmt.Errorf("%w; previous version restored and running", cause)
}

func daemonReload() error {
	cmd := exec.Command("systemctl", "daemon-reload")
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	return cmd.Run()
}

func replaceExecutable(candidate, dest string) error {
	tmpPath := dest + ".new"
	_ = os.Remove(tmpPath)
	if err := copyFile(candidate, tmpPath, 0755); err != nil {
		_ = os.Remove(tmpPath)
		return err
	}
	if err := os.Chmod(tmpPath, 0755); err != nil {
		_ = os.Remove(tmpPath)
		return err
	}
	if err := os.Rename(tmpPath, dest); err != nil {
		_ = os.Remove(tmpPath)
		return err
	}
	return nil
}

func runUpdate(opt updateOptions, app *config.ExtendApp) error {
	exe, err := executablePath(app)
	if err != nil {
		return err
	}
	appDir := filepath.Dir(exe)
	configPath := app.AppConfigFilePath
	if configPath == "" {
		configPath = filepath.Join(appDir, "conf", "config.yaml")
	}

	settings, err := loadUpdateSettings(configPath)
	if err != nil {
		return err
	}
	apiURL, err := releaseAPIURL(settings.UpstreamURL)
	if err != nil {
		return err
	}
	fmt.Printf("current version: %s\n", app.Version)
	fmt.Printf("query %s\n", apiURL)
	info, err := fetchLatestRelease(apiURL)
	if err != nil {
		return err
	}
	fmt.Printf("latest version: %s\n", info.TagName)
	if sameVersion(app.Version, info.TagName) {
		fmt.Println("already latest; nothing to do")
		return nil
	}
	downloadURL, asset, err := prepareDownloadURL(settings, info.TagName)
	if err != nil {
		return err
	}
	digest, err := assetDigest(info, asset)
	if err != nil {
		return err
	}
	if err := confirmOrExit(opt.assumeYes, fmt.Sprintf("update %s %s -> %s", app.AppName, app.Version, info.TagName)); err != nil {
		return err
	}

	cache, err := cacheDir(appDir)
	if err != nil {
		return err
	}
	zipPath := filepath.Join(cache, asset)
	fmt.Printf("download %s\n", downloadURL)
	if err := downloadWithProgress(downloadURL, zipPath); err != nil {
		return err
	}
	if err := verifySHA256File(zipPath, digest); err != nil {
		return fmt.Errorf("%w (install dir unchanged)", err)
	}

	now := time.Now()
	candidate := filepath.Join(cache, app.AppName+".new")
	_ = os.Remove(candidate)
	if err := extractExactFile(zipPath, app.AppName, candidate); err != nil {
		return err
	}
	if err := os.Chmod(candidate, 0755); err != nil {
		return err
	}

	bak := binaryBackupPath(appDir, app.AppName, now)
	fmt.Printf("backup %s -> %s\n", exe, bak)
	if err := copyFile(exe, bak, 0755); err != nil {
		return err
	}

	unitPath := systemUnitPath(app.AppName)
	oldUnit, _ := os.ReadFile(unitPath)
	unitUpdated, err := extractOptionalService(zipPath, app.AppName+".service", unitPath)
	if err != nil {
		fmt.Printf("unit extract skipped: %v\n", err)
		unitUpdated = false
	}

	fmt.Printf("install new binary -> %s\n", exe)
	if err := replaceExecutable(candidate, exe); err != nil {
		_ = copyFile(bak, exe, 0755)
		return fmt.Errorf("replace binary failed, restored backup: %w", err)
	}

	if unitUpdated {
		_ = daemonReload()
	}
	if err := restartService(app.AppName); err != nil {
		if unitUpdated && len(oldUnit) > 0 {
			_ = os.WriteFile(unitPath, oldUnit, 0644)
			_ = daemonReload()
		}
		return restoreExecutable(app.AppName, bak, exe, err)
	}
	fmt.Printf("update done: %s -> %s; backup %s\n", app.Version, info.TagName, filepath.Base(bak))
	return nil
}

func runRollback(opt updateOptions, app *config.ExtendApp) error {
	exe, err := executablePath(app)
	if err != nil {
		return err
	}
	appDir := filepath.Dir(exe)
	var src string
	if opt.backupName != "" {
		src = filepath.Join(appDir, filepath.Base(opt.backupName))
		if _, err := os.Stat(src); err != nil {
			return fmt.Errorf("backup not found: %s", src)
		}
	} else {
		src, err = newestBinaryBackup(appDir, app.AppName)
		if err != nil {
			return err
		}
	}
	if err := confirmOrExit(opt.assumeYes, fmt.Sprintf("rollback %s using %s", app.AppName, filepath.Base(src))); err != nil {
		return err
	}

	now := time.Now()
	safety := binaryBackupPath(appDir, app.AppName, now)
	fmt.Printf("save current %s -> %s\n", exe, safety)
	if err := copyFile(exe, safety, 0755); err != nil {
		return err
	}

	fmt.Printf("restore binary %s -> %s\n", src, exe)
	if err := replaceExecutable(src, exe); err != nil {
		_ = copyFile(safety, exe, 0755)
		return fmt.Errorf("rollback binary failed, kept current via %s: %w", filepath.Base(safety), err)
	}
	if err := restartService(app.AppName); err != nil {
		return restoreExecutable(app.AppName, safety, exe, err)
	}
	fmt.Printf("rollback done using %s\n", filepath.Base(src))
	return nil
}
