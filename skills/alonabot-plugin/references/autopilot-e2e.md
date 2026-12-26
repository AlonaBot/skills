# 全自动化开发、热调试与真实联调

> AlonaBot 0.7.0 · 最后更新 2026-12-26

用户只需说明“想做什么”或“修什么”，由 AI 自动推进需求边界识别、原生特性选型、工程创建或接入、代码与测试、热开发调试、联调验证与交付准备。全流程尽量静默自动完成，只在关键边界向用户发问，避免反复打扰。

## 1. 全自动推进与最小打扰边界

| 阶段 | 默认执行方式 | 需要暂停确认的唯一条件 |
| --- | --- | --- |
| 0. 入口与角色识别 | 自动扫描当前目录（空目录 vs 已有仓库）与 `plugin.yaml`、`go.mod`、`package.json`，确定 `plugin` / `agent` / `webui` / `adapter` | 目标清晰直接开工；仅当关键行为、归属或范围有明显歧义时一次性澄清 |
| 0.5. 原生高阶特性发现 | 动手前先查锁定 SDK 源码与高阶特性雷达，主动选用能提升体验的原生能力 | 自动完成，不询问 |
| 1–2. 工程与实现自测 | 自动建工程或开功能分支，写代码、补单测、跑通 `gofmt` / `go vet` / `go test` / `typecheck` / `lint` | 自动完成，不询问 |
| 3. 热开发与 Core 级验真 | 默认启动热开发模式并执行 `alonabot check` / `test` / `build` 与调试事件注入或终端验证 | 自动完成，不询问 |
| 4. 真实联调（Live E2E） | **进入联调前只询问用户一次**是否开启真实联调；拒绝即跳过，同意则静默探测可用工具并自动执行（找不到网页版 IM 时直接使用用户桌面客户端，不再反复追问） | 仅在开启前询问一次；首次向陌生生产群/外部目标发测试消息且未约定目标时核对一次测试目标 |
| 5. 打包、协作与对外发布 | 本地 `alonabot pack`、归档检查与交付报告自动完成 | `git push`、开 PR、推送 `v*` 标签公开发布、提交商店须获得授权 |

## 2. 原生高阶特性主动发现（Feature Discovery First）

AlonaBot 持续演进，技能不会穷举每个字段或 API。设计 Schema、清单、交互或架构前，先定位当前工程**锁定版本的真实 SDK 源码**，用几秒钟查核现成能力，避免凭记忆只写平铺直叙的最小实现：

```sh
SDK_DIR=$(go list -m -f '{{.Dir}}' github.com/AlonaBot/AlonaBot)
go doc github.com/AlonaBot/AlonaBot/sdk
```

按场景对照下表触发查阅；只要能明显改善配置清晰度、交互体验或安全性就积极采用，不为炫技堆砌无关功能：

| 开发场景 | 优先考虑的原生高阶特性 | 直接查阅的权威入口 |
| --- | --- | --- |
| 配置含开关/模式分支、多态列表、数值区间、长文本、敏感凭据或动态选项 | `condition`（条件显示且仅在满足条件时校验 `required`）、`options_from`（动态下拉，如 `@agent/ai.models`）、`template` / `template_list`、`slider`、`editor_mode` + `editor_language`、`secret`、`obvious_hint`、`profile`、`reload: "hot"` | `$SDK_DIR/contracts/configschema/declaration.go` |
| 需要独立管理界面、省电休眠或多语言 | `pages` 扩展页、`sleep_capable`、`i18n/`、`icon`、`admin_api_min_major` / `admin_api_max_major` | `$SDK_DIR/contracts/manifest/` |
| 聊天交互不止于纯文本命令一问一答 | `sdk/button`（交互按钮回调）、`sdk/continuation`（多轮会话续接）、`sdk/render`（HTML 渲染图片卡片）、`sdk/pre_event` / `message_filter`（前置拦截与动态唤醒词）、`sdk/visible` / `sdk/permission` | `go doc` 对应 `$SDK_DIR/sdk/...` |
| AI 能力、工具确认、定时任务或组件协同 | `sdk/ai/{llm,embed,speech,rerank,decide}`（含结构化概率决策 `decide.Ask`）、`sdk/agent/{turn,hook}`、`sdk/tool`（含 `RequireConfirmation` 与 `ToolContext.Terminate`）、`sdk/task`、`sdk/pubsub`、`sdk/rpc` + `sdk/stream`、`sdk/subplugin` | `$SDK_DIR/docs/reference/agent/` 与 `protocol/builtin-services.md` |
| 聊天平台专有渲染与原生命令菜单 | `sdk/adapter/format`（自定义消息格式）、`sdk/command/menu`（原生斜杠菜单）、`media.Grant`、自定义动作与账号页 | `$SDK_DIR/sdk/adapter` 与 `alonabot-adapter` |

