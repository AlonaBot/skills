# 从本地工程到可维护版本

## 建立 Git 工作流

先检查 `git --version`、`git rev-parse --show-toplevel`、`git status -sb`、`git remote -v` 和仓库贡献指南。命令按实际环境执行，远端地址中的凭据不得写入交付记录。没有 Git 时继续本地开发与打包。新目录先判断是否已被父仓库管理。若用户要使用 Git 且工程独立、尚未建库，执行 `git init -b main`，先检查 `.gitignore` 覆盖数据、构建产物和本地密钥。初始提交取得授权后再做。模板快照排除原 `.git`，从模板新建的仓库保留自己的历史。

有历史时从最新目标分支开分支，例如 `git switch -c feat/feed-filter main`。已有任务分支就继续使用。Fork 先核对上游；远端不可用时说清本地基线。遵循仓库的 worktree 要求。按路径暂存，检查 `git diff --cached` 和 `git diff --cached --check`，不夹带他人修改、真实配置和测试数据。

## 一次提交说明一个完整变化

默认沿用 [AlonaBot 贡献约定](https://github.com/AlonaBot/AlonaBot/blob/main/CONTRIBUTING.zh-CN.md)，分支用 `fix/duplicate-delivery`、`feat/feed-filter`、`docs/setup`。提交、PR 标题与最终 squash 标题采用 Conventional Commits，scope 表示实际模块。反例 `fix: update code` 隐藏了用户影响。推荐 `fix(delivery): 重启后跳过已确认的文章`。相关实现、声明、翻译、测试和使用说明一起交付。

```text
feat(config)!: 将订阅源改为对象列表

BREAKING CHANGE: 旧版 feeds 字符串列表需迁移为对象列表，每个地址写入 url 字段。
```

破坏性变更在提交、PR 兼容性段落和 squash 正文各保留独立的 `BREAKING CHANGE:` 行。按目标仓库模板填写原因、原行为与新行为、验证命令和观察、兼容性及恢复方式。将已知未解决问题和潜在风险分开。只有合并后应关闭的问题才用 `Closes #编号`。获准推送后核对远端及目标分支，开 PR 后跟踪当前 head 的 CI，修复失败再核对。合并与发版按授权执行。

## 判读 CI 与发布结果

从目标仓的 `.github/workflows/` 确认事件、路径和必需检查。PR 核对当前 head 的实际步骤，跳过项记为未运行。并发、跨平台或加载风险缺少证据时，按仓库支持的手动工作流或本地命令补验。共享 Action 的行为按工作流固定的 Core 提交核对。

发版前核对标签对应的提交和归档。Core 与官方组件在质量检查、归档验证及草稿就绪后等待指定维护者本人审批，Core 还需双架构镜像验证。个人插件按目标仓的自动发布流程核对附件。分别记录待审批、已公开和实际安装运行结果。

## 从变更到发布说明

新工程保留 `CHANGELOG.md` 的 `Unreleased`。已有工程沿用文件语言和历史。按 [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) 选 `Added`、`Changed`、`Deprecated`、`Removed`、`Fixed`、`Security`，省略空分类。例：三次提交分别修改游标、重启逻辑和回归测试，合并成一条用户可读的修复。

```markdown
## [Unreleased]

### Fixed

- 修复重启后重复推送已确认文章的问题。
```

内部重命名通常无需记录。仍可用但计划废弃的命令放 Deprecated，真正移除后放 Removed，给出替代命令和迁移办法。安全条目只写允许公开的影响和修复。按项目版本规则与实际兼容性选择版本，核对发布日期。将本次内容移到 `## [1.2.3] - YYYY-MM-DD`（替换日期），顶部继续保留 Unreleased，历史倒序。若维护比较链接，版本链接从上一标签比较到本标签，未发布链接从本标签比较到开发分支。不要把计划中的版本或日期写成已发布记录。

## 发布后的维护

先用旧版配置和持久化数据的副本演练升级，保留可恢复的备份。回退程序前确认旧版能读取新数据。修复线上问题时记录版本、最小输入、预期、实际表现和脱敏日志。先重现再修复，按风险补回归测试，更新未发布记录。SDK 升级单独核对兼容说明、工具链、CLI、组件声明与调用方，避免在修业务问题时暗中换版本。
