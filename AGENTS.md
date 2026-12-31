# project_template_go 项目契约

以下规则适用于本仓库及由本模版实例化的项目的后续所有任务。

## API 与 Ability 边界

- 2026-12-30 用户定：xjbBox 是 SDK 级别的工具库，本仓是引用它的模版项目，负责教会其他项目怎么扩展自己的方法。协议、鉴权、账户、API key、异步任务和存储都由 xjbBox 提供，本仓不再保留第二份实现。
- 新增业务方法只改 `ability`：在业务子包的 `APIMethods()` 登记，由直属父包用 `slices.Concat` 汇总。做法见 [`docs/extend_api.md`](docs/extend_api.md)。`api/api.go` 只负责把配置和方法交给 SDK，不写业务。
- 包、文件和结构体按父子路径命名，父包带子包，上层不越级装配叶子包。不用隐藏 `init()`、反向注册或反射扫描。
- 每个方法必须选定一种准入方式：`PublicMethod` 无需鉴权，`LoginMethod` 需要登录，`APIKeyMethod` 登录或 API key 都可以。不另建方法名单。
- 对所有方法统一做的事写在 `BeforeReturn` 回调，不在每个方法外面再包一层，也不引入第二套执行器或返回分发器。
- 四种协议只是外壳，请求固定为 `tools/call → name → arguments`，结果固定为 MCP `CallToolResult`。不为具体业务增加 URL、WebSocket 消息类型或 gRPC RPC。
- 需要改协议、鉴权或任务引擎时改 xjbBox，不在本仓绕开或复制。
- 开发侧信息不得暴露给成品使用者：方法说明不写内部实现，业务失败用 `XJBAPIError`，其他原因只进日志；调试台只在非 release 模式启动。教学代码写在 `ability/ability_example_test.go`，不注册成真实接口。

## 文档与临时目录

- 业务域需要文档时使用对应的 `docs/ability_xxx.md` 维护功能概览、业务流程、预期目的和实现进度，README 只保留入口链接，不重复维护细节。
- Ability 文档统一模板（`<!-- TOC -->` 索引 + 编号 H1/H2，无独立大标题）：`1. <域> 域定位与边界 → 2. 业务流转（mermaid 调用/状态图）→ 3. 方法契约（每方法 `## 3.N.`：一句语义 + JSON 传参举例 + 实现要求要点）→ 4. 数据与并发纪律 → 5. 验收边界 → 6. 实现进度`；无流转或无对外方法的域可省对应节并顺延编号。入参 schema 权威只在 `api_methods.md`（编号分组由 `gen_api_docs.go` 生成、正文不带 TOC 块，禁手改；功能域树形分类目录由 `/docs_api` 渲染页左侧承担，实现在 `web/src/docs_api.ts` 的 buildToc：H1 域为可折叠父节点、H2 方法为子节点），ability 文档不重复 schema。
- 实现进度统一使用 Markdown checklist 和状态标识：`[ ] ⬜ TODO` 未开始、`[ ] 🔄 IN_PROGRESS` 推进中、`[ ] 🟡 DONE` 实现完成未验收、`[x] ✅ ACCEPTED` 验收通过终态、`[ ] ❓ DISPUTED` 有争议需对齐。只有 `ACCEPTED` 可以打勾；不得把计划、编译、局部测试或仅完成代码提前标记为验收通过。
- 方法清单文档 `docs/api_methods.md` 由根目录 `gen_api_docs.sh` 从 SDK 内置方法和 `ability` 的方法生成，禁止手改；新增方法后重新执行生成，发版由 `git_tag.sh` 自动调用。对外只暴露单个渲染页 `GET /docs_api`（`api_methods.md` 内容由服务端注入页面，无任何原始文件路由，页面源码为 `frontend/test_ui/web/src/docs_api.*`）；其他内部文档一律不对外、不 embed。
- `docs/` 文档需要网页呈现时统一走既定模式：文档本体留在 `docs/` 作唯一事实源，对外文档经 `docs` 包 `//go:embed` 随二进制发布；test_ui 现有 mux 挂单页路由，文档内容由服务端注入页面（dev 优先读磁盘、离仓回落 embed），不设任何原始文件路由。失败路径与未匹配路径统一返回中性空响应，不输出任何提示。不新增 HTTP 服务、不复制文档、不引入 Python 或额外构建步骤。
- 项目根目录 `tmp/` 只存放可再生成的缓存、中间产物和临时探针，允许随时整体删除。正式源码、配置事实和续做所需状态不得依赖 `tmp/` 中的内容。

## 鉴权

- `auth_cfg.auth_type` 一次只开一种。`jwt` 使用本地账户，自有客户端带登录后的 JWT，第三方程序带本服务签发的 API key；`bridge` 校验外部 IdP 签发的令牌，身份是令牌内容，没有本地用户，也不接受本地 API key。
- 2026-11-27 用户认可：「Public == true 不鉴权。不读 JWT，也不读 APIKeyAllowed」「Public == false（默认）自有程序：JWT，受保护方法都能走。第三方：APIKeyAllowed == true 才允许 api_key；默认 false 拒绝。」现在对应三个登记函数：`PublicMethod`、`LoginMethod`、`APIKeyMethod`。
- 签发、吊销、删除 API key 只能由已登录用户操作，key 不能管理 key。库里只存哈希，明文只返回一次。
- 业务方法用 `xjb_api_services.Caller(ctx)` 取身份，不自行鉴权。
- API key 前缀是 `config.APIKeyPrefix`，由 `new_project.sh` 写入，发布后不要改。
- 监听地址必填，缺失或端口非法时启动失败，代码不兜底。生成的缺省配置只监听本机，对外部署由运维改成 `0.0.0.0`。
- 邮件是可选能力。2026-11-27 用户原话：「邮件未配置就 日志中拿 验证码」「未配置 日志中 提示一下即可」。细节见 [`docs/verification_delivery.md`](docs/verification_delivery.md)。
- 密码、session、令牌不得明文落库或写日志。认证失败不得泄露账户是否存在。

