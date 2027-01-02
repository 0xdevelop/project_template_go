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

## 2. 发版

提交前在本机运行 `./build.sh`，桌面版追加 `gui`。获得发版授权后，合并到 `main` 并执行一次 `./git_tag.sh`。它和 `./release.sh` 是同一个入口：在本机只触发 Actions 的 `Release_Build`，不改文件，之后可以关机。指定版本用 `./git_tag.sh vX.Y.Z`，不写就自动加一。需要登录过 `gh` 且有写权限，也可以在 Actions 页面手动运行。

| 步骤 | 做什么 | 失败后 |
|---|---|---|
| Pin | 定下要构建的提交和版本号 | 没有版本变化 |
| Build | 六项构建各自预检、打正式包和测试包、验包。版本号只写在流水线的临时副本里，不提交 | 没有版本变化 |
| Release | 建草稿并传完 16 个文件；`git_tag.sh` 写版本号和 changelog、提交、打标签，和 `latest` 一次推送；最后公开草稿 | 推送前失败没有版本变化，留下的草稿下次发同一版本时重建；推送后失败，重跑就接着公开 |
| RemoveOldRelease | 只保留最近两个版本 | 不影响发版结果 |

- **失败后怎么办**：临时故障在原运行点 **Re-run failed jobs**；代码有错就修好合并，再执行一次 `./git_tag.sh`，仍用同一个版本号。
- **发版期间不要往 `main` 合并**。构建开始后有新提交，最后的推送会被拒绝。这时要重新执行 `./git_tag.sh`，只重跑失败的任务没有用。
- **不要手动改 `config/config.go` 里的 `ProjectVersion`**，也不要手动新建 `changelog/v*.md`，两者都由 `git_tag.sh` 在全部构建通过后写入。
- **只演练**：在 Actions 页面勾选 `dry_run`，各平台照常预检、打包和验包，不提交、不打标签、不发布，fork 上也能用。
- 安装包里记录的提交是版本提交的前一个，两者只差版本号和 changelog。
- **最后一步，核对线上线下一致**：Release 公开后，在本机 `main` 依次执行：

  ```shell
  gh repo sync <你的账号>/project_template_go --branch main   # 直接克隆主仓的跳过这行
  git pull --ff-only
  git fetch https://github.com/0xdevelop/project_template_go.git --tags --force   # 同步 fork 不带标签，latest 也会移动
  git log -1 --format='%h %D'
  gh release view -R https://github.com/0xdevelop/project_template_go --json tagName --jq .tagName
  ```

  倒数第二行应同时列出 `main`、`origin/main`、新版本标签和 `latest`，最后一行和 `config/config.go` 里都是新版本号。

`release.sh` 负责串联，开头几行是本仓配置；`git_tag.sh` 只在全部通过后收尾；打包和验包在 `build.sh` 与 [package_release.sh](../scripts/package_release.sh)。实例项目调整交付范围时，改 [release.yml](../.github/workflows/release.yml) 的平台矩阵和 `package_assets`，附件清单见[下载安装](installation.md)。没有排到 runner 的失败会自动重跑，见 [runner 的选择](runner.md)。

修改发版脚本后执行 `python3 .github/scripts/test_release.py` 和 `python3 .github/scripts/test_requeue.py`。修改安装脚本后执行 `bash example_files/check_install_update_restore.sh`；它用假的 systemctl，升级和恢复还要在真实 systemd 上验证一次。公开资产可下载后，按第 1 节做安装与业务验收。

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
