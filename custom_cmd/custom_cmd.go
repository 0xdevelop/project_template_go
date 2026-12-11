package custom_cmd

import (
	"fmt"
	"os"

	"github.com/0xdevelop/project_template_go/config"
)

var (
	customcommands = []string{"version", "update", "rollback"}
)

func cmdAllowed(cmd string) bool {
	for _, c := range customcommands {
		if c == cmd {
			return true
		}
	}
	return false
}

func versionAction(app *config.ExtendApp) {
	fmt.Printf("  名       字  :  %s\n", app.AppName)
	fmt.Printf("  包       名  :  %s\n", app.BundleID)
	fmt.Printf("  版       本  :  %s\n", app.Version)
	fmt.Printf("  描       述  :  %s\n", app.Description)
	fmt.Printf("打  包  模  式 :  %s\n", app.CurrentRunMode.String())

	if len(app.GitCommitHash) > 0 {
		fmt.Printf("Git 提 交 Hash :  %s\n", app.GitCommitHash[:10])
	} else {
		fmt.Printf("Git 提 交 Hash :  %s\n", app.GitCommitHash)

	}
	fmt.Printf("Git提交时间 UTC:  %s\n", app.GitCommitTime)
	fmt.Printf("构  建  语  言 :  %s\n", app.GoVersion)
	fmt.Printf("构  建  系  统 :  %s\n", app.PackageOS)
	fmt.Printf("构 建 时 间 UTC:  %s\n", app.PackageTime)
}

func HandleCustomCmds(args []string, sApp *config.ExtendApp) {
	if len(args) == 1 {
		return
	}

	a_flag := args[1]
	if !cmdAllowed(a_flag) {
		fmt.Printf("not allow cmd\n")
		os.Exit(1)
	}

	switch a_flag {
	case "version":
		versionAction(sApp)
	case "update":
		if err := updateAction(args[2:], sApp); err != nil {
			fmt.Fprintf(os.Stderr, "update: %v\n", err)
			os.Exit(1)
		}
	case "rollback":
		if err := rollbackAction(args[2:], sApp); err != nil {
			fmt.Fprintf(os.Stderr, "rollback: %v\n", err)
			os.Exit(1)
		}
	default:
	}
	os.Exit(0)
}
