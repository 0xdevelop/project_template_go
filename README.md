# project_template_go

Go 服务项目模版。协议、鉴权、异步任务和存储由 [xjbBox](https://github.com/0xdevelop/xjbBox) 提供，项目只写业务方法；另带开发调试台、方法文档、桌面版和发布流程，一条命令实例化为新项目。

程序级 runtime 承载配置、监听、调度与容错，test_ui 与 frontend 调用已挂载的 API。详见[承载关系交互页](docs/template_runtime.html)与[配套说明](docs/template_runtime.md)。

[下载安装与命令行安装](docs/installation.md) · [桌面构建、托盘与退出](docs/desktop.md)

## Quick Start

实例化时要传入项目的 API key 前缀，例如 `svc_`。前缀只允许小写字母、数字和下划线，以 `_` 结尾，最长 12 个字符。

**已有 `go.mod`** 时自动读取 module path。

```bash
cd my_project
wget -qO- https://raw.githubusercontent.com/0xdevelop/project_template_go/latest/new_project.sh | bash -s -- svc_
```

**没有 `go.mod`** 时先传 module path，再传前缀。

```bash
cd my_project
wget -qO- https://raw.githubusercontent.com/0xdevelop/project_template_go/latest/new_project.sh | bash -s -- github.com/myorg/my_service svc_
```

`new_project.sh` 从 `refs/tags/latest` 获取已通过发布验收的模板。标签缺失时停止。脚本替换模块路径、项目名、包标识和示例文件名，版本从 `v0.0.1` 开始，清空模板变更记录，保留目标已有的 `LICENSE` 和 `README.md`。拉取需要 Git 和 Bash，生成文档需要 Go。按脚本提示补齐生成步骤后，首次提交前运行 `./build.sh`。

Linux 服务 ZIP 的手动升级与回退见[在线升级](docs/online_update.md)。

## 验证码日志与可选邮件

真实生成的验证码始终记录服务 INFO 日志；邮件未配置齐全时仅日志提示，不阻断启动。邮件开关、已填字段校验、响应与失败处理见 [操作说明](docs/verification_delivery.md)，日志不代表邮件成功或码有效。

## 增加业务接口

写一个普通函数，按谁能调用选一个函数登记，JSON-RPC、MCP、WebSocket、gRPC 随即都能调用：

```go
xjb_api_services.PublicMethod("product.list", "浏览商品", listProducts),               // 无需鉴权
xjb_api_services.LoginMethod("order.get", "查询我的订单", getOrder),                    // 登录后可用
xjb_api_services.LoginMethod("order.export", "导出我的订单", exportOrders).RunAsync(), // 后台执行
xjb_api_services.APIKeyMethod("order.sync", "同步我的订单", syncOrders),                // 第三方可用 API key 调用
```

步骤、账户与 API key 管理、统一回调见 [给项目增加接口](docs/extend_api.md)，可照抄的代码在 [`ability/ability_example_test.go`](ability/ability_example_test.go)。

```mermaid
flowchart LR
    Caller["调用方"] --> Protocol["JSON-RPC / MCP / WebSocket / gRPC"]
    Protocol --> Gate["统一处理权限"]
    Gate -->|公开方法| Execute["统一执行"]
    Gate -->|登录凭证| Account["账户体系校验"] --> Execute
    Gate -->|API key| Key["API key 校验"] --> Execute
    Execute --> Methods["SDK 内置方法 / ability 业务方法"]
    Methods --> Hook["BeforeReturn 回调"] --> Result["返回结果"]
```

### 目录

```text
project_template_go
├── main.go        启动顺序：配置 → 存储 → API → 前端 → 桌面窗口
├── ability        业务方法，父包汇总子包；新增业务只改这里
├── api            把配置和业务方法交给 xjbBox，不写业务
├── config         项目名、版本、API key 前缀和配置文件
├── common         信号处理、路径和资源准备
├── custom_cmd     version、update、rollback 等命令
├── frontend       前端页面服务
│   └── test_ui    开发调试台，release 不启动
├── guis           可选的桌面窗口
└── docs           文档，api_methods.md 由脚本生成
```

### 关键约束（全文见 `AGENTS.md`）

- 不在本仓修改或复制协议、鉴权、任务和存储的实现，需要改时改 xjbBox。
- 换数据库只改 `storage_cfg.primary`，见 [数据库](docs/storage.md)。
- 异步方法必须可以重复执行。多个实例共用一个库时，只能有一个执行任务。
- 改动方法后运行 `./gen_api_docs.sh`。对外文档只有调试台的 `GET /docs_api`。
- `./pre_build.sh` 只做本机预检，`./build.sh` 复用预检并打包。桌面版及多模式构建见[构建说明](docs/desktop.md)。
- 获得发版授权后，在与远端同步的干净 `main` 上运行一次 `./git_tag.sh`。只推 `main`，Actions 在全部产物核验通过后发布。详见[发版与恢复](docs/product_acceptance.md#2-发版底稿)。
- 按[产品验收要求](docs/product_acceptance.md)用 GitHub Release assets 和官方安装脚本完成部署、业务验证与卸载。参见 [v0.0.26 实测记录](docs/acceptance_v0.0.26.md) 和 [v0.0.24 实测记录](docs/acceptance_v0.0.24.md)。

### 默认端口

JSON-RPC `13001`、MCP `13002`、test_ui `13003`（`test_ui_cfg`，`127.0.0.1` 仅本机，`0.0.0.0` 对外）、WebSocket `13004`、gRPC `13005`。

前端壳子、构建入口与 `frontend_cfg` 配置见 [`docs/frontend.md`](docs/frontend.md)。

资源准备与启动门禁见[资源准备契约](docs/resource_preparation.md)。

发布旧版本清理的幂等与失败边界见[清理契约](docs/release_cleanup.md)。官方 runner 排不到时自动换自建 runner，见[发版使用的 runner](docs/runner.md)。
