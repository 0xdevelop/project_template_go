[← 返回 README](../README.md)

<!-- TOC -->

- [1. Auth 域定位与边界](#1-auth-域定位与边界)
- [2. 业务流转](#2-业务流转)
- [3. 方法契约](#3-方法契约)
    - [3.1. auth.verify_code.send.email](#31-authverify_codesendemail)
    - [3.2. auth.verify_code.check.email](#32-authverify_codecheckemail)
    - [3.3. auth.verify_code.send.sms](#33-authverify_codesendsms)
    - [3.4. auth.verify_code.check.sms](#34-authverify_codechecksms)
    - [3.5. auth.register](#35-authregister)
    - [3.6. auth.login.email](#36-authloginemail)
    - [3.7. auth.login.phone](#37-authloginphone)
    - [3.8. auth.logout](#38-authlogout)
    - [3.9. auth.jwt_token.check](#39-authjwt_tokencheck)
    - [3.10. auth.jwt_token.refresh](#310-authjwt_tokenrefresh)
    - [3.11. auth.api_key.issue](#311-authapi_keyissue)
    - [3.12. auth.api_key.list](#312-authapi_keylist)
    - [3.13. auth.api_key.revoke](#313-authapi_keyrevoke)
    - [3.14. auth.api_key.delete](#314-authapi_keydelete)
- [4. 数据与并发纪律](#4-数据与并发纪律)
- [5. 验收边界](#5-验收边界)
    - [5.1. auth_type=bridge（身份桥接形态）](#51-auth_typebridge身份桥接形态)
- [6. 实现进度](#6-实现进度)

<!-- /TOC -->

# 1. Auth 域定位与边界

Auth 是 **API 准入域**：实现整体位于 `api/api_auth`（不在 `ability` 树内），涵盖通信之后的权限准入——验证码、注册、登录、session/JWT、用户级 API key 与统一准入门禁；`ability` 只承载业务功能实现。文件名沿用 `ability_auth.md` 以保持链接稳定。

预期目的：提供真实可用、可失效、可审计且不泄露敏感身份信息的验证码、登录和 token 链路。Auth 负责认证编排；User 数据、密码变更和手机号绑定属于 User 域。

User 边界：绑定手机号保存在 `users.bind_phone`，未绑定为 `NULL`。Auth 通过 User 包方法取得对应用户，不直接查询 User model，也不保存或暴露 `PasswordHash`；注册和登录只调用 User 包方法。手机号绑定、解绑、修改与密码变更属于 User 域，完整边界见 [`ability_user.md`](ability_user.md)。

本地账户形态下有两条凭证，校验不共路。自有客户端继续用 `jwt_token`：验自签 JWT 和未撤销的 session。非自有客户端、跨业务程序用本服务签发的 `api_key`：`Authorization: Bearer` 里 `key_` 前缀，明文 sha256 查库、对上用户、未吊销；这不是 JWT 校验。一次调用只带一种凭证。两边都通过之后才共路，加载同一个 DB 用户再进业务 Execute；身份是 UserID。签发、吊销、删除 API key 只能走已登录 session，key 不能管理 key。已登录 session 和 API key 都可以读取自己的 key 列表。API key 不能代替 refresh token，也不能退出 session。

# 2. 业务流转

2026-11-27 用户确认：公开方法完全跳过鉴权。受保护方法中，JWT 沿原有校验访问；API key 还须注册项显式设置 `APIKeyAllowed: true`，默认 false 拒绝。许可与方法描述、实际 Execute 保存在同一个注册项，不另维护名单。它不限制 bridge 令牌；门禁关闭语义不变。

验证码状态机（按规范化 `recipient` 键控、渠道无关）：

```mermaid
stateDiagram-v2
    [*] --> 待验证 : send（生成 + 限流 + TTL）
    待验证 --> 待验证 : check 失败（扣减尝试次数）
    待验证 --> 锁定 : 尝试次数达上限
    待验证 --> 已消费 : register 等最终业务动作一次性消费
    待验证 --> 失效 : TTL 过期 / 新码覆盖
```

`check` 成功只检查、不消费，也不产生授权结果；最终业务动作仍须重新校验并一次性消费。

Session / JWT 生命周期：

```mermaid
flowchart LR
    Login["register / login.*"] --> Session["签发 session：jwt_token + refresh_token（只存哈希）"]
    Session --> Check["jwt_token.check：验自签 JWT 与未撤销 session"]
    Session --> Refresh["jwt_token.refresh：轮换 refresh token，签发新 JWT"]
    Refresh --> Session
    Session --> Logout["logout：撤销 session，原 token 即时失效"]
    Session --> Issue["auth.api_key.issue：签发 key_ 前缀的 API key（只存哈希）"]
    Issue --> KeyCheck["api_key 校验：sha256 查库、对上用户、未吊销"]
    Check --> Shared["各自通过后共路：加载同一个 DB 用户"]
    KeyCheck --> Shared
```

`api_key_id` 是签发时另生成的 UUID 行句柄，用来列表、吊销、删除和回写最近使用，不是调用方身份。`auth_type=bridge` 不走这张图，见 5.1。

# 3. 方法契约

业务错误统一复用 API 通用错误码，不增加独立错误码区间：身份认证和 token 校验失败统一 `API_PERMISSION_DENIED`，验证码或账户输入不可用统一 `API_INVALID_ARGUMENTS`，不得通过错误码或消息暴露邮箱、手机号或账户是否存在。邮件供应商、数据库或内部状态故障属于服务错误，不伪装成业务成功；可预期业务失败经统一 MCP `CallToolResult`（`isError=true` + `error_code`/`error_msg`）返回，不得使用协议错误冒充业务状态。

入参 schema 权威见 [`api_methods.md`](api_methods.md)。

## 3.1. auth.verify_code.send.email

生成邮箱验证码并无条件记录服务 INFO 日志，邮件为独立可选能力（Public 方法）。

```json
{ "email": "user@example.com" }
```

- 验证码统一存入 `VerificationCode`，以规范化后的 `recipient` 绑定接收目标；Email 和 SMS 只区分发送通道，不拆分验证码表。
- 邮件投递收口在单一函数内按 `email.provider` 配置选择供应商；开关、失败处理、响应与配置迁移见 [验证码日志与邮件操作说明](verification_delivery.md)。日志不代表邮件成功或码有效。

## 3.2. auth.verify_code.check.email

检查邮箱验证码（Public 方法）。

```json
{ "email": "user@example.com", "verify_code": "123456" }
```

- 只检查、不消费、不产生授权结果；检查失败必须扣减尝试次数，达到上限后锁定。

## 3.3. auth.verify_code.send.sms

发送短信验证码：当前明确返回 `API_METHOD_NOT_SUPPORTED`；实施时复用同一验证码状态机，只新增渠道编排与投递函数。

## 3.4. auth.verify_code.check.sms

检查短信验证码：当前明确返回 `API_METHOD_NOT_SUPPORTED`。

## 3.5. auth.register

使用邮箱验证码注册账户（Public 方法）。

```json
{
  "user_name": "demo_user",
  "email": "user@example.com",
  "password": "...",
  "verify_code": "123456"
}
```

- `user_name` 是注册必填主标识（全局唯一，规范化与校验见 [`ability_user.md`](ability_user.md)）；email 为绑定形态。
- 必须在同一个 GORM 事务中校验并**一次性消费**邮箱验证码、创建稳定用户身份；用户 ID 与用户名、邮箱、手机号无关。

## 3.6. auth.login.email

邮箱密码登录（Public 方法）。

```json
{ "login_method": "password", "email": "user@example.com", "password": "..." }
```

## 3.7. auth.login.phone

手机号登录（Public 方法）。

```json
{ "login_method": "password", "phone": "+8613800000000", "password": "..." }
```

- 只允许使用 `users.bind_phone` 中已验证的 canonical phone；与邮箱登录认证失败必须使用相同业务错误，不泄露身份是否存在。
- `login_method: "verify_code"` 形态当前明确返回 `API_METHOD_NOT_SUPPORTED`：

```json
{ "login_method": "verify_code", "phone": "+8613800000000", "verify_code": "123456" }
```

## 3.8. auth.logout

撤销当前登录状态：门禁验证凭证（`Authorization: Bearer` 或 `arguments.jwt_token`）后撤销 context 身份对应 session；业务参数为空。凭证为 API key 时无 session 可撤，返回 `API_PERMISSION_DENIED`，吊销 key 走 `auth.api_key.revoke`。

```json
{}
```

## 3.9. auth.jwt_token.check

按本次凭证分别检查：自签 JWT 走 session 校验，`key_` 走 API key 的 sha256 校验。返回用户身份 `user`（UserID）和凭证来源 `auth_source`（`session` / `api_key`）。JWT 另带 `session_expires_at`。API key 另带 `api_key_id`：签发时另生成的 UUID 行句柄，用来列表、吊销、删除和回写最近使用，不是调用方身份。业务参数为空。方法名保持 `auth.jwt_token.check`。bridge 形态身份是外部 claims，没有本地用户行，不适用本方法。

```json
{}
```

## 3.10. auth.jwt_token.refresh

轮换 refresh token 并签发新 JWT（Public 方法，不经门禁）。

```json
{ "refresh_token": "..." }
```

- refresh token 只保存哈希；轮换和 logout 必须使用数据库事务或原子更新。

## 3.11. auth.api_key.issue

签发当前用户的一把 API key（`key_` 前缀，明文只返回一次；库中仅存 sha256）。调用方在同一入口带 `Authorization: Bearer key_…`；JSON-RPC、WebSocket、gRPC 也可把这一把 key 放进兼容字段 `arguments.jwt_token`。字段名不表示 API key 走 JWT 校验。一次调用只带一种凭证。只有登录 session 可签发，API key 自身不能再签发。名称按 Unicode 字符计数，不按 UTF-8 字节数截断。

```json
{ "name": "workstation" }
```

## 3.12. auth.api_key.list

列出当前用户的 API key 记录（名称、前缀、创建 / 最近使用 / 吊销时间），不含明文与哈希。session 与 API key 调用者均可读自己的记录。

API key 记录中的 `created_at`、`last_used_at`、`revoked_at` 使用 UTC 毫秒时间戳的十进制字符串（如 `"1794542400000"`）；后两项无值时省略。签发、列表、吊销和删除返回同一种记录结构。

```json
{}
```

## 3.13. auth.api_key.revoke

吊销一把 API key，吊销后门禁立即拒绝。只有登录 session 可吊销，且只能吊销自己的 key。

```json
{ "api_key_id": "6c74e413-e081-4a71-b5f9-906f84b5c54d" }
```

## 3.14. auth.api_key.delete

删除一把已吊销的 API key（GORM 逻辑删除）。未吊销的拒绝删除。只有登录 session 可删自己的 key。

```json
{ "api_key_id": "6c74e413-e081-4a71-b5f9-906f84b5c54d" }
```

# 4. 数据与并发纪律

- 验证码不得明文落库或进入响应；按用户明确要求，每次真实生成均记录服务 INFO 日志（所有运行模式，无开关，与可选邮件独立）。日志须受限访问，不能证明码有效或邮件成功；TTL、尝试预算、冷却、小时上限和一次性消费不变，详见 [操作说明](verification_delivery.md)。
- JWT 必须固定签名算法、issuer、audience、有效期和 token 类型。
- 统一准入门禁：非 Public 方法在门禁启用时 Execute 前经 `AuthenticateRequest` 鉴权，入口按 `auth_cfg.auth_type` 分发（缺省 `jwt`，`bridge` 见 5.1；非法值 fail-closed）。`auth_type` 一次只开一种。`jwt` 形态校验不共路：`key_` 走 API key（明文 sha256 查库、对上用户、未吊销），其余走自签 JWT 和未撤销 session。两边都通过之后才共路，加载同一个 DB 用户再进 Execute；用户不存在则拒绝。身份是 UserID。一次调用只带一种凭证。
- 凭证携带：HTTP 使用 `Authorization: Bearer <凭证>`，gRPC 使用 `authorization` metadata，WebSocket 支持握手头；JSON-RPC、WebSocket、gRPC 同时保留兼容字段 `arguments.jwt_token`，非空时优先于头。每次调用只带一种凭证，也只选一个携带位置。浏览器原生 WebSocket 无法设置 Authorization 头，使用兼容字段。MCP 使用标准 HTTP 头，对外 schema 不含 `jwt_token`。
- 身份传递：无论门禁开关状态，非 Public 方法的 `jwt_token` 都在 Execute 或异步受理前移除。业务用 `AuthenticatedUser(ctx)` 读取本地用户（API key 的 session 为 nil）。`AuthenticatedCaller(ctx)` 读出的身份是 UserID，并带凭证来源；`APIKeyID` 只在来源为 `api_key` 时带出 key 行句柄，不是调用方身份。缺少对应身份则返回权限错误。非 Public 方法的兼容字段由注册表恒定注入为可选项，业务不得重复声明。
- API key 的 `last_used_at` 在用户存在后更新；数据库条件保证同一把 key 每分钟至多写入一次，并发旧读取不能覆盖更新的使用时间。查询或更新时间写入失败时拒绝本次调用，不伪造认证成功。
- 门禁开关 `auth_cfg.enabled`：缺省启用（段/键缺席均按启用处理，fail-closed 取向）；显式 `enabled: false` 时门禁放行且**不提供身份**——依赖 `AuthenticatedUser(ctx)` 的方法照常返回权限错误（不造匿名/系统假身份），适用无用户体系的部署形态。
- Auth 配置校验纪律同样覆盖 `auth_cfg.auth_type`（支持 `jwt` / `bridge`，非法值 warning + 全部受保护方法拒绝）。
- `storage` 包是唯一存储入口。查询和写入使用 `GormDB(ctx)`，多步写操作使用 `Transaction`；表结构以 Go model 为事实源经 `GormAutoMigrate` 同步，不得经另一连接池、原始 DDL、数据库 CLI 或外部脚本修改。
- 多关系库并存时，Auth/User 经 `GormDB(ctx)` 使用 `storage_cfg.primary` 指定的主库；程序固定存储与 Ability 独立实例的边界见 [存储说明](storage.md)。
- 邮件通道供应商由 auth 配置 `email.provider` 选择，当前仅支持 `resend`（Resend 官方 Go SDK）；配置进入 `config.FileConfig` 的 YAML/JSON/TOML 体系。
- `email.enabled=false` 明确关闭邮件；邮件必填配置未齐全时仅日志提示，不阻断启动或验证码日志与消费流程，也不调用供应商。完整旧块未写开关保留发送意图；非法已填字段及已配置邮件的最终调用失败仍明确拒绝。新通用冷却键及兼容规则见 [操作说明](verification_delivery.md)。
- Auth 配置校验失败输出字段级 warning 日志（指向 `auth_cfg.xxx.yyy` 完整键路径，敏感字段只报名不报值）。
- API key、密码和 token 不得写日志、落入错误响应或以明文保存。验证码仅允许上述用户授权的服务 INFO 日志，不进入响应或明文数据库。

# 5. 验收边界

真实验收必须分别证明：

- 无邮件、邮件成功/失败均真实生码并记 INFO；关闭邮件响应 `sent=false`，供应商调用成功才为 `sent=true`；失败码不可消费。真实供应商收件验收需另行授权，不能用模拟供应商结果代替。
- 邮箱验证码检查不会消费，最终注册会一次性消费。
- 注册创建 User。
- 邮箱密码登录成功。
- 已验证手机号密码登录成功。
- JWT check、refresh rotation 和 logout 失效真实可用。
- API key 经 Bearer 头可用；吊销、删除或所属用户不存在时拒绝，且不能签发/吊销/删除 key 或退出 session。
- Public 方法忽略凭证和 APIKeyAllowed；JWT 可调用 APIKeyAllowed 为 false 或 true 的受保护方法；API key 仅能调用显式允许的方法，未允许的异步方法不得写入任务记录。
- 并发 API key 调用不重复回写使用时间；中文名称边界与时间字段格式符合方法契约。
- SMS 相关调用和手机号验证码登录返回 `API_METHOD_NOT_SUPPORTED`。
- 四种协议的业务失败均使用正常协议状态和相同业务返回值。

## 5.1. auth_type=bridge（身份桥接形态）

`auth_cfg.auth_type: bridge` 时本服务不签发令牌：令牌由外部 IdP 签发，本服务用 IdP
公钥本地验签（`api/api_auth/api_auth_bridge`），并在本地管理这批外部令牌。这条路不接受本地 `api_key`，`key_` 不是凭证，也没有拿外部系统的 api key 在本地当凭证的入口。`auth_type` 一次只开一种：`jwt` 走本地账户的两条凭证，`bridge` 只走本条。

- 配置 `auth_cfg.bridge.*`：`issuer`（IdP 标识）、`allowed_algs`（缺省 `[ES256]`，
  禁 `none` 与空串）、`public_key_path`（PKIX PEM，P-256，必填）、`leeway_seconds`
  （缺省 60）、`revocation_enabled`（缺省 true）、`revocation_max_ttl_seconds`
  （缺省 86400，应 >= IdP access token 最长寿命）。
- 门禁分支：`AuthenticateRequest` → `authenticateRequestWithBridge`——验
  Bearer 头或兼容字段中的外部令牌 → 查本地吊销 → claims 下传 context；业务用
  `AuthenticatedBridgePrincipal(ctx)` 读身份。
- 吊销判定：令牌 `iat` < 用户登出时刻 → 拒；`iat` 缺席且有登出记录 → 拒；
  查询失败 fail-closed 拒。登出方法在转发 IdP 成功后调
  `api_auth_bridge.RevokeUserTokens(ctx, userID, retain)`。
- 自签发域（login/register/verify_code/session 和 API key）在 bridge 形态下不适用；
  实例应将取令牌入口交给 IdP（直连或聚合转发），本地只保留需要吊销钩子的登出包装。

# 6. 实现进度

状态按 `TODO → IN_PROGRESS → DONE → ACCEPTED` 流转；发生争议时进入 `DISPUTED`，对齐后回到 `IN_PROGRESS`。只有 `ACCEPTED` 可以打勾。

本文档随模板携带：实现代码已随模板就位（DONE），真实验收须在实例化项目内按各自环境完成后方可 ACCEPTED。

- [ ] 🟡 DONE — Auth 配置、验证码哈希、JWT 基础实现已存在；密码哈希由 User 域持有。
- [ ] 🟡 DONE — verify_code 域包收口完成：`api_auth_verify_code` 持有 email/SMS 四方法，email provider 由 `email.provider` 配置选择（`EmailConfig` 含 `product_name` 品牌配置），配置校验失败有字段级 warning 日志。
- [ ] 🟡 DONE — 准入域整体上移：auth 六子包迁至 `api/api_auth`；APIExecuter 统一准入门禁（非 Public 方法 Execute 前验 `arguments.jwt_token`，身份经 context 下传）；业务方法删除自行鉴权样板；wire 与 `api_methods.md` 零变化。
- [ ] 🟡 DONE — 门禁参数收口：门禁验证后 `jwt_token` 即从 arguments 移除，业务层零感知；`jwt_token` 入参 schema 由方法注册表按非 Public 自动注入（业务注册声明即启动 panic）；业务包与 Async 落库不再出现 token；wire 与 `api_methods.md` 零变化。
- [ ] 🟡 DONE — Auth method 描述和实际 Execute 函数已统一注册。
- [ ] 🟡 DONE — 邮箱验证码 `send/check` 和注册消费语义已实现。
- [ ] 🟡 DONE — `auth.login.email`、`auth.login.phone` 登录语义已实现（login.phone 待手机号绑定实现后验收）。
- [ ] 🟡 DONE — `auth.jwt_token.check/refresh` 与 `auth.logout` 已接入。
- [ ] 🟡 DONE — 用户级 API key：`auth.api_key.issue/list/revoke/delete`；门禁对 `Authorization: Bearer` 与 `arguments.jwt_token` 按 `key_` 前缀分流，库中只存 sha256，吊销或删除后立即拒绝。
- [ ] 🟡 DONE — API key 逐方法授权：注册项 APIKeyAllowed、统一执行入口拒绝分支、测试台标签与分类、生成方法文档已联动；真实部署验收单独记录。
- [ ] 🟡 DONE — JWT 与 API key 校验分开，通过后才共用用户查询和身份写入。身份是 UserID；`api_key_id` 是行句柄，不是调用方身份。API key 使用时间条件更新、Unicode 名称计数和 UTC 毫秒字符串已实现，真实 App 联调单独验收。
- [ ] 🟡 DONE — Auth 业务失败已复用 API 通用错误码，并完成四协议 `CallToolResult` 验证。
- [ ] 🟡 DONE — 可选绑定手机号字段为 `users.bind_phone`。
- [ ] 🟡 DONE — 使用有效 Resend 配置完成真实邮箱主流程验收。
- [ ] ⬜ TODO — 使用真实已验证手机号完成密码登录验收。
