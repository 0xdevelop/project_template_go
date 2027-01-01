# 在线升级

本页适用于从 Linux 服务 ZIP 部署的实例。用主程序命令手动升级或回退，不自动升级，也不在 systemd 启动前联网。通过 APT、Homebrew 或 WinGet 安装的程序按[对应渠道](installation.md)升级。dpkg 管理的程序会拒绝 ZIP 覆盖和内置升级、回退。

```bash
project_template_go update
project_template_go update -y
project_template_go rollback
project_template_go rollback -y
project_template_go rollback project_template_go.bak_2026-12-11_13-00-00
```

这两条命令走 `custom_cmd`，处理完就退出，不会拉起 API、存储或前端。

配置在 `conf/config.yaml`：

```yaml
update:
  auto: false
  update_type: "github-release"
  upstream_url: "https://github.com/0xdevelop/project_template_go/releases/latest/download/project_template_go_linux_{arch}_release_{version}.zip"
```

`auto` 只保留兼容，不再生效。`{version}` 取 GitHub latest release 的标签。`{arch}` 取当前程序的 Go 架构，默认选择同架构的 Linux 无桌面 `release` 包。手动下载时，x86-64 选 `amd64`，AArch64 选 `arm64`。私有代码仓可将 `upstream_url` 指向公开的 release 仓。

旧实例首次升级到双架构版本前，若仍使用原来的默认地址，请将文件名中的 `_linux_release_` 改为 `_linux_{arch}_release_`。旧版升级命令已支持该占位符。自定义发布源按实际文件名配置。

## 升级到使用 xjbBox API SDK 的版本

v0.0.26 及更早的实例升级前先通知 gRPC 客户端：服务名从 `<项目名>.api.v1.APIService` 改为 `xjb_api.v1.APIService`，需要同步更新。JSON-RPC、MCP 和 WebSocket 不受影响。

数据库配置一般不用改，例外见[切换数据库](storage.md#切换数据库)。账户、登录状态、API key 和任务沿用原来的表。

默认安装根是 `/project_template_go`，系统级单元在 `/etc/systemd/system`。升级和回退会自己执行 `systemctl restart project_template_go.service`（不带 `--user`），一般需要 root 或 sudo。重启后每秒检查一次，进程开始监听端口才算成功；进程退出，或 60 秒仍未监听，就换回原来的程序和 systemd 单元、重新启动，并报错退出。检查用到系统自带的 `ss`。

下载后按 release 资产的 sha256 校验，失败不改安装目录。包内只取文件名恰好等于程序名的那个文件。当前二进制先复制为 `project_template_go.bak_<时间戳>`，再写入新文件。升级和回退都不改 `config.yaml`，缺少的 `update` 项按上面的默认值处理。`rollback` 默认用时间戳最新的备份；也可指定备份文件名。回退前会再留一份当前二进制的新备份。旧备份不会自动删除。

本地菜单 2 仍用于已经下载好的发布包，备份名相同，启动检查和恢复方式也相同。菜单 1 遇到已有配置会保留。安装或更新成功后，脚本只按固定文件名删除解压目录里安装包自带的文件；目录空了就移除，还有其他文件就保留。取消、失败和卸载时不清理，ZIP 始终不删。安装包不能直接解压到安装目录里执行。

### 从旧版本升级要注意

- **v0.0.30 及更早的安装包**：自带的安装脚本选菜单 1 会把配置换成示例配置，原配置留在 `conf/config.yaml.bak_<时间戳>`；结束时还会删掉解压目录，以及上一级目录里所有以程序名开头的文件。请换用新版安装包里的脚本。只能用旧脚本时选菜单 2，并先把 ZIP 解压到单独的空目录。
- **v0.0.12 及更早的配置**没有 `bind_address`，新版会拒绝启动并写明缺哪一项。升级前给每个启用的接口加上监听地址，仅本机用填 `127.0.0.1`，对外填 `0.0.0.0`。

## 流程

```mermaid
flowchart TD
  start([project_template_go update]) --> loadCfg[读 conf/config.yaml 的 update]
  loadCfg --> query[查 GitHub releases/latest]
  query --> same{已是 latest?}
  same -->|是| noop[什么都不做]
  same -->|否| confirm{已 -y 或终端确认 yes?}
  confirm -->|否: 无终端且无 -y| exitNoTTY[退出]
  confirm -->|否: 回答非 yes| cancel[取消]
  confirm -->|是| dl[下载 zip 并显示进度]
  dl --> verify{sha256 校验}
  verify -->|失败| leave[安装目录不动并退出]
  verify -->|通过| extract[解出同名二进制到缓存]
  extract --> bakBin[当前二进制备份为 bak_时间戳]
  bakBin --> replace[替换安装目录二进制]
  replace -->|失败| restore1[恢复二进制备份]
  replace -->|成功| restart[systemctl restart 后等待监听端口]
  restart -->|进程退出或 60 秒未监听| restore2[恢复旧程序和单元，重启后报错]
  restart -->|已监听| done([完成])
```

```mermaid
flowchart TD
  start([project_template_go rollback]) --> pick[指定备份名或取时间戳最新 bak]
  pick --> confirm{已 -y 或终端确认 yes?}
  confirm -->|否| cancel[退出]
  confirm -->|是| safety[当前二进制再备份一份]
  safety --> repl[用备份替换二进制]
  repl -->|失败| keep[保留当前并退出]
  repl -->|成功| restart[systemctl restart 后等待监听端口]
  restart -->|进程退出或 60 秒未监听| undo[恢复回退前的程序，重启后报错]
  restart -->|已监听| done([完成])
```