## 3. 默认热开发模式与 `core.lock` 衔接

开发期默认启用热开发模式，改代码后秒级验证，不反复手动打包重装：

| 组件形态 | 默认热开发命令 | 自动热重载范围 |
| --- | --- | --- |
| `plugin` / `agent` / `adapter`（Go 原生组件） | `alonabot run . [其他开发目录...] --data-dir <dir> --log-level debug`（默认 `--reload=true`） | `.go`、`go.mod`、`go.sum`、`plugin.yaml`、`*_config_schema.json`、`i18n/`、`pages.dir`、`//go:embed`、`data/plugins/<id>/config.json`、`data/core_config.json`（含单 Adapter 实例热重启） |
| SPA `webui`（如 React + Vite） | 保持 Core 运行 + 在 WebUI 目录启动 DevServer（如 `npm run dev` / `pnpm dev`），代理 `/api`、`/plugins`、`/plugin-pages` 到本机 Core 并改写 `Origin` | 前端秒级 HMR；若同时有 Go 后台，将 WebUI 目录一并交给 `alonabot run` |
| 纯静态 `webui` 或插件内嵌 `pages` | `alonabot run <dir> --data-dir <dir>` | 纯静态 WebUI 由 Core 通过 `os.DirFS` 直接提供资源；插件 `pages.dir` 变更触发热重载 |

### 复用用户现有 Core 与 `--data-dir`

为了省去重复配置账号、模型与 Profile，允许直接挂载用户已有的 Core 与数据目录，但必须遵守 Core 的目录锁规则（`core.lock` 限制同一 `--data-dir` 同一时刻只能有一个 Core 进程）：

1. **SPA WebUI 热开发 / CLI 只读与调试操作**：无需停止用户运行中的 Core。Vite 代理或 `alonabot logs --follow`、`alonabot adapter call` 直接指向现有 Core 的 `--admin-url` 即可。
2. **Go 组件需要 `alonabot run <dev-dir> --data-dir <user-data-dir>` 热重载**：若该目录已有运行中 Core，先有序交接（记录原启动方式并优雅停止原 Core → 用同一 `--data-dir` 启动热重载 Core → 调试结束后退出热重载并按需恢复原 Core），避免直接撞 `ErrDataDirLocked`。
3. **何时改用独立隔离数据目录**：用户本机没有现成 Core、或正在验证破坏性数据库迁移、全新首次启动与归档安装演练（`alonabot plugin install`）时，改用临时目录与空闲端口（如 `--data-dir <tmp> --listen 127.0.0.1:<free-port>`）。

## 4. 离线与 Core 级自动验真

在询问真实联调之前，先静默跑通能本地全自动验证的层级：

1. **单元与静态检查**：`go test ./...`（并发改动加 `-race`）、`go vet ./...`、`alonabot check .`、`alonabot test .`、`alonabot build .`；前端项目执行 `typecheck`、`lint`、`test` 与生产构建。
2. **Core 级无外部账号闭环**：
   - **终端交互**：`alonabot run . --console --data-dir <tmp>` 直接发送命令或对话；
   - **调试事件注入**：向运行中的 Core 调用 `POST /api/v1/debug/events`（请求体 `{"event": <ProtoJSON>}`），直接校验返回的 `replies[]`、`adapter_id`、`account_id`；
   - **实时日志与追踪**：用 `alonabot logs --follow --source <id>` 与 `/api/v1/traces` 核对错误链与调用耗时。

