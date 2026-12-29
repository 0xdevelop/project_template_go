# 桌面构建与运行

## 选择构建

在项目根目录执行。两种构建共用 `main.go`，都先用 Bun 构建测试台和前端资源。

| 用途 | 命令 | 产物 |
| --- | --- | --- |
| 无桌面服务 | `bash ./build.sh` | 服务二进制、示例配置、安装脚本和服务单元的 ZIP。Ubuntu 正式版另有 DEB |
| macOS 桌面 | `bash ./build.sh release gui` | 同时包含 amd64 和 arm64 的 `.app` 及 DMG |
| Windows 桌面 | `bash ./build.sh release gui` | amd64 窗口程序 `.exe` 及 ZIP |
| Linux 桌面 | `bash ./build.sh release gui` | amd64 或 arm64 窗口程序及 ZIP，按本地架构构建 |

默认构建无桌面服务的 `release`。`./build.sh gui` 等同于 `./build.sh release gui`。可连续指定 `release`、`test` 或 `debug`，例如 `./build.sh release test gui` 只预检一次。末尾的 `gui` 启用 `-tags gui`。桌面文件放在 `build/gui/<模式>/<平台>/`，安装镜像和压缩包放在 `build/upload_tmp_dir/`。

只验证本机可运行 `./pre_build.sh` 或 `./pre_build.sh gui`。交叉打包先运行宿主机的服务预检，目标平台的测试在原生 runner 上执行。[Actions](../.github/workflows/release.yml) 共用一份原生矩阵。每个构建目标在同一运行器先执行一次 `./pre_build.sh`，随后分步运行 `./build.sh --package-only release` 和 `./build.sh --package-only test`，桌面行三次都追加 `gui`。`--package-only` 依赖本次预检生成的嵌入资源，每次打包都检查可执行文件、包内容和对应清单。

- Linux 在 `ubuntu-24.04` 上原生构建 amd64，在 `ubuntu-24.04-arm` 上原生构建 arm64。每种架构的服务和桌面作业使用独立运行器。
  - 每种架构交付两个服务 ZIP `<项目名>_linux_<架构>_<模式>_<版本>.zip` 和一个正式版 DEB。升级时按[在线升级配置](online_update.md)选择对应架构。
  - 每种架构交付两个桌面 ZIP `<项目名>_gui_linux_<架构>_<模式>_<版本>.zip`。仅桌面作业安装 X11、OpenGL 和字体开发库，链接使用 fltk2go 自带的对应架构静态库。
- `macos-15` 安装 `create-dmg` 后生成两个双架构 DMG 和一份 Cask。
- `windows-2025` 先安装 Mesa，再安装 MSYS2、MinGW 和 ImageMagick，构建两个带图标和版本信息的 GUI ZIP 和一份 WinGet 清单。

正式版还会生成 [APT、Homebrew 和 WinGet 安装文件](installation.md)。Ubuntu 使用 `dpkg-dev` 提供的工具分析运行库依赖并打包。缺少这些工具时本地仍能打 ZIP，发布工作流会报错。macOS 和 Windows 在产物完成后计算 SHA-256，生成 Cask 和 WinGet 清单。

无桌面构建无需安装 FLTK、Mesa、图形工具或显示服务器，验包会检查二进制未链接 fltk2go。模板的 xjbBox 和 SQLite 驱动用到 CGO，构建时需要 C 工具链。原生窗口另需 C++ 工具链和对应平台的 fltk2go 库。

- macOS 需安装 Xcode 命令行工具和 `create-dmg`。脚本用 `lipo` 合并双架构程序，生成 `Contents/Info.plist`，完成应用签名，再生成带“应用程序”快捷方式的镜像。包标识取自 `ProjectBundleID`，其中的下划线转成连字符。版本取自 `ProjectVersion`，去掉开头的 `v`。
- macOS 和 Windows 共用 `resources/imgs/Icon.png`，实例项目可替换。macOS 用它生成应用和卷图标。若存在 `resources/imgs/dmg_bg.png`，脚本会把背景图传给 `create-dmg`。`--skip-jenkins` 跳过 Finder 脚本，镜像可包含该图片，Finder 的背景和图标排版不会自动设置。
- Windows 使用 MinGW-w64、ImageMagick 和 7-Zip。`magick` 生成多尺寸 ICO，`windres` 将图标、`ProjectName` 和 `ProjectVersion` 编成资源，Go 链接后自动清理本次生成的 `main.syso`。在安装了 MinGW-w64 交叉工具链、ImageMagick 和 zip 的 macOS 上，可运行 `GOOS=windows bash ./build.sh release gui`。
- Linux 桌面需要 X11、OpenGL 和字体相关开发库，运行时需要图形会话。

