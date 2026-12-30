# v0.0.26 发布与安装实测

2026-12-29，全文时间均为 UTC。[正式发布](https://github.com/0xdevelop/project_template_go/releases/tag/v0.0.26) 的 16 件附件全部下载并核对。Ubuntu ARM64 通过官方 ZIP 的安装、systemd 启动、业务调用、重启和卸载。另测了 ARM64 DEB 及 Linux 双架构桌面版。

## 发布与回读

- 09:15:06 至 09:15:44 在代码机器执行 `./build.sh`，20 个有测试的 Go 包通过，核对 21 个方法，服务包验包通过。`go mod verify`、`go mod tidy -diff`、`actionlint`、`bash scripts/test_release.sh` 和 `python3 scripts/test_release_cleanup.py` 均通过，清理回归共 22 项。
- 09:16:27 提交 [92b69d6](https://github.com/0xdevelop/project_template_go/commit/92b69d6a6a4e6521c5a3aa8a110cd723d83d161f) 纳入 Linux 双架构 GUI，09:16:35 提交 [a792d3e](https://github.com/0xdevelop/project_template_go/commit/a792d3e438e5ead7b75ac84650aa747d8c9ee383) 升级依赖。核对两笔提交后推送 `main`。09:17:19 至 09:17:57 在同步的干净分支执行一次 `./git_tag.sh`，构建及 20 个包的测试通过。脚本提交并推送 [a201e1c](https://github.com/0xdevelop/project_template_go/commit/a201e1c0de6cbb9c5701e24fe9236b329d4a3f32)，只推送 `main`。
- [Release_Build #28](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998) 在 09:17:58 创建。Linux 和 Windows 首轮完成。macOS 前三次均未分配到运行器，`runner_id=0`、零步骤，GitHub 注解确认未取到作业。[首次](https://github.com/0xdevelop/project_template_go/actions/runs/52492070737)和[第二次](https://github.com/0xdevelop/project_template_go/actions/runs/52494548758)自动重排后，[第三次达到上限](https://github.com/0xdevelop/project_template_go/actions/runs/52497018748)。10:05:14 确认没有重叠运行、草稿和提交未变后，执行一次 `gh run rerun 52489586998 --failed --repo 0xdevelop/project_template_go`。第 4 次沿用已成功作业，10:05:57 获得 macOS 运行器。[最后一次 Requeue](https://github.com/0xdevelop/project_template_go/actions/runs/52498369455) 因成功而跳过。

| 构建作业 | 成功时间 | 实际附件 |
| --- | --- | --- |
| [Linux amd64 服务](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162384156148) | 09:22:32 | release、test ZIP 和 release DEB |
| [Linux arm64 服务](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162384156263) | 09:21:10 | release、test ZIP 和 release DEB |
| [Linux amd64 桌面](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162384156166) | 09:21:42 | release 和 test ZIP |
| [Linux arm64 桌面](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162384156390) | 09:21:28 | release 和 test ZIP |
| [Windows amd64 桌面](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162384156290) | 09:24:27 | release、test ZIP 和 WinGet 清单，Mesa 先于 MSYS2/MinGW 安装 |
| [macOS 15 桌面](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162410058191) | 10:11:13 | 安装 create-dmg 后生成两份双架构 DMG 和 Homebrew Cask |

10:11:24 [Publish](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162413380477) 公开 Release `502136538`。10:11:36 至 10:11:37 [RemoveOldRelease](https://github.com/0xdevelop/project_template_go/actions/runs/52489586998/job/162413521354) 自动移除 `releases/501241970` 和 `git/refs/tags/v0.0.24`。10:11:40 运行成功结束。

10:13:08 至 10:13:20 用 `git ls-remote --refs origin refs/heads/main 'refs/tags/v*' refs/tags/latest` 和 `gh api` 回读 `releases/latest`、`releases/tags/v0.0.26` 和发布列表。GitHub Latest、最高正式标签 `v0.0.26`、远端 `latest` 与 `main` 一致指向 `a201e1c0de6cbb9c5701e24fe9236b329d4a3f32`。正式发布保留 v0.0.26 和 v0.0.25，旧裸标签 v0.0.22、v0.0.23 及其他未轮换版本标签与发布前一致。

## 实际下载与包内容

10:13:27 至 10:14:06 用 `curl -fsSL --retry 4 --retry-delay 2 --connect-timeout 25 --max-time 300 --proto '=https'` 逐件下载下表原始 URL。共 222,147,610 字节。按文件名比对清单，核对大小和 `shasum -a 256`。10:14:14 将六个构建作业日志中的 `Verified` 摘要、GitHub `digest`、本地文件 SHA-256 比对，16 件全部一致。

| 公开附件 | 字节 | SHA-256 |
| --- | ---: | --- |
| [0xdevelop.project-template-go.yaml](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/0xdevelop.project-template-go.yaml) | 832 | `5e8c89e3bbfcccdd5ce54b11b526ee0c3c3e258f8beae5b7d3b3ca5507b5700b` |
| [project-template-go.rb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project-template-go.rb) | 394 | `715616b707fa595167bc0b36ab0a2fc49808883508661e3cad267bc68382ca69` |
| [project-template-go_0.0.26_amd64.deb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project-template-go_0.0.26_amd64.deb) | 13557222 | `0eebf0334cfd2147345f690b239885fb32c4fec83b4c95b0ce48f0c138b2f2c9` |
| [project-template-go_0.0.26_arm64.deb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project-template-go_0.0.26_arm64.deb) | 12096312 | `fe1ad43f2849dc608591238435bafbed9545d518685d41df8b4004c7f2a9c954` |
| [project_template_go_gui_linux_amd64_release_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_linux_amd64_release_v0.0.26.zip) | 14981602 | `d9a6d28cd6917498b3dc7a8a1a4036f971e913cab2c272cea4c28950bb9a4646` |
| [project_template_go_gui_linux_amd64_test_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_linux_amd64_test_v0.0.26.zip) | 14981508 | `c8dbf8517cfd337aefd7e0f9e02049cf563aae223ad1af6402435a6ae16e2aed` |
| [project_template_go_gui_linux_arm64_release_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_linux_arm64_release_v0.0.26.zip) | 13459615 | `172b912c34cad67adb6e64f5df0244d2ed5b5553b5ae7c8b4e8716bf863878fc` |
| [project_template_go_gui_linux_arm64_test_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_linux_arm64_test_v0.0.26.zip) | 13459631 | `d5deec616940e339a1fb11d85644b533534110143c2e36baec0a8c5291a0542d` |
| [project_template_go_gui_windows_amd64_release_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_windows_amd64_release_v0.0.26.zip) | 14964053 | `23665b4f93ea61d3209e64f1848ce7668950b3443c68b72c1a73bb1b4774c54c` |
| [project_template_go_gui_windows_amd64_test_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_gui_windows_amd64_test_v0.0.26.zip) | 14963217 | `9a9f145c501c534fa1c9b505c29eb68d0404b750a423b78565ff8daa5ef4c450` |
| [project_template_go_linux_amd64_release_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_linux_amd64_release_v0.0.26.zip) | 13672645 | `35a624c5fc6f3b6c8d7c2469f6e1980a5efd8ff1bf3805799773be6186612e37` |
| [project_template_go_linux_amd64_test_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_linux_amd64_test_v0.0.26.zip) | 13672567 | `5d17a99c12c5a343f4847e1aafcc827136ffbcac1a658bad5c6c5d64c800549a` |
| [project_template_go_linux_arm64_release_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_linux_arm64_release_v0.0.26.zip) | 12179701 | `7cc0ac7111d4b644b8eace6192923883bf0d36b8e95820cffc1dc60f44a69c61` |
| [project_template_go_linux_arm64_test_v0.0.26.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_linux_arm64_test_v0.0.26.zip) | 12179687 | `5564f225436da6bd91665674547588ade8a21282a3328c903460a077b1b29211` |
| [project_template_go_release_v0.0.26_darwin_universal.dmg](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_release_v0.0.26_darwin_universal.dmg) | 28989360 | `cd422d84e2556bdf4ef2cbd93ccf911d0887a8b357a6508a55701c71e0e6dcf1` |
| [project_template_go_test_v0.0.26_darwin_universal.dmg](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.26/project_template_go_test_v0.0.26_darwin_universal.dmg) | 28989264 | `5601d95a590a43a193539242cb07ceb94843a2fd4033fc3467695f628e24c436` |

10:15:08 至 10:15:26 完成以下检查。

- `unzip -tq` 检查 10 个 ZIP。四份服务 ZIP 内的安装脚本及单元文件与仓库样例逐字节相同。用 `bsdtar -xOf` 和 `cmp` 检查两个 DEB 的程序，与同架构 release ZIP 内的程序一致。
- `hdiutil verify` 校验两份 DMG，只读挂载并用 `codesign --verify --strict` 检查应用，签名均为 `adhoc`。用 `lipo -archs` 确认 `x86_64 arm64`，再用 `lipo -thin` 分别提取并验证，检查后卸载镜像。
- `go version -m` 核对 10 个 ZIP 的程序和 4 个 macOS 切片。全部为 `go1.26.10`、`xjbBox v0.1.130` 和上述发布提交，10 个 GUI 程序或切片均含 `fltk2go v0.0.61`，4 个服务程序均无该依赖。两个 Windows 程序显示 `vcs.modified=true`，其他 12 个均为 `false`。[构建脚本](../build.sh) 在 Windows 编译前将未跟踪的 `main.syso` 放入包目录，编译后移除。
- `x86_64-w64-mingw32-objdump -p` 确认两份 Windows EXE 使用 GUI 子系统，含图标、图标组和版本资源，安全目录为空。`ruby -c` 检查 Cask，再核对其 DMG 地址和摘要。解析 WinGet YAML，核对版本、x64 架构、嵌套 EXE 路径、ZIP 地址和摘要。

## 隔离环境与官方 ZIP

用 vfkit 启动临时 Ubuntu 24.04.5 LTS，内核 `6.8.0-155-generic`，`aarch64`，PID 1 为 systemd。09:18:36 至 09:20:09 准备虚拟机工具，随后关机。验收启动时不配置外部网卡，`/sys/class/net` 只有 `lo`。用临时块设备送入上表的 arm64 服务 release ZIP、arm64 DEB 和 4 个 Linux 桌面 ZIP，在虚拟机内执行 `sha256sum -c selected.sha`，6 件均通过。

10:14:20 首次启动，安装成功，`test` 正常。临时验收脚本将未知方法的错误内容与展示用的简写字符串直接比较，10:14:26 中断，10:14:57 关机。10:15:26 再次启动，读取上次响应，`content[0].text` 实为含 `error_code=10001` 和 `error_msg="method not found"` 的 JSON 字符串，符合[接口契约](https://github.com/0xdevelop/project_template_go/blob/v0.0.26/docs/api_description.md)。修正验收脚本的解析方式，10:15:31 先用菜单 3 卸载首轮安装，确认安装目录和单元均不存在，重新校验 6 件原包后完整执行以下步骤。

### 安装、调用与卸载

10:15:31 至 10:15:32 在虚拟机内以 root 解压并运行包内[官方脚本](../example_files/install_project_template_go.sh)。脚本安装后会清理解压目录，提前保留了一份相同的脚本供卸载。脚本 SHA-256 为 `ef758001d524eda81c42cd86c26b17a6fb5b9a79431df5dd6b91eb1373e9a85e`。

```bash
zip=project_template_go_linux_arm64_release_v0.0.26.zip
mkdir -p install/payload remove/menu
unzip -q "$zip" -d install/payload
cp install/payload/project_template_go/install_project_template_go.sh remove/menu/
printf '1\n' | bash install/payload/project_template_go/install_project_template_go.sh
unit=project_template_go.service
systemctl is-active --quiet "$unit"
systemctl is-enabled --quiet "$unit"
systemctl show "$unit" -p FragmentPath -p MainPID -p ActiveState -p SubState -p NRestarts -p UnitFileState
/project_template_go/project_template_go version
```

- 安装根目录为脚本规定的 `/project_template_go`。`/etc/systemd/system/project_template_go.service` 已启用，状态 `active/running`，`NRestarts=0`，`/proc/1205/exe` 指向 `/project_template_go/project_template_go`。版本输出为 `v0.0.26`、`Release`、`a201e1c0de`。程序 SHA-256 为 `f33b903d140bd5fabc2afa7bfc734781abbb2ae5c6f5fc1e77822e88e57b37e1`，与包内一致。
- `ss -H -ltnp` 显示该进程监听 `*:13001`、`*:13002`、`*:13004`、`*:13005` 和 `127.0.0.1:13006`。ZIP 自动启动服务，部署前需核对监听范围。`/project_template_go/data/project_template_go.db` 为 151,552 字节。

10:15:33 按下表的 `method` 和 `id` 发送 JSON-RPC 请求。用 `jq` 检查 `jsonrpc`、`id`、`resultType=complete`、`isError` 和 `content[0].text`，业务错误另用 `fromjson` 解码。前三次完成后执行 `systemctl restart "$unit"`，主进程从 1205 换为 1292，仍为 `enabled`、`active/running`、`NRestarts=0`，再执行第四次。

```bash
data=$(jq -cn --arg m "$method" --arg i "$id" \
  '{jsonrpc:"2.0",id:$i,method:"tools/call",params:{name:$m,arguments:{}}}')
curl -sS --retry 10 --retry-connrefused --retry-delay 1 --max-time 6 \
  -A 'template-acceptance/1' -H 'Content-Type: application/json' \
  -o "$root/$id.json" -w '%{http_code}' --data "$data" http://127.0.0.1:13001/
```

| 方法 | 请求 ID | HTTP | isError | 文本或解码后的错误 |
| --- | --- | ---: | --- | --- |
| `test` | `success` | 200 | false | `this is test method, request is success` |
| `no.such.method` | `missing` | 200 | true | `{"error_code":10001,"error_msg":"method not found"}` |
| `task.list` | `anonymous` | 200 | true | `{"error_code":10004,"error_msg":"permission denied"}` |
| `test` | `restarted` | 200 | false | `this is test method, request is success` |

10:15:33 用同一个官方脚本选择菜单 3 并确认卸载。

```bash
printf '3\nyes\n' | bash remove/menu/install_project_template_go.sh
systemctl daemon-reload
systemctl show "$unit" -p LoadState --value
ss -H -ltn
```

实测 `LoadState=not-found`，PID 1292、服务文件、自启链接和 `/project_template_go` 均已移除，检查的 `13001–13006`、`7095–7100` 端口无监听。

## ARM64 DEB

在同一隔离机上执行以下操作。10:15:39 安装完成，`dpkg-query` 返回 `install ok installed 0.0.26 arm64`，`/usr/bin/project_template_go` 指向上述程序，二进制摘要与 ZIP 相同，配置权限为 `0600`。初始状态 `inactive/disabled`。

```bash
apt -y install ./project-template-go_0.0.26_arm64.deb
dpkg-query -W -f='${Status} ${Version} ${Architecture}' project-template-go
systemctl enable --now project_template_go.service
```

`/usr/lib/systemd/system/project_template_go.service` 随后为 `enabled`、`active/running`，PID 1765，`NRestarts=0`。10:15:40 在 13001 端口复用上面的请求，`method=test`、`id=deb`，HTTP 200、`isError=false`，成功文本一致。SQLite 文件为 151,552 字节。

- 10:15:42 执行 `apt -y remove project-template-go` 后服务为 `not-found`，PID、监听、程序及链接消失，`/project_template_go/conf/config.yaml` 和数据库保留。
- 10:15:44 执行 `apt -y purge project-template-go` 后配置已移除，数据库仍保留在隔离盘内。

## Linux GUI 双架构

10:15:44 至 10:15:48，逐份解压桌面 ZIP，检查程序可执行，再以 `xvfb-run -a -s '-screen 0 1280x1024x24'` 运行临时验证脚本。ARM64 直接运行 `./project_template_go version` 和 `./project_template_go`，AMD64 使用 `rosetta ./project_template_go version` 和 `rosetta ./project_template_go`。每份的版本、模式和提交均匹配。各进程均记录 `GUI window opened`，并通过 `http://127.0.0.1:7095/` 的 `tools/call` 调用 `test`，请求 ID 为 `linux-gui`。

| 完成时间 | 架构 | 模式 | 请求与退出 |
| --- | --- | --- | --- |
| 10:15:45 | arm64 原生 | release | HTTP 200、`isError=false`，SIGTERM 后退出 |
| 10:15:46 | arm64 原生 | test | HTTP 200、`isError=false`，SIGTERM 后退出 |
| 10:15:47 | amd64 转译 | release | HTTP 200、`isError=false`，SIGTERM 后退出 |
| 10:15:48 | amd64 转译 | test | HTTP 200、`isError=false`，SIGTERM 后退出 |

四次均校验成功文本，执行 `kill -TERM` 和 `wait` 后检查相关端口无监听。验收脚本返回 0，10:16:03 虚拟机已关机。

## 未覆盖范围

Linux AMD64 服务包仅验包，未在原生 AMD64 主机安装。桌面测试使用 Xvfb，未操作真实桌面、系统托盘或检查视觉效果。macOS、Windows 未启动应用，未实装 Homebrew 或 WinGet。macOS 仅有临时签名，Windows 无嵌入签名，未验证开发者签名或公证。业务仅覆盖模板公开方法、未知方法及匿名拒绝，未执行带身份的任务、外部服务或生产部署。
