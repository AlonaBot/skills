---
name: alonabot-plugin
description: 从零创建、修改、测试、排障或发布 AlonaBot Go 插件，包括命令、消息、Agent 扩展、HTTP、RPC、任务、配置和存储。对接聊天平台用 alonabot-adapter。
compatibility: AlonaBot 0.6.1；Go 1.27.1+，按工程 go.mod 选择工具链。
metadata:
  alonabot-version: "0.6.1"
  updated: "2026-12-22"
---

# 开发 AlonaBot 插件

> AlonaBot 0.6.1 · 最后更新 2026-12-22

新建项目先约定一条可演示的输入和输出。例如 `/todo set 买牛奶` 后同一用户能读回，其他会话看不到。确认谁可操作、状态属于谁、失败或重启后保留什么。已有项目从涉及的步骤进入，先读仓库约定、当前 diff 与相关测试。配合 `alonabot-engineering` 处理 Go 风格、注释、Git、审查与版本管理；单独安装时遵循项目约定和 Google Go Style，按业务拆分，围绕可观察结果验证。

## 1. 建立工程

1. 新项目优先使用 [官方插件模板](https://github.com/AlonaBot/alonabot-plugin-template)。在空目录展开模板快照，保留隐藏文件、排除模板 `.git`。已授权创建远程仓库时可使用 GitHub 的 Use this template 并克隆。轻量本地插件可以在现有 Go module 外运行 `alonabot init alonabot-plugin-todo`，再进入新目录。CLI 生成的工程没有模板的嵌入入口与发布工作流。见[工程结构](https://alonabot.github.io/docs/tutorial/project)。
2. 修改 `go.mod` 中自己的 module、`cmd/` 下可执行目录及对应 import，保留 SDK 路径。更新 `plugin.yaml` 的 `id`、`name`、`author`、`description`、`version`、`source`。商店 ID 用 `alonabot-plugin-` 加小写字母、数字及单连字符分词。发布时 `source` 对应实际 `github.com/owner/repo`。同步 README、许可证选择与示例测试。按作者需求裁剪 `.github/` 工作流，清除示例发行记录，保留 `Unreleased`。
3. 探测 Git 和父仓库。已有仓库保留历史与本地更改；新独立工程需要 Git 时 `git init -b main`，检查忽略规则。无 Git 时仍可本地开发。已有基线从最新目标分支建 `feat/主题` 或 `fix/主题`。提交、推送、开 PR 和发布按授权执行。
4. 新工程默认最新稳定版，本技能示例核对到 `v0.6.1`。查 [Releases](https://github.com/AlonaBot/AlonaBot/releases) 后选择版本，核对模板与实际依赖。旧工程用 `go list -m -json github.com/AlonaBot/AlonaBot` 检查 Version、Replace 和 Dir，保留现有锁定。文档站示例若不同，以目标 SDK 源码、对应 CLI 模板和编译为准。开发分支新增入口须注明所需提交。

新工程需对齐到示例版本时，在工程目录执行以下命令。`go install` 会写入 Go 的可执行目录，已有其他版本时用项目独立的 `GOBIN` 并确认实际运行路径。

```fish
go get github.com/AlonaBot/AlonaBot@v0.6.1
go mod tidy
env GOTOOLCHAIN=(go env GOVERSION) go install github.com/AlonaBot/AlonaBot/cmd/alonabot@v0.6.1
```

## 2. 先跑通一条真实交互

在模板先运行 `go test ./...`，再用 `go run ./cmd/alonabot-plugin-todo`（替换为实际目录）输入 `/hello`。轻量工程用 `alonabot run . --data-dir ./data`。开发目录默认热重载。入口 `package plugin` 导出 `New() *sdk.Plugin`，CLI 负责生成进程入口。保留模板的 `component.FromFS(projectFiles)` 供普通 Go 测试和嵌入运行使用，新增翻译或随包资源同步 `//go:embed`。每次 `New` 创建独立状态，构造期注册，禁止在加载时发消息或拉取订阅。

- 从零开发可跟着[待办与只读工具示例](references/examples.md)替换 hello、测试和翻译，验证用户隔离。仅在需要时增加配置、存储和后台活动。
- 开始保存数据或增加第二个功能时，每个功能放一个 `internal/<功能>` 包，读写数据集中到 `internal/store`，`plugin.go` 只创建依赖并注册。入口处理参数和回复，业务规则写在同包的另一个文件。已有工程只让新功能这样做，旧代码不搬动。细则见 `alonabot-engineering`。
- 处理消息、权限、多轮、任务、RPC、HTTP、工具和 Agent 时读[场景与 SDK 用法](references/sdk-api.md)。先选入口，再核对上下文和失败结果。
- 为会话定制、保存数据或升级旧库时读[配置与存储](references/config-and-storage.md)。
- 订阅、外部请求和去重见[RSS 示例](references/polling.md)。

## 3. 验证、交付和维护

用 `gofmt` 格式化改动，按风险运行 `go vet ./...`、`go test ./...`，并发改动加 `-race`。通过 `alonabot check .` 检查声明，`alonabot test .` 检查离线激活，`alonabot build .` 构建组件。测试 Adapter 可以验证交互；真实平台联调须有对应账号与授权。故障按[排查与发布](references/release.md)定位。

默认交付可运行的工程、行为测试、构建结果、安装和操作说明、实际验证结果。更新用户可见变更到 Changelog。检查是否能删去转发层、冗余注释与重复测试。需要分发时按同一参考页完成打包、GitHub Release、商店申请及发布后升级验证。
