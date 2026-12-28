# v0.0.24 发布与安装实测

以下时间均为 2026-12-28 UTC。记录仅适用于[上游模板的这次发布](https://github.com/0xdevelop/project_template_go/releases/tag/v0.0.24)，由模板生成的项目需单独验收。

## 发布与回读

[功能提交 026558d](https://github.com/0xdevelop/project_template_go/commit/026558dd3fa823704134dfbb9affd2396c7e2f2a) 同步到 `main` 后，在干净工作树执行一次 `./git_tag.sh`，生成[版本提交 3029ac7](https://github.com/0xdevelop/project_template_go/commit/3029ac79af965f928751fe6531d1bd14a7827502)。[Actions 52350453285](https://github.com/0xdevelop/project_template_go/actions/runs/52350453285) 在同一提交上完成预检和 release、test 两种构建。

| 平台 | 构建完成 | 核对结果 |
| --- | --- | --- |
| Ubuntu amd64 | 17:48:10 | 服务 ZIP 两件，正式 DEB 一件 |
| Ubuntu arm64 | 17:47:30 | 服务 ZIP 两件，正式 DEB 一件 |
| Windows amd64 | 17:51:07 | Mesa 在 MinGW 之前安装，GUI ZIP 两件，WinGet 清单一件 |
| macOS 15 | 18:15:16 | arm64 和 x86_64 通用 DMG 两件，Homebrew Cask 一件 |

首轮 macOS 作业在 17:59:24 因未分配到托管运行器失败，执行步骤为零。[自动重排](https://github.com/0xdevelop/project_template_go/actions/runs/52353095578) 只重试失败项。第 2 轮在 18:09:42 获得 macOS 运行器，其余平台沿用首轮结果。

18:15:23 公开 Release `501241970`。[清理作业](https://github.com/0xdevelop/project_template_go/actions/runs/52350453285/job/161935305389) 在 18:15:34 自动移除 `v0.0.20` 的 Release `490818750` 和同名远端标签。18:15:43 至 18:15:48 用 `git ls-remote --refs origin refs/heads/main 'refs/tags/v*' refs/tags/latest` 和 GitHub Releases API 回读，GitHub Latest、Git 的 `latest`、最高版本标签 `v0.0.24` 均对应 `3029ac7`。`v0.0.21` 的 Release 与标签、`v0.0.22` 和 `v0.0.23` 的原失败标签仍在。

## 公开附件

18:15:33 至 18:16:05 用 `gh api repos/0xdevelop/project_template_go/releases/latest` 取公开清单，和 `bash -c 'source scripts/package_release.sh; package_release_files'` 的文件名逐项对照。用 `curl -fsSL --retry 3 --max-time 240 "$url" -o "$name"` 下载下表各项，用 `wc -c` 和 `shasum -a 256 "$name"` 检查。共 12 件、165,264,195 字节。每项大小符合 API 记录，下载摘要、GitHub `digest` 与对应平台的构建日志一致。

| 附件原名及下载地址 | 字节 | SHA-256 |
| --- | ---: | --- |
| [0xdevelop.project-template-go.yaml](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/0xdevelop.project-template-go.yaml) | 832 | `430eb11e3b6d9b2867c674dbbe907c1a3270c29b811b38134cdb5f22ac5c1610` |
| [project-template-go.rb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project-template-go.rb) | 394 | `c734576dd6d19cf6e30f7e41dbd8626080d3c91614042fed89f825cab586cc20` |
| [project-template-go_0.0.24_amd64.deb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project-template-go_0.0.24_amd64.deb) | 13557234 | `6e3768d5304a06f355aa1fc4e710dcf50211534f5cdbc116a7443e995d4e3da7` |
| [project-template-go_0.0.24_arm64.deb](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project-template-go_0.0.24_arm64.deb) | 12096274 | `1d6b219af1db657331b55bff24f81b211a87e5e287542907cf46616cfc41f2bd` |
| [project_template_go_gui_windows_amd64_release_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_gui_windows_amd64_release_v0.0.24.zip) | 14962968 | `a483f6af8ba30219b5f773aa9fcb21e69e980b2f9cebdb5f6f1def1ca393d6aa` |
| [project_template_go_gui_windows_amd64_test_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_gui_windows_amd64_test_v0.0.24.zip) | 14963475 | `27efc0164db86ff102a3fcb749826172a8914ad6e8c790f070d2665f455c0c04` |
| [project_template_go_linux_amd64_release_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_linux_amd64_release_v0.0.24.zip) | 13672556 | `0ae59bc4549218bb9f349a31c54e41f38ee852acd0af34a4ae59775b7dffaa94` |
| [project_template_go_linux_amd64_test_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_linux_amd64_test_v0.0.24.zip) | 13672485 | `743578388d0bdb1941ac91793e5ddde0144a6476f9698a371d16a8d6d40bf236` |
| [project_template_go_linux_arm64_release_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_linux_arm64_release_v0.0.24.zip) | 12179696 | `8ba9a92fe6de14785e85d8f0c9ebb8cb0b6f31a44fc53eda16f45b6be54363ca` |
| [project_template_go_linux_arm64_test_v0.0.24.zip](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_linux_arm64_test_v0.0.24.zip) | 12179662 | `7c2562a05c889d02b480a65c22baafa6f4afadafe6e476930f098dc2b417267e` |
| [project_template_go_release_v0.0.24_darwin_universal.dmg](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_release_v0.0.24_darwin_universal.dmg) | 28989349 | `8d37ae33385979e22c248860ea12acc5d66194022e777585cd51e7dd2a9b3b81` |
| [project_template_go_test_v0.0.24_darwin_universal.dmg](https://github.com/0xdevelop/project_template_go/releases/download/v0.0.24/project_template_go_test_v0.0.24_darwin_universal.dmg) | 28989270 | `cb6d33014a9151838af5d357cb983ff699ad60aa9a9e329cff4730a6c2866d0c` |

六个 ZIP 均通过 `unzip -tq`，两个 DMG 均通过 `hdiutil verify`。Cask 通过 `ruby -c`，Cask 和 WinGet 的摘要分别匹配正式 DMG 和 Windows 正式 ZIP。18:16:10 至 18:16:14 用 `go version -m` 检查解包文件，Linux 的两个架构、两种模式均无 FLTK 依赖，Windows 两个 GUI 包均含 `fltk2go v0.0.60`。用 `bsdtar -xOf` 提取两个 DEB 中的程序，`cmp` 与同架构正式 ZIP 内的程序逐字节一致。

## ARM64 正式 ZIP 安装与卸载

18:16:09 启动临时 Ubuntu 24.04.5 LTS 虚拟机，内核 `6.8.0-155-generic`，架构 `aarch64`，PID 1 为 systemd，只有回环接口。主机把上表公开下载的 ARM64 正式 ZIP 原样通过临时块设备送入虚拟机，按原长度 12,179,696 字节读取。18:18:46 在虚拟机内执行 `sha256sum -c -` 再次核对摘要，初始安装目录和单元都不存在。

18:18:47 以 root 运行包内的[官方安装脚本](../example_files/install_project_template_go.sh)，选择菜单 1。脚本安装后会清理解压目录，事先在独立子目录保留了相同脚本用于菜单 3。脚本与发布提交中的文件逐字节一致，SHA-256 为 `ef758001d524eda81c42cd86c26b17a6fb5b9a79431df5dd6b91eb1373e9a85e`。

```bash
zip=project_template_go_linux_arm64_release_v0.0.24.zip
mkdir payload
(cd payload && busybox unzip -q "../$zip")
mkdir uninstall
cp payload/project_template_go/install_project_template_go.sh uninstall/
printf '1\n' | bash payload/project_template_go/install_project_template_go.sh
unit=project_template_go.service
systemctl is-enabled "$unit"
systemctl is-active "$unit"
systemctl show "$unit" -p MainPID -p FragmentPath -p ActiveState -p SubState -p ActiveEnterTimestamp -p NRestarts
/project_template_go/project_template_go version
```

- 实际安装目录为 `/project_template_go`。`/etc/systemd/system/project_template_go.service` 已启用，状态 `active/running`，PID 为 1054，自动重启次数为 0。
- `/proc/1054/exe` 指向 `/project_template_go/project_template_go`。版本为 `v0.0.24`，模式为 `Release`，提交为 `3029ac79af`。程序 SHA-256 为 `93a16004256e3d3ae5e940d185236254bacfc0f7fd896d23e2fe81062cb02fba`，与下载包内的程序一致。
- `ss -ltnp` 显示 API 监听 `*:13001`、`*:13002`、`*:13004`、`*:13005`，前端监听 `127.0.0.1:13006`。ZIP 安装会直接启动服务，实际部署前需核对监听范围。此次虚拟机没有外部网卡。

### 调用与重启

对各行的方法名和请求 ID 执行以下请求。以 `jq` 检查原始响应的 `id`、`jsonrpc`、`result.isError` 和 `result.content[0].text`。启动与重启后第一次连接各遇到一次拒绝，按 curl 参数等待 1 秒重试后成功。

```bash
data=$(jq -cn --arg m "$method" --arg i "$id" \
  '{jsonrpc:"2.0",id:$i,method:"tools/call",params:{name:$m,arguments:{}}}')
curl -sS --retry 10 --retry-connrefused --retry-delay 1 --max-time 4 \
  -A 'template-acceptance/1' -H 'Content-Type: application/json' \
  -o response.json -w '%{http_code}' --data "$data" http://127.0.0.1:13001/
```

| 时间 | 方法 | ID | HTTP | isError | 返回内容 |
| --- | --- | --- | ---: | --- | --- |
| 18:18:48 | `test` | `success` | 200 | false | `this is test method, request is success` |
| 18:18:48 | `no.such.method` | `missing` | 200 | true | `10001 method not found` |
| 18:18:48 | `task.list` | `anonymous` | 200 | true | `10004 permission denied` |
| 18:18:49 | `test` | `restarted` | 200 | false | `this is test method, request is success` |

前三次调用后用 `stat` 核对 SQLite 文件 `/project_template_go/data/project_template_go.db`，大小 151,552 字节。执行 `systemctl restart project_template_go.service` 后 PID 由 1054 变为 1112，随即完成第四次调用。

18:18:49 用同一官方脚本的菜单 3 卸载。

```bash
printf '3\nyes\n' | bash uninstall/install_project_template_go.sh
systemctl daemon-reload
systemctl is-active --quiet project_template_go.service
systemctl show project_template_go.service -p LoadState --value
ss -H -ltn
```

卸载后服务已停止，单元状态为 `not-found`。安装目录、单元文件、启用链接和 `/proc/1112` 均不存在，13001 至 13006 无监听。虚拟机于 18:18:52 关机。

## ARM64 本地 DEB 安装与卸载

18:19:50 另启一台相同系统、仅回环联网的临时虚拟机。18:22:27 对传入的公开 ARM64 DEB 复算 SHA-256，和上表一致。按[命令行安装说明](installation.md#ubuntu)验证本地包。

```bash
apt -y install ./project-template-go_0.0.24_arm64.deb
dpkg-query -W -f='${Status} ${Version} ${Architecture}\n' project-template-go
systemctl enable --now project_template_go.service
systemctl is-active project_template_go.service
systemctl show project_template_go.service -p MainPID -p FragmentPath -p ActiveState -p SubState -p ActiveEnterTimestamp
```

- APT 提示 `_apt` 无法访问 root 的私有临时目录，改由 root 读取本地包。安装结果为 `install ok installed 0.0.24 arm64`，首次安装后服务为 `inactive/disabled`，配置权限为 `0600`。
- `/usr/bin/project_template_go` 指向 `/project_template_go/project_template_go`，程序摘要与 ZIP 安装结果一致。18:22:29 显式启用后，`/usr/lib/systemd/system/project_template_go.service` 为 `active/running`，PID 为 1192。
- 按上节命令调用 `test`，请求 ID 为 `deb`。首次连接被拒绝，18:22:30 重试得到 HTTP 200、`isError=false` 和 `this is test method, request is success`。SQLite 文件大小为 151,552 字节。
- 18:22:30 执行 `apt -y remove project-template-go` 和 `systemctl daemon-reload`，程序、命令链接、单元、启用链接、进程及监听已清除，配置和数据库保留。18:22:31 执行 `apt -y purge project-template-go`，配置已删除，数据库仍在。18:22:33 虚拟机关机。

## 验收范围

安装和业务调用覆盖 Ubuntu ARM64 的正式 ZIP 及本地 DEB，业务仅覆盖上述 JSON-RPC 请求。未验证 Linux amd64 的实际安装、桌面交互、包管理器远端收录、已有安装的升级回滚或外部数据库。此次未做发行者签名，macOS 应用仅有临时签名，未验证 Developer ID 公证和 Windows SmartScreen 放行。
