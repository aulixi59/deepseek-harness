# AGENTS.local.md

本工作副本（`d:\code\deepseek-harness`）的本地叠加指令，追踪 `github.com/deepseek-ai/deepseek-harness` 的 `master`。
它不属于上游，上游合并不会触碰它，因此可以承载"只对这份工作副本成立"的内容。
`dsh` 的 agent-instructions 插件默认把 `AGENTS.local.md` 作为附加候选文件，与根目录 `AGENTS.md` 叠加生效。
通用工程规则仍以 `AGENTS.md`、`packages/AGENTS.md`、`docs/AGENTS.md` 为准，本文件不重复它们。

## 本工作副本的定制清单

定制优先落在上游不存在的新路径（新目录、新文件），它们永远不会与上游冲突。
必须改动上游拥有的文件时，把改动限制在可预测的位置（章节末尾追加），并在下表登记；合并后逐条核对这张表，它是判断"少了哪些功能"的唯一依据。

| 定制 | 载体 | 上游拥有 | 合并后需确认 |
|---|---|---|---|
| 启动方式与凭据说明（双语） | `README.md`、`README.zh.md`、`README.i18n.yaml` | 是 | 三个小节仍在（其他启动方式、凭据），且 `README.i18n.yaml` 中仍有 `/deepseek-harness/run/other-launch-modes` 与 `/deepseek-harness/run/credentials` 条目 |
| 直接安装插件指南（双语，新文件） | `docs/user/guide/installing-plugins.md`、`.zh.md`、`.i18n.yaml` | 否 | 三个文件仍存在；`plugin-market.md`/`.zh.md` 的「延伸阅读」中仍有指向它的链接 |
| Harness 主目录与数据存储指南（双语，新文件） | `docs/user/guide/harness-home.md`、`.zh.md`、`.i18n.yaml` | 否 | 三个文件仍存在；`docs/user/guide/index.md`/`.zh.md` 的「继续使用」中仍有指向它的链接 |
| 用户指南入口与插件索引的交叉链接（双语） | `docs/user/guide/index.md`、`.zh.md`、`.i18n.yaml`；`docs/user/guide/plugin-market.md`、`.zh.md`、`.i18n.yaml` | 是 | 「继续使用」/「延伸阅读」中新增的链接条目仍在 |
| 运行时配置文件指南（双语，新文件） | `docs/user/guide/configuration-files.md`、`.zh.md`、`.i18n.yaml` | 否 | 三个文件仍存在；`docs/user/guide/index.md`/`.zh.md` 的「继续使用」中仍有指向它的链接 |
| 一键启动/停止 Web 服务（局域网共享，新文件） | `start-web.ps1`、`stop-web.ps1`（新文件）；`.gitignore`（新增一行 `.dsh-serve/`） | 部分是 | 两个脚本仍存在且能启动/停止服务；`.gitignore` 中仍有 `.dsh-serve/` 一行；`start-web.ps1` 仍从 `package.json` 读取 pnpm 版本并经 `npm exec` 调用（不改全局 pnpm），install/build 输出仍写入 `.dsh-serve\pnpm-install.log`、`.dsh-serve\pnpm-build.log` |
| Gitee 镜像远端与双推（新配置） | `git remote` 配置（`.git/config`，不入版本控制，合并不会触碰） | 否 | `git remote -v` 中仍有 `origin`、`upstream`、`gitee`；`git config --get-all remote.origin.pushurl` 返回 GitHub fork 与 Gitee 两条 |
| 本地定制与多远端推送 skill（新目录） | `.agents/skills/dsh-local-customizations-and-remotes/SKILL.md` | 否 | 该文件仍存在，且 `AGENTS.local.md` 中「远端布局」表与 runbook 步骤仍与 `git remote -v` 的实际结果一致 |

新增定制时按同样格式追加一行；删除定制时同步删掉对应行。

## 上游同步 runbook

三个远端的分工：

| 远端 | 地址 | 用途 |
|---|---|---|
| `origin` | `https://github.com/aulixi59/deepseek-harness.git` | 自己的 GitHub fork；默认推送目标，`master` 跟踪它 |
| `upstream` | `https://github.com/deepseek-ai/deepseek-harness.git` | 官方仓库；只用于同步上游 |
| `gitee` | `https://gitee.com/aulixi/deepseek-harness.git` | Gitee 镜像 |

`origin` 配了两条 pushurl（GitHub fork 与 Gitee），因此 `git push` 一次推送到两处；`git push gitee master` 只推 Gitee，`git push origin master` 推两处。同步上游一律针对 `upstream/master`，不要用 `origin/master`——`origin` 是 fork，不含官方新提交。

一键入口：`scripts\upstream-sync\sync-upstream.bat`，默认 `/check` 只预演不改工作区；检测到 `upstream` 存在时自动选它作为上游，无需额外参数。等价的手工步骤：

1. 看方向：`git log --oneline HEAD..upstream/master` 是本副本尚未合入的上游提交，为空说明已同步；`git log --oneline upstream/master..HEAD` 是本副本独有的提交。
2. 预演冲突：`git merge-tree --write-tree --name-only upstream/master HEAD`。退出码非 0 表示会冲突；该命令不修改工作区、索引与 HEAD，可反复执行。
3. 先备份：`git bundle create ..\dsh-backup-<时间戳>.bundle --all` 做整仓离线快照，再 `git branch backup/pre-upstream-<时间戳>` 留一个仓库内分支。两者都要做，bundle 会被误删，分支会被误 reset。
4. 合并：`git merge upstream/master`；`pnpm-lock.yaml` 变化后跑 `pnpm install`，再跑 `pnpm run build`。
5. 核对：按上面的定制清单逐条确认，再跑一遍第 2 步，输出应为空。

### 冲突时用结构性证据，不要凭印象

- `git diff --diff-filter=A upstream/master...HEAD --name-only`：只有本副本有、上游根本没有的文件。
- `git diff -M upstream/master...HEAD --stat`：本副本改动过的上游文件，也是冲突高危区。
- 被覆盖的定制要按清单重新实现，而不是把旧文本粘回去：上游可能已经重写了同一段。

## 与 AGENTS.md 的关系

根目录 `AGENTS.md` 由上游拥有，本文件不在其中加指针：那会让上游文件产生本可避免的冲突，并撑破 `scripts/doc-budgets.manifest.json` 给 `AGENTS.md` 设的 2080 词上限。
需要让本地助手自动读到本文件时，在对话中直接点名 `AGENTS.local.md` 即可。
