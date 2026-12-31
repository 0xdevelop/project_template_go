# 程序级 runtime 承载说明

这是承载关系说明，不是业务前端。
业务前端是 `frontend` 按 `frontend_cfg.enabled`
提供的标准化页面，和这份说明不是同一个东西。

与 [程序级 runtime 承载说明](template_runtime.html) 同一关系。
点 runtime，或点调用方。
弹框约当前窗口 86vw×84vh，里面的步骤全部展开。
调用方不排进 runtime 四面。

## 程序级 runtime

四面同时属于 main。
它们承载以后挂上的业务，
不排成业务前面的步骤。

### 选配置

`setupApp` 读编译时注入的 `mRunMode`。
值是 debug、test、release。空值按 debug。

普通服务按工作目录读配置。debug 用 `./example_files/config_local.yaml`，
test 与 release 用 `./conf/config.yaml`。桌面 ZIP 的 test 与 release 包从可执行文件旁读取 `conf/config.yaml`。
macOS 应用包各模式都用 `~/Library/Application Support/<项目名>/conf/config.yaml`，
日志和相对路径的 SQLite 文件也放在同一项目目录下。

`SyncConfigFile` 打印即将加载的路径。
读失败或解析失败时记日志并 `os.Exit(1)`。
目标文件不存在，或内容为空，
先写入 `generateDefaultConfig` 再加载。
生成的缺省只监听 `127.0.0.1`。
对外部署改配置里的地址，代码不替它改。
邮件未配置齐全只日志提示，不阻断启动；验证码仍按原流程记录 INFO。

### 监听

配置可用之后，先用 `xjb_storage` 打开数据库，再给 `ability.Models()` 建表。
任一步失败都不启动 API。
随后 `xjb_api_services.StartAPIServices` 检查每一个已启用的协议。
`bind_address` 为空，或 port 不在 1 到 65535，
main 记日志并返回，四个协议都不启动。
代码不补 `127.0.0.1`。

段为 nil，或 `Enabled` 不为 true，该协议不听。
JSON-RPC、MCP、WebSocket、gRPC 各用自己的地址。
业务入口都是 `tools/call` 的 name 和 arguments，
结果是 `CallToolResult`。
不为某个 Ability 另开 URL、消息类型或 RPC。

JSON-RPC 和 MCP 只有 `POST /` 承载调用，其余请求返回中性空响应。
MCP 协议版本 2026-07-28。
WebSocket 把结果写回当前连接。
gRPC 只有一个 `APIService.Call`。

四种协议进入同一条执行链：先统一处理权限，
登录凭证和 API key 分开校验，再执行方法，
返回前经过可选的 `BeforeReturn` 回调。
异步方法只受理并返回 `task_id`，执行留给后台。

| 监听 | 生成缺省 | config_example.yaml |
| --- | ---: | --- |
| JSON-RPC | 127.0.0.1:7095 | 0.0.0.0:13001 |
| MCP | 127.0.0.1:7096 | 0.0.0.0:13002 |
| WebSocket | 127.0.0.1:7098 | 0.0.0.0:13004 |
| gRPC | 127.0.0.1:7099 | 0.0.0.0:13005 |

### 调度

异步任务随 API 一起启停，由 SDK 执行。
任务受理后立即唤醒执行，不等轮询。

同时执行的上限是 CPU 数乘以 `policy_cfg.workers_scaller`，
倍率缺省按 1。长任务占着自己的名额，直到执行结束。

`policy_duration` 是兜底轮询和周期清理的间隔，
缺省 10s，写错会在加载配置时报错。
任务以主库记录为准，不在内存里假装有队列。

### 容错

进程中断时没有执行完的任务，下次启动会自动重新排队执行，
所以异步方法必须可以重复执行。
结果已经产生但没有写完的任务不会重跑。

整体超时由 `task_lifecycle_timeout_enabled` 控制，缺省关闭。
过期验证码随周期清理删除。

`task.cancel` 只允许取消本用户的排队中任务，
原子写入 `done/cancelled`；执行中、已结束或非属主均拒绝。
停机时先等在途任务 5 秒，之后通知它们取消，
未完成的下次启动继续。

## 调用方

调用方在 runtime 外面。
它们调用已经挂上的 API。
test_ui 和 frontend 各有自己的监听开关。构建标签 `gui` 引入原生窗口，`gui_cfg.enabled: false` 可关闭显示。

### test_ui

test_ui 是多协议 API 调试台。

main 只在运行模式不是 release 时调用 `LoadTestWeb`。
release 不进入这个函数，
配置里 enabled 为 true 也不会打开监听。
函数内部再用 `sync.Once` 包住。

`test_ui_cfg` 为空，或 `enabled` 不为 true，
函数直接返回。
启用时 `bind_address` 不能是空白，
port 必须在 1 到 65535。
不合法只记错误，不监听，
也不因此停掉已经启动的 API。

页面里可以选 JSON-RPC、MCP、WebSocket、gRPC，
本模板没有 REST 接口，REST 页签不显示。
选中的协议经 `POST /api/proxy` 转到对应入口，
调的是同一批已注册方法。
调试台自己不实现这些方法。

静态页来自嵌入的 `frontend/test_ui/web`。
另有 `GET /api/config` 和 `GET /docs_api`。
生成缺省地址是 `127.0.0.1:7097`。
示例文件是 `127.0.0.1:13003`。

### frontend

frontend 是标准化页面，只走一种协议。
模板页是这个调用方的壳，不在页面里改选协议。
要在页面里改选协议，用 test_ui。

debug、test、release 都会调用 `FrontendServicesStart`。
配置段缺失或 `enabled` 为 false 时跳过监听，保留嵌入资源。
这不影响原生窗口。

启用但地址为空，或 port 不在 1 到 65535：
`Validate` 返回错误，main 因此 return，
已启动的 API 和调度由 defer 停下。
生成缺省地址是 `127.0.0.1:7100`。
示例文件是 `127.0.0.1:13006`。
真正监听以被选中的配置文件为准。

文件来自 `frontend/dist` 的 embed。
只对存在的普通文件响应 GET 和 HEAD。
这里没有多协议切换，也没有业务代理。
退出时若服务已启动，Shutdown 最多等 5 秒。

### 原生窗口

main 处理完 frontend 的启动结果后，无桌面构建等待退出信号，桌面构建在主线程处理窗口事件。
窗口和系统托盘共用 fltk2go 事件循环。关窗后已启动的服务、调度和存储继续工作，可从托盘恢复窗口。
托盘不可用时，macOS 通过 Dock 恢复，其他平台保留窗口供系统最小化。
真正退出时由 main 依次关闭 frontend、停止 API 并等待在途任务、关闭数据库。
调试台随进程结束。

窗口操作留在本地。调用业务用 `xjb_api_services.Call`，鉴权和执行与走协议时相同。
详见[桌面构建与运行](desktop.md)。