## 存储

- 程序固定存储由 `xjb_storage.Instance()` 管理，`main.go` 打开和关闭，业务用 `DB(ctx)`。连接参数写在 `mysql_cfg`、`sqlite_cfg`、`postgresql_cfg`、`redis_cfg`，是全项目共用的独立配置，启动时传给存储。换库只改 `storage_cfg.primary`，见 [`docs/storage.md`](docs/storage.md)。
- 2026-11-03 用户定：不再多选一，多个引擎可以同时打开，用 `primary` 指定唯一主库。
- 2026-11-03 用户明确边界：「storage 是程序本身用的，ability 动态处理的那是基于 gtbox_xxx 新建的实体去实例化处理的」「像 gtbo_log 一样默认有全局，也能支持独立创建」。动态处理外部数据源时另建独立实例并自行关闭。
- 业务表的 Go model 是唯一事实源，加进 `ability.Models()` 后启动时自动建表。账户、API key 和任务表由 SDK 管理，业务不直接读写。
- 业务表统一嵌入 `gorm.Model`，其 `ID` 只作行主键，不出业务接口。业务标识用带归属的名字（如 `OrderID`），需要 UUID 时直接用 `uuid.NewString()`，不另包一层。索引、NULL 和字段约束用 GORM tag 声明。
- 2026-12-31 用户要求：「xjb_storage 一定得支持 一个程序内创建多个实例的方式。避免功能域冲突」。功能域需要隔离时用 `xjb_storage.New` 建自己的实例，启动时建、退出时关。连同一个库的实例自动共用连接池。一个程序用一个 Redis `prefix`。不直接调用 `gorm.Open`。
- 不手写 DDL，不用外部脚本或另一套迁移框架。`AutoMigrate` 无法安全完成的破坏性变更必须先确认。
- 多步写操作放进同一个事务，事务内只用事务句柄，不跨 goroutine 共享。
- 数据库不可用时返回明确错误，不得把未连接的环境描述成真实数据库验证通过。

## 异步任务

- 耗时方法登记时加 `.RunAsync()`，调用立即返回 `task_id`，由 SDK 在后台执行，用 `task.get` 查询。不得用请求 goroutine 或内存 channel 冒充可恢复任务。
- 异步方法必须幂等或自行查重，进程中断后会重跑。远程任务必须持久化远程编号或幂等键。
- 参数和结果明文入库，不得包含密码、令牌等敏感值。
- 并发、超时和重跑次数由 `policy_cfg` 控制。超时和次数限制都用显式开关，关闭时忽略对应数值，不暗含默认期限。
- 多个实例共用一个库时，只能有一个实例执行任务，其余设 `policy_cfg.dispatch_enabled: false`。

## 工具与测试纪律

- 不得自造独立小工具 main 包、演示/测试程序包；工具类代码不得另起 main 包编进服务二进制。`custom_cmd` 仅允许 `version` / `update` / `rollback` 这类一次性命令（处理完退出，不拉起服务）。
- 生成类工具统一形态：根目录 `gen_*.sh` 脚本 + `//go:build ignore` 单文件生成器（build-tag 隔离，不属于任何包、不进任何构建），只由脚本 `go run` 调用。
- 不得堆积无验收价值的 `*_test.go`。新增测试必须对应真实验收路径（协议行为、关键失败路径），不为覆盖率或演示而写。

## 验收

- 协议层测试、单元测试、编译和 `AutoMigrate` 成功是不同证据，不得互相替代。
- 业务失败必须通过统一 `CallToolResult` 返回（HTTP 200 + `isError=true`）；请求外壳损坏、协议不匹配或服务内部故障才使用协议错误。
- 所有缓存和中间文件放在项目 `tmp/`，且删除 `tmp/` 不得影响后续重新构建或续做；启动的进程必须关闭并复查无残留。
- 产品发版后的安装验收必须走完整闭环，正文见 [`docs/product_acceptance.md`](docs/product_acceptance.md)：GitHub Release assets 下载 → 官方安装脚本部署到脚本指定目录（本模板为 `/${APP_NAME}`）→ systemd 服务启动 → 跑完全程并得到预期业务结果 → 按官方脚本卸载 → 在根 `docs/` 留下实测过程文档，README 只保留短链。禁止用本地打包目录或手工半套包冒充 GitHub assets，禁止自行改安装前缀或装到 `~/.local/share`。
- 提交前在代码所在机器运行 `./build.sh`，由它调用 `./pre_build.sh` 做本机预检。在与远端同步的干净 `main` 上用无参 `./git_tag.sh` 升版，只推 `main`。Actions 按 `Prepare` → `Build` → `Publish` → `RemoveOldRelease` 执行。同一提交每个平台只分配一次运行器，先预检，再分模式打包验包。草稿中所有产物按原名回读并核对 SHA-256 后才公开 Release 和版本标签，复核后再更新 `latest`。失败保留版本号，修复后发下一版。发版成功后仍需完成产品验收。
- 测试文档只记录实际发生的步骤、命令、时间（标明时区）、asset/release URL、安装路径、单元、任务与产物事实、卸载结果和未覆盖项。禁止把计划写成已发生，禁止伪造业务结果或科学质量。
- 提交不得出现协作者（包括 AI / Cursor）；禁止 force-push。执行者按已明确标准自行核对证据，不把用户当验证者；仅在缺少用户才能提供的硬授权或凭据时停止。
