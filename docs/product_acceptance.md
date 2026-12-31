# 产品验收闭环

本文是 `project_template_go` 及其实例的产品验收规范，与 xjb_coding 项目约束 [产品验收闭环](https://github.com/0xdevelop/xjb_coding/blob/latest/skills/xjb-coding/references/product-acceptance.md) 为同一套要求。实例应遵循本文，不要另写一套互不引用的手册。根 README 只保留短说明并相对链接到本文或后续实测记录。

本规范是强制项目约束，不是可选建议。过程增强（联动补强、隔离回退、复用已有环境的试跑、本地打包验证等）只是过程证据，不是最终预期。最终预期是第 1 节闭环全部实际走通。

本文是内部操作规范，不进入对外 API 文档页（`docs` 包只 embed `api_methods.md`）。

## 1. 验收闭环（必须全部实际发生）

产品验收通过，当且仅当下列步骤都已在目标环境**实际发生**，并且根目录 `docs/` 留下对应实测文档：

1. **从 GitHub Release assets 下载**对应架构的发布包。必须使用该 Release 的资产 URL。禁止用本地 `build/`、打包目录、手工拼装的半套包或其他非 Release 产物冒充 GitHub assets 验收。
2. **用本项目官方安装脚本**部署到**脚本写明的根目录**。本模板脚本为 `example_files/install_project_template_go.sh`（实例化后文件名随项目名替换），安装根目录为 `/${APP_NAME}`（本模板即 `/project_template_go`）。禁止自行改安装前缀，禁止改装到 `~/.local/share` 或其他未由官方脚本指定的路径。
3. **systemd 服务启动**成功。单元安装到 `/etc/systemd/system`，名称与脚本声明一致（本模板为 `project_template_go.service`）。
4. **跑完全程并得到预期业务结果**。所宣称的任务、步骤、产物必须真实发生并可核对（路径、哈希、日志、查询结果等）。
5. **按官方脚本卸载**（同一安装脚本的 uninstall 选项），并核对服务已停止、单元已移除、`/${APP_NAME}` 已按脚本清理。
6. **在项目根 `docs/` 留下详细测试过程文档**；根 README 只保留短说明并使用相对链接。

缺任一步，或某步只是计划、演练稿、局部测试、复用旧环境的结果，都不能把产品验收标为通过，也不能把实现进度写成 `ACCEPTED`。编译、单元测试、协议层测试和 `AutoMigrate` 成功是不同证据，不得与本闭环互相替代。

## 2. 发版底稿

[release.yml](../.github/workflows/release.yml) 共用一份平台矩阵。实例项目调整交付范围时，同步调整 [package_release_files](../scripts/package_release.sh) 的附件清单和对应平台依赖。模板交付 Linux amd64、arm64 各自的服务和桌面包，以及 macOS 和 Windows 桌面包。完整清单共 16 件，详见[构建说明](desktop.md)。

1. 提交前运行 `./build.sh`。它先调用 `./pre_build.sh` 生成嵌入资源，核对方法文档，运行测试、静态检查和编译，再打包验包。桌面版追加 `gui`。实际业务提交先同步到 `origin/main`。
2. 获得发版授权后，在干净且已同步的 `main` 上运行一次 `./git_tag.sh`。脚本递增版本，更新接口文档和 changelog，本机构建通过后单独提交发布申请 `Prepare release vX.Y.Z_YYYY-MM-DD_HH:MM:SS_UTC`，只推 `main`。本机无需安装 gh 或创建标签。推送结果不明时先核对远端，必要时重推原提交。
3. `Prepare` 接受新标题和历史 `Release:--: vX.Y.Z_YYYY-MM-DD_HH:MM:SS_UTC`，按完整标题、版本递增和新建的同版 changelog 核验申请。同一次运行重试只复用本次提交的自动草稿。同一提交已经公开时只做回读和别名恢复。历史失败留下的裸标签保留。已发布版本的两个 latest 尚未对齐时，先恢复再发布。
4. `Build` 在每台运行器上依次预检、打包并检查 release 和 test。原名直传非公开草稿，逐件按本地 SHA-256 核对 GitHub 的 `digest`，下载比对。所有平台通过后，`Publish` 复核完整清单、主分支和上次发布状态，公开 Release 和正式版本标签。回读 GitHub Latest、附件和最高正式标签后才推进 Git 的 `latest`。三处均回读到同一版本和提交才算发布成功。随后按[清理约定](release_cleanup.md)处理历史交付和过期草稿。
5. 公开资产可下载后按第 1 节做安装与业务验收。

变更区间从远端上一次成功的 `refs/tags/latest` 到本次升版前的 `HEAD`。失败留号后再升版，提交列表和计数仅排除完整匹配新旧格式的升版标题，保留中间的修复、相似标题和正文引用。变更说明不重复本次申请标题。文件概览和明细都排除 `changelog/v*.md`，其他文件照常统计。

### 失败恢复

- 没有分配到 runner 造成的失败会自动单独重跑，并在官方与自建 runner 之间切换，见 [runner 的选择](runner.md)。真实构建失败不自动重跑：网络问题核实后可在原运行使用 **Re-run failed jobs**；需要修改代码时保留已提交的版本号，修复后发下一版。
- 有权限者可在 `main` 手动运行 `Release_Build`。缺失触发时用 `full`。诊断用 `prebuild`、`release`、`test` 或 `verify`，分别做预检、单模式打包或双模式验包，均不发布。
- 已公开且 GitHub Latest 正确，但 Git 别名落后时，用 `latest` 按已发布的标签重新下载校验并补别名。`cleanup` 仅恢复清理。缺少本流程脚本与清单的历史标签会在准备阶段停止，保留原状。两种恢复都不升版。
- 本地离线回归运行 `bash scripts/test_release.sh`、`python3 scripts/test_release_cleanup.py` 和 `python3 .github/scripts/test_requeue.py`。模拟仓库、发布接口和队列用于验证失败边界，正式验收仍需使用真实发布资产。

## 3. 测试过程文档

实测文档放在项目根 `docs/`（例如 `docs/acceptance_<date>.md`），并在根 README 用相对路径做短链。必须记录实际发生的内容，至少包括：

- 实际执行的步骤与命令；
- 实际发生的时间，并标明时区（禁止把计划时间写成发生时间）；
- Release 页面与 asset 的 URL、资产名称、校验和（若有）；
- 官方安装脚本路径、脚本写明的安装根目录、实际安装路径、systemd 单元名与启动结果；
- 任务、步进、产物等业务事实（路径、哈希、查询或日志摘录）；
- 官方卸载的命令或选项、卸载后的核对结果；
- 未覆盖项与限制（例如未做的架构、未授权的外部依赖、科学质量未验证等）。

禁止把计划写成已发生。禁止伪造业务结果。禁止在未做相应验证时，把预测或实验结果的科学质量写成已获验证。

L1 编译测试全绿、本地构建包、隔离夹具、复用已有环境的试跑，都可以作为过程证据写入文档，但必须标明范围，不能替代本闭环，也不能写成「已从 GitHub assets 完成正式安装验收」。

## 4. 提交、入口与执行纪律

- 提交作者只记录人类用户本人；禁止任何协作者信息，包括 AI / Cursor / `Co-authored-by` 及其他 agent 标识。提交后核对完整 message。禁止 force-push（含 `--force` 与 `--force-with-lease`）。已推送历史不擅自改写。
- 操作说明与实测过程写在根 `docs/`；README 只做短说明和相对链接。
- 只精确添加本任务文件；不把 `.auto_coding/` 工作区提交进 git。
- 不打印、不改写受保护配置与秘密。
- 执行者按已明确标准自行核对每一步证据，不把用户当验证者，不靠反复确认推进已明确的工作。仅在缺少用户才能提供的硬授权或凭据（例如尚未授予的发版、正式安装、部署凭据）时停止，并说明缺的是哪一项。

使用 xjb_coding 时，本闭环由该 Skill 的 `start_coding.md` 四层门禁 L4 与 §9 项目特定约定区强制引用；未在约定区填写安装路径也不能使本规范失效。
