# 排障、发布与升级

## 按症状缩小范围

先收集脱敏的版本、触发输入、阶段、错误码和完整错误链。分别用 `alonabot check .`、`alonabot test .`、`alonabot run . --data-dir ./data --log-level debug` 定位静态检查、组件启动和实际业务。保持原故障的传输方式与配置。

| 现象 | 首先检查 | 修复后验证 |
| --- | --- | --- |
| stdio 首帧错误 | stdout 混入打印或第三方日志，改用 stderr 的 `slog` | 在 `alonabot run` 原命令加 `--stdio` 验证 |
| protocol major version mismatch | Core、CLI 和组件 SDK 是否配套，是否仍安装旧归档 | 用相同版本重建并离线激活 |
| CONFIG / MIGRATION | 必填值、字段类型、迁移顺序与旧数据 | 旧库副本升级及失败恢复，保留原库 |
| REGISTER | 服务名前缀与插件 ID 不一致、重复路由、漏掉 Handle、工具没有声明 `Permission`、类型 Schema、嵌入资源 | 核对 `test` 输出的命令与路由 |
| 无回复或重复回复 | 权限、命令前缀、消息监听是否也消费命令，是否既 Reply 又自动返回 | 同一输入只收到预期回复 |
| PLUGIN_NOT_READY / NO_DEFAULT_TARGET | Core 调用时机、后台任务是否保存了目标 SID | 激活后触发同一任务 |
| CANCELLED / DEADLINE_EXCEEDED | 请求剩余期限、阻塞 I/O、已有副作用 | 取消后能退出，保留已确认回执 |
| CALL_CYCLE / 工具被拒 | RPC 回调环、工具名、调用方、权限及确认策略 | 分别演练允许和拒绝路径 |
| HTTP 401 / 403 | 401 是没有管理登录或回调验证失败，403 是请求不来自本插件页面。核对路由的 `request` 条件 | 合法请求可用，未授权请求保持拒绝 |

仍涉及传输实现时查[协议说明](https://alonabot.github.io/docs/internals/wire-protocol)和目标版本源码，提交问题时附最小复现与脱敏日志。

## 从归档演练安装

在组件根目录用 `alonabot pack . --out bin` 生成本机包（WebUI 组件须先完成前端生产构建，确保 `plugin.yaml` 指定的 `assets` 目录如 `dist/` 已更新，再执行 `alonabot check .` 与 `alonabot pack .`；纯静态 WebUI 产物为 `*-any.tar.gz`）。下例为 macOS ARM64，替换文件名、实际 ID 和空闲端口。使用全新的测试数据目录，避免连接正在使用的 Core。

```fish
# 终端一
alonabot run --console --data-dir ./data/release-check --listen 127.0.0.1:17650
```

```fish
# 终端二，工作目录与终端一相同
alonabot plugin install bin/alonabot-plugin-hello-0.1.0-darwin-arm64.tar.gz --data-dir ./data/release-check --admin-url http://127.0.0.1:17650
alonabot plugin enable alonabot-plugin-hello --data-dir ./data/release-check --admin-url http://127.0.0.1:17650
```

核对来源后确认安装。新安装的组件可能显示 `Installed`、`Enabled:false`，启用后再回第一个终端发 `/hello`。验证后按 Ctrl-C 停止，用同一命令和数据目录重启，检查插件与持久化状态。升级已有组件先备份，查 `alonabot plugin update --help` 和 `alonabot plugin rollback --help` 确认目标版本的操作方式。

## 交付到哪里

1. 本地使用先 `alonabot pack . --target linux/amd64 --out bin`，换成实际平台。用 `tar -tzf` 查看归档清单、可执行文件和所需资源。按[本地安装与发布](https://alonabot.github.io/docs/advanced/publish)在隔离数据目录安装，验证命令、配置和重启。README 写清前置条件、安装、最小输入输出、权限、数据位置与恢复步骤。
2. 协作开发遵循仓库模板。提交与 PR 例如 `feat(todo): 支持按会话查看待办`，写明验证、兼容性和已知风险。破坏性改动用 `!` 和独立 `BREAKING CHANGE:` 行说明迁移。核对最终合并内容与 CI。
3. 核对 `plugin.yaml` 版本、标签和来源，例如 `0.1.0`、`v0.1.0` 与 `github.com/owner/repo`。按仓库约定归档 `CHANGELOG.md` 的 `Unreleased` 或准备 `changelog/<版本>/` 下的双语说明。CLI 与工程锁定的 SDK 配套，插件版本独立。
4. 在干净副本执行模板的 `scripts/release.sh v0.1.0 owner/repo` 会重建 `dist/`，核对五个平台归档和 `notes.md`。使用 Core 共享 Actions 的工作流可用 `--notes-only` 生成说明，再按工作流打包。核对 `verify-component` 的归档身份、来源、版本、目标平台、入口、二进制架构和本机安装启用结果。其余平台的运行情况单独记录。轻量工程按实际目标 `pack` 并演练安装。
5. 先读目标仓 `.github/workflows/release.yml`。新版模板仓自身跳过发布，派生仓默认在推送匹配的 `v*` 标签并验包通过后自动发布。官方组件还需质量检查通过、草稿就绪，由指定维护者本人在 `release-approval` 批准。仅在获得发版授权后给核实的提交打标签并推送。失败时检查原运行、草稿与附件，避免重复发布或移动已公开标签。手动发布时将归档上传到同版本 Release。
6. 需要上架时，在 Release 可下载并完成安装验证后，通过 WebUI 商店预填或 [plugin-store](https://github.com/AlonaBot/plugin-store) 表单提交，跟进审核。报告区分本地归档、公开 Release、已提交和已收录。

升级时先复现旧版本行为，备份数据，用副本验证旧配置、已有记录、权限和定时任务。回滚先核对数据兼容性。修复后同步 README、变更记录和对应回归用例。
