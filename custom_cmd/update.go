package custom_cmd

import (
	"bufio"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"golang.org/x/term"

	"github.com/0xdevelop/project_template_go/config"
)

const backupTimeLayout = "2006-01-02_15-04-05"

type updateOptions struct {
	assumeYes  bool
	backupName string
}

func parseUpdateArgs(args []string) (updateOptions, error) {
	var opt updateOptions
	for i := 0; i < len(args); i++ {
		a := args[i]
		switch a {
		case "-y", "--yes":
			opt.assumeYes = true
		case "-h", "--help":
			return opt, fmt.Errorf("usage: %s update [-y]", config.ProjectName)
		default:
			if strings.HasPrefix(a, "-") {
				return opt, fmt.Errorf("unknown flag %s", a)
			}
			return opt, fmt.Errorf("unexpected argument %s", a)
		}
	}
	return opt, nil
}

func parseRollbackArgs(args []string) (updateOptions, error) {
	var opt updateOptions
	for i := 0; i < len(args); i++ {
		a := args[i]
		switch a {
		case "-y", "--yes":
			opt.assumeYes = true
		case "-h", "--help":
			return opt, fmt.Errorf("usage: %s rollback [-y] [backup-file-name]", config.ProjectName)
		default:
			if strings.HasPrefix(a, "-") {
				return opt, fmt.Errorf("unknown flag %s", a)
			}
			if opt.backupName != "" {
				return opt, fmt.Errorf("unexpected argument %s", a)
			}
			opt.backupName = filepath.Base(a)
		}
	}
	return opt, nil
}

func stdinIsTerminal() bool {
	return term.IsTerminal(int(os.Stdin.Fd()))
}

func confirmOrExit(assumeYes bool, prompt string) error {
	if assumeYes {
		return nil
	}
	if !stdinIsTerminal() {
		return fmt.Errorf("no terminal for confirm; pass -y to skip")
	}
	fmt.Printf("%s [yes/no]: ", prompt)
	line, err := bufio.NewReader(os.Stdin).ReadString('\n')
	if err != nil && err != io.EOF {
		return err
	}
	ans := strings.TrimSpace(strings.ToLower(line))
	if ans != "yes" && ans != "y" {
		return fmt.Errorf("cancelled")
	}
	return nil
}

func backupTimestamp(t time.Time) string {
	return t.Format(backupTimeLayout)
}

func uniquePath(path string) string {
	if _, err := os.Stat(path); err == nil {
		return fmt.Sprintf("%s_%d", path, time.Now().UnixNano())
	}
	return path
}

func binaryBackupPath(dir, appName string, t time.Time) string {
	return uniquePath(filepath.Join(dir, appName+".bak_"+backupTimestamp(t)))
}

func configBackupPath(configPath string, t time.Time) string {
	return uniquePath(configPath + ".bak_" + backupTimestamp(t))
}

func listBinaryBackups(dir, appName string) ([]string, error) {
	pattern := filepath.Join(dir, appName+".bak_*")
	matches, err := filepath.Glob(pattern)
	if err != nil {
		return nil, err
	}
	sort.Slice(matches, func(i, j int) bool {
		return filepath.Base(matches[i]) > filepath.Base(matches[j])
	})
	return matches, nil
}

func newestBinaryBackup(dir, appName string) (string, error) {
	list, err := listBinaryBackups(dir, appName)
	if err != nil {
		return "", err
	}
	if len(list) == 0 {
		return "", fmt.Errorf("no backup matching %s.bak_* in %s", appName, dir)
	}
	return list[0], nil
}

func copyFile(src, dst string, mode os.FileMode) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

func updateAction(args []string, app *config.ExtendApp) error {
	opt, err := parseUpdateArgs(args)
	if err != nil {
		return err
	}
	return runUpdate(opt, app)
}

func rollbackAction(args []string, app *config.ExtendApp) error {
	opt, err := parseRollbackArgs(args)
	if err != nil {
		return err
	}
	return runRollback(opt, app)
}
