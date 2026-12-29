# 下载安装与命令行安装

从项目的 [GitHub Releases](https://github.com/0xdevelop/project_template_go/releases/latest) 选择正式版。下表适用于包含这些文件的版本。构建会生成安装文件和清单，软件源收录由各渠道维护者完成。首次分发前请先核对页面上的实际资产。

| 平台 | 点击下载 | 命令行安装 | 运行方式 |
| --- | --- | --- | --- |
| Ubuntu amd64、arm64 | 对应架构的 `.deb`，用系统软件安装器打开 | APT 本地包，或已收录的 APT 源 | systemd 无桌面服务 |
| Linux 桌面 amd64、arm64 | 将 `*_gui_linux_<架构>_release_*.zip` 解压到可写目录 | 在图形会话中进入解压目录运行 `./project_template_go` | 带窗口的桌面程序，托盘需要 StatusNotifierItem 支持 |
| macOS Intel、Apple Silicon | 打开 `*_release_*_darwin_universal.dmg`，把应用拖到“应用程序” | Homebrew Cask 安装同一份 DMG | 带系统托盘的桌面程序 |
| Windows x64 | 将 `*_gui_windows_amd64_release_*.zip` 解压到可写目录，打开 EXE | WinGet 按清单安装同一份 ZIP 内的便携程序 | 带系统托盘的桌面程序 |

Linux 桌面 ZIP 可直接解压运行，需有 X11、OpenGL 和字体运行库。桌面应用首次打开会生成配置，关闭窗口后服务继续运行。彻底退出请用托盘或窗口的“退出程序”。参见[配置位置、托盘和签名](desktop.md)。

## Ubuntu

已有 ZIP 手动安装时请先备份配置和数据，再停用并迁出旧程序及其 systemd 单元。未收录到软件源时，可从命令行下载当前架构的正式版。

```bash
repo=https://github.com/0xdevelop/project_template_go
latest=$(curl -fsSL -o /dev/null -w '%{url_effective}' "$repo/releases/latest") &&
tag=${latest##*/} &&
deb="project-template-go_${tag#v}_$(dpkg --print-architecture).deb" &&
curl -fL "$repo/releases/download/$tag/$deb" -o "$deb"
```

在只放有本次下载包的目录中核对来源与文件名，再执行安装。

```bash
sudo apt install ./project-template-go_*_"$(dpkg --print-architecture)".deb
```

首次安装不会自动启动服务。先检查 `/project_template_go/conf/config.yaml` 的监听地址、凭据和存储设置。示例中若干 API 监听 `0.0.0.0`，只供本机用时改为 `127.0.0.1`。确认配置后启动。

```bash
sudo systemctl enable --now project_template_go.service
systemctl status project_template_go.service
project_template_go version
```

升级时安装新版 DEB 即可。dpkg 将配置作为 conffile 管理，升级后只重启已经运行的服务。卸载用 `sudo apt remove project-template-go`，另行清除配置用 `sudo apt purge project-template-go`。卸载前备份数据，程序产生的数据库和日志单独管理。

原有 `*_linux_<架构>_release_*.zip` 保留安装脚本和[在线升级命令](online_update.md)。同一安装目录只选一种管理方式。APT 安装后请勿用 ZIP 脚本或 `update`、`rollback` 接管。

### 通过 apt-hub 分发

项目负责发布两份正式版 DEB。已有 [apt-hub](https://github.com/0xdevelop/apt-hub) 可索引上游资产并签署 APT 仓库元数据，无须每个应用维护一套源。收录前请使用本地 DEB。

维护者在两个 DEB 已经出现在公开的 latest Release 后，在 apt-hub 仓库执行。实例项目要核对仓库、包名、许可证及实际支持的 Ubuntu 版本。

```bash
bash scripts/add_package.sh --id project-template-go --repository 0xdevelop/project_template_go \
  --package project-template-go --description 'project_template_go 无桌面服务' \
  --source-url https://github.com/0xdevelop/project_template_go --license MIT \
  --arch 'amd64=^project-template-go_[0-9]+\.[0-9]+\.[0-9]+_amd64\.deb$' \
  --arch 'arm64=^project-template-go_[0-9]+\.[0-9]+\.[0-9]+_arm64\.deb$'
```

待维护者完成[源发布](https://github.com/0xdevelop/apt-hub/blob/main/docs/maintenance.md)后，按 [apt-hub 的加源说明](https://github.com/0xdevelop/apt-hub#apt-hub-add-source)安装签名密钥和源配置。确认 `apt-cache policy project-template-go` 的候选版本与来源，再安装或升级。

```bash
sudo apt update
apt-cache policy project-template-go
sudo apt install project-template-go
```

## macOS

已有发布方 tap 时，使用发布方提供的完整名称执行 `brew install --cask <组织>/<tap>/<名称>`。未发布 tap 时，可使用正式版附带的 `project-template-go.rb` 在本机建立 tap。Cask 是可执行的 Ruby 文件，请先核对来源、下载地址和 SHA-256。

```bash
curl -fL https://github.com/0xdevelop/project_template_go/releases/latest/download/project-template-go.rb -o project-template-go.rb && cat project-template-go.rb
```

以下命令在下载目录执行。只在没有 `local/packages` 时创建一次。开发者模式仅用于该次 `tap-new` 命令。

```bash
brew tap | grep -qx local/packages || HOMEBREW_DEVELOPER=1 brew tap-new --no-git local/packages
cp project-template-go.rb "$(brew --repository local/packages)/Casks/"
brew trust --cask local/packages/project-template-go
brew install --cask local/packages/project-template-go
```

本地 tap 升级前先用新版 Cask 替换同名文件，再运行 `brew upgrade --cask local/packages/project-template-go`。卸载用 `brew uninstall --cask local/packages/project-template-go`。要向用户提供联网自动更新的 tap，维护者将每次发布的同名 Cask 放入自有 tap 的 `Casks/` 目录。参考 [Homebrew Taps](https://docs.brew.sh/Taps) 和 [Tap Trust](https://docs.brew.sh/Tap-Trust)。

## Windows

已收录到所用来源后，可用 `winget install --exact --id 0xdevelop.project-template-go`。收录前，从 Release 下载 `0xdevelop.project-template-go.yaml`，核对安装地址和 SHA-256。清单引用正式版 ZIP 根目录下的 `project_template_go.exe`。

```powershell
Invoke-WebRequest 'https://github.com/0xdevelop/project_template_go/releases/latest/download/0xdevelop.project-template-go.yaml' -OutFile .\0xdevelop.project-template-go.yaml
Get-Content .\0xdevelop.project-template-go.yaml
```

本地安装清单受系统策略控制。若管理员允许使用并且尚未启用，可在管理员 PowerShell 中执行 `winget settings --enable LocalManifestFiles`。在普通 PowerShell 的下载目录执行以下命令。

```powershell
winget validate --manifest .\0xdevelop.project-template-go.yaml
winget install --manifest .\0xdevelop.project-template-go.yaml
```

升级前退出程序，备份 EXE 旁的配置与数据，下载新版清单，运行 `winget upgrade --manifest .\0xdevelop.project-template-go.yaml`。卸载用 `winget uninstall --exact --id 0xdevelop.project-template-go`。若只临时允许本地清单，可由管理员执行 `winget settings --disable LocalManifestFiles` 恢复。参考 [WinGet 本地安装](https://learn.microsoft.com/windows/package-manager/winget/install) 和 [向社区仓库提交清单](https://learn.microsoft.com/windows/package-manager/package/repository)。

## 签名与来源

GitHub Actions 用实际发版仓库生成桌面清单地址。本地构建从 `go.mod` 的 `github.com/<组织>/<仓库>` 推导地址。无法确定 GitHub 仓库时，本地仍生成桌面安装文件并提示跳过清单。提交到公共目录前核对发布者、许可证、软件描述与实际资产。

- APT 可以安装本地 DEB。使用软件源时仍须验证仓库的签名索引。应用的开发者证书不参与 APT 索引签名，详见 [apt-secure](https://manpages.debian.org/stable/apt/apt-secure.8.en.html)。
- macOS 可以生成未使用 Developer ID 的 DMG 和自有 Cask。Gatekeeper 仍可能阻止打开。面向公众分发时需考虑 Developer ID 和公证，官方 Cask 还要通过 [Homebrew 的准入检查](https://docs.brew.sh/Acceptable-Casks)。参见 [Apple 的安全打开说明](https://support.apple.com/102445)。
- Windows 可以为未签名 EXE 生成 WinGet 清单。[SmartScreen](https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation) 或组织策略可能提示或拦截，社区源还会独立审核。

校验值用于确认下载内容与清单一致。无法确认发布来源时请停止安装，保留系统安全检查。