## 可选签名

`build.sh` 开头的签名参数默认留空，构建无需开发者证书。未签名的包会在日志中以红字提示平台风险和使用注意事项。显式配置签名后，签名或验签失败会停止构建。私钥和密码留在签名机器的凭据存储中。

- macOS 默认只给 `.app` 做本地临时签名，DMG 未签名。填写 `SIGN_MACOS_IDENTITY` 后，`sign_macos.sh` 使用钥匙串中的 Developer ID Application 身份签署并验证通用应用，再由 `create-dmg --codesign` 签署镜像。签名不包含 Apple 公证，脚本不会上传应用。
- Windows 默认生成未签名的 EXE。填写 `SIGN_WINDOWS_CERT_SHA1` 和 `SIGN_WINDOWS_TIMESTAMP_URL` 后，`sign_windows.sh` 用 Windows SDK 的 `signtool.exe` 从证书存储按指纹选证书，使用 SHA-256 签名、加时间戳并验签，最后才压缩。签名机器需要能在 PATH 中找到该工具并访问证书私钥。

## 启动与业务调用

程序依次加载配置、打开存储、迁移表结构、启动 API 和 Policy，再处理测试台与 frontend。测试台只在 debug 和 test 模式按配置开启。frontend 关闭时也可以使用原生窗口。

无桌面包忽略 `gui_cfg`。带 `gui` 标签的程序默认显示窗口并尝试创建系统托盘，已有配置无须补字段。设置 `gui_cfg.enabled: false` 可关闭窗口和托盘，只运行服务。

桌面包不携带开发者的配置或服务端部署样例。首次启动沿用 `SyncConfigFile` 生成配置，缺省监听本机。

| 启动方式 | 配置文件 |
| --- | --- |
| macOS 应用包，所有模式 | `~/Library/Application Support/<项目名>/conf/config.yaml` |
| 桌面 ZIP 解压后，test 或 release | 可执行文件旁的 `conf/config.yaml` |
| 普通服务，test 或 release | 工作目录下的 `conf/config.yaml` |
| 应用包外，debug | 工作目录下的 `example_files/config_local.yaml` |

macOS 应用包的日志和默认 SQLite 文件也写入用户目录下同一项目的 `logs/` 和 `data/`，可以从只读镜像启动。其他构建的日志和相对路径的 SQLite 文件仍以可执行文件目录为基准。

原生窗口在主线程处理事件。显示和隐藏窗口属于本地操作。“检查 API”在进程内调用 `api_executer.APIExecuter`，选择 Ability 已注册的公开方法 `test`，并检查 `CallToolResult.isError`。它能验证方法注册和执行，网络监听需要从相应协议另行验证。

扩展业务时沿用 `tools/call` 的 `name` 和 `arguments`。用户身份、API key 权限和异步受理由同一个执行入口处理。其他进程的客户端可以使用已有通信协议。

## 关窗与退出

模板用 fltk2go 的 `tray.NewUISystemTray` 创建系统托盘，图标与打包共用 `resources/imgs/Icon.png`。关闭或隐藏窗口后，API、Policy 和已启用的页面继续运行，存储连接保持打开。点击托盘图标或选择“显示窗口”可恢复窗口。macOS 还可从 Dock 恢复。

如果没有可用托盘，程序会记录警告。macOS 保留 Dock 恢复入口，Windows 和 Linux 保留窗口并提示使用系统最小化。Linux 桌面需要支持 StatusNotifierItem 的会话。

窗口和托盘的“退出程序”、macOS 的系统退出请求以及进程退出信号共用 `common.NotifyExitContext`。取消后 `fltk2go.Quit` 唤醒 `RunUntilQuit`，释放托盘和窗口，再由 main 依次关闭 frontend、停止 API、停止 Policy 并等待在途任务，最后关闭存储。调试台随进程结束。
