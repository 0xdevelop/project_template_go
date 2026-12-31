[← 返回 README](../README.md)

# 发版使用的 runner

## runner 的选择

优先用 GitHub 官方 runner。官方 15 分钟没有分配到机器时任务会失败，`requeue.yml` 只重跑没排到的那几个任务，已通过的不重跑，后续步骤在同一次运行里继续。

| 次数 | Mac 任务使用 |
|---|---|
| 第 1、3、5、7 次 | 官方 runner |
| 第 2、4、6、8 次 | 组织自建 runner，2 分钟没有接单就取消并换回官方 |

- 只处理没有排到 runner 的失败。测试没通过、被人取消的运行不会重跑。
- 自建 runner 只在 main 的发版流程里使用，PR 不会触发。
- 重跑仍构建原来的提交。`main` 已有新提交时，最后的推送会被拒绝，需要重新发版。
- fork 上只能演练，不会发版。
- 尝试 8 次仍排不到时报错，需要手动重跑。手动重跑也按上表选择机器。
- 其他平台有了自建 runner 后，在 `release.yml` 矩阵对应的一行加 `selfHosted` 标签即可；没有自建 runner 的项目删掉 `selfHosted`。

## 自建 runner 的条件

- 标签为 `self-hosted`、`macOS`、`ARM64`，装好 Xcode 命令行工具和 Homebrew。缺少 `create-dmg` 时流水线会自动安装。
- 组织设置里，runner 组要允许本仓库使用；公开仓库还要勾选允许公开仓库。没有放行时 runner 显示在线，但不会接单。

修改重跑逻辑后执行 `python3 .github/scripts/test_requeue.py`。
