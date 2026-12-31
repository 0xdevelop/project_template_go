# 项目协作约定

完整项目契约以 `AGENTS.md` 为准。

## 新会话对齐（本文件是唯一自动加载入口，其余文档必须显式读）

动手前按改动域先读完对应文档，再动代码：

- 任何改动：`AGENTS.md`（全量强制规则）。
- 新增或修改业务方法：`docs/extend_api.md` 和 `ability/ability_example_test.go`。
- 数据库：`docs/storage.md`。
- 架构总览与模版使用方式：`README.md`。
- 发版、官方安装/卸载与产品验收闭环：`docs/product_acceptance.md`。

## 会话必守硬边界（摘要，全文以 `AGENTS.md` 为准）

- 协议、鉴权、账户、API key、异步任务和存储都由 xjbBox SDK 提供。需要改底层时改 xjbBox，不在本仓复制或绕开。
- 新增业务方法只改 `ability`：子包提供 `APIMethods()`，直属父包加一行汇总。用 `PublicMethod`、`LoginMethod`、`APIKeyMethod` 明确谁能调用。
- 对所有方法统一做的事用 `BeforeReturn` 回调，不加包装层或第二套执行器。
- 业务方法用 `xjb_api_services.Caller(ctx)` 取身份，不自行鉴权；数据库用 `xjb_storage.Instance().DB(ctx)`，业务表加进 `ability.Models()`。
- 开发侧信息不暴露给成品使用者：方法说明不写内部实现，教学代码只放测试文件。
- **禁止自造流程与工具程序**：不建独立小工具 main 包 / 测试程序包，工具代码不进服务二进制、不塞进既有功能包；生成类工具只有一种形态——根目录 `gen_*.sh` + `//go:build ignore` 单文件。不堆无验收价值的 `*_test.go`。动任何既有包前先确认其定位。
- API 文档链：`docs/api_methods.md` 由 `gen_api_docs.sh` 从 SDK 内置方法和 `ability` 的方法生成（功能域编号分组，正文不带 TOC；域树形分类目录在 `/docs_api` 渲染页左侧，实现在 `web/src/docs_api.ts`），禁止手改。对外只有 `GET /docs_api` 单渲染页（内容由 `test_ui` 服务端注入，页面源码 `frontend/test_ui/web/src/docs_api.*`，无原始文件路由）；其他内部文档不对外、不 embed。

## 本地运行事实

- `config_example.yaml` 的端口：JSON-RPC `13001`、MCP `13002`、test_ui `13003`、WebSocket `13004`、gRPC `13005`。本地调试用的 `config_local.yaml` 依次是 `7095`、`7096`、`7099`、`7097`、`7098`。
- 本地起服务用 `go run`（Debug 模式读 `./example_files/config_local.yaml`）；改码重测前按端口精确 kill 旧进程再重启。
- 会话临时文件一律放项目根 `tmp/`（允许整体删除，不得承载续做状态）。

## 代码注释

方法注释只需简要说明方法本身做什么，不重复实现步骤、参数细节或架构背景。