## 5. 真实联调（Live E2E）：询问一次 + 能力探测

完成本地热开发验证后，**只询问用户一次**：

> “本地热重载与离线验证已通过。是否需要现在进行真实联调（测试真实页面/消息平台收发与实际渲染效果）？不需要的话我直接进入打包与交付整理。”

- **用户回答不做 / 跳过**：立刻跳过本节，直接执行最终构建/打包检查并交付报告，不再追问。
- **用户同意做**：立即静默探测当前 AI 运行环境具备的工具，按以下路由自动完成入站、出站与真实渲染验收，**中途不要反复向用户发问**。

### A. WebUI 与插件扩展页（`pages`）

1. 探测浏览器自动化工具（如 Playwright CLI / Browser MCP / 内置浏览器）。
2. 自动获取或复用登录态（必要时通过 `alonabot admin token show --data-dir <dir>` 读取本地管理令牌登录）。
3. 走完目标页面主路径交互（表单提交、筛选、状态切换、空状态与错误提示），同时监听浏览器 Console 与 Network，确认无未捕获异常和异常 `4xx`/`5xx`。
4. 对关键界面截图自检布局、对齐、抖动与主题表现；发现问题直接改代码，借助 HMR/热重载秒级复验。

### B. 聊天平台真实联调（`plugin` / `agent` / `adapter`）

按以下 4 级梯队静默择优执行，验证**入站触发 → Core/组件日志 → 出站回执 → 平台真实渲染**：

1. **第一级 · 测试号 / 协议 API + CLI 观测**：若存在可用测试账号 API、Webhook 注入或协议端（如 OneBot11 / Telegram 测试号），用脚本或协议 API 发送入站消息，结合 `alonabot adapter call <op> --to '<sid>'` 与 `alonabot logs --follow` 校验往返。
2. **第二级 · 网页版 IM（浏览器自动化）**：若具备浏览器自动化工具且目标平台有已登录或可直达的网页版（如 Telegram Web / Discord Web），用浏览器打开测试会话发送触发消息，等待机器人回复并截屏核对渲染。
3. **第三级 · 直接使用用户桌面客户端（Computer Use / GUI 自动化）**：**如果找不到可用网页版，不要反复询问用户，直接用桌面 Computer Use / GUI 自动化操作用户本机已打开或已登录的客户端（如 QQ、Telegram Desktop、微信等）**。定位测试群或与机器人的私聊窗口，发送触发消息，等待回复后截屏核查真实渲染（Markdown 格式、图片/卡片、交互按钮回调、引用/编辑/撤回、多段顺序与媒体播放）。
4. **第四级 · 无任何自动入站工具时的单次降级**：仅当环境既无测试 API、又无浏览器与桌面自动化工具时，保持热重载 Core 与 `alonabot logs --follow` 就绪，先自动完成 CLI 出站校验（`alonabot adapter actions` / `adapter call`）与 `POST /api/v1/debug/events`，再给用户**一次**极简选项：按给出的测试指令在聊天窗口发一条消息由 AI 实时核对日志，或直接以离线结果收尾。

## 6. 卫生与交付报告

- **凭据卫生**：测试用 Token、Cookie、Bot 密钥与实例配置绝不写入 Git 追踪文件，也不在对话或 PR 报告中明文回显。
- **清理现场**：调试结束后关闭本次临时拉起的开发进程（若曾接管用户现有 Core，提醒或按约定恢复）。
- **诚实汇报验证层级**：最终交付必须分项列明实际执行过的验证——单元测试、`alonabot check/test/build/pack`、调试事件注入/Console、浏览器或真实平台联调（注明使用的工具路径与观察到的实际表现）——不把离线或模拟结果表述为真实平台结果。
