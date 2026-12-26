# 逐步接入平台能力

## 先确认平台能做什么

- 标准文本实现 `SendText(ctx context.Context, to string, text message.TextSegment) (*message.SendResult, *errcode.Error)`。从 `to` 解析目标会话，调用平台，平台确认后才填 `PartAccepted`。会话实例和 `ctx.InstanceID` 对应，群 ID 与发言者 ID 分开。入站引用有快照时用 `message.ReferenceSegment.Snapshot` 传同目标 `ForwardItem`，出站省略快照。
- 入站媒体实现 `adapter.PlatformFileReader.ReadPlatformFile`，按 fileID 与偏移读取，返回的 `next` 等于 `offset + uint64(len(data))`。出站调用 `core.ReadMedia(ctx, token, offset, length)`，每次请求 1 B 至 1 MiB，先消费最后一块再检查 `eof`，继续时用返回的 `nextOffset`。平台要 URL 时用 `core.MediaURL`，核对有效期和平台可达性，避免记录带授权的地址。
- 平台支持编辑、撤回、展开合并转发或命令菜单时，在实例上实现对应的可选接口。未实现的操作会返回 `errcode.Unsupported`。

  | 平台能力 | 实例实现的接口 |
  | --- | --- |
  | 编辑已发送的消息 | `adapter.Editor` |
  | 撤回消息 | `adapter.Deleter` |
  | 读取合并转发或引用消息的节点 | `adapter.NodesReader` |
  | 整体同步命令菜单 | `menu.Synchronizer`（`sdk/command/menu`） |
  | 按范围和语言管理命令菜单 | `menu.Controller`（`sdk/command/menu`） |

- 用 `Registry.Support` 补充格式策略，`WithCombinations` 描述组合限制。`WithCheck` 只读检查，不做上传或发送。缺少决定性元数据时返回 unknown，真正发送前仍检查组合。声明与已实现方法保持一致。
- 平台专有能力读[扩展指南](https://alonabot.github.io/docs/develop/adapter-extensions)。共享包只放具名数据类型和声明，以 `const Demo = adapter.Namespace("demo")` 为命名空间：
  - 消息用 `CardDef, Card = format.Define[CardPayload](Demo).Name("card").Export()`（`sdk/adapter/format`），以 `registry.Messages(CardDef.Handle((*instance).SendCard))` 登记。
  - 事件用 `Joined = event.Chat[JoinedPayload]("demo.joined", 1)`，账号级用 `event.Account`，以 `registry.Events(Joined)` 登记。
  - 动作用 `InspectDef, Inspect = action.Chat[InspectChat, ChatDetails](Demo).Effect(action.ReadOnly).Export()`，账号级用 `action.Account`，以 `registry.Actions(InspectDef.Handle((*instance).inspect))` 登记。
  - 权限用 `permission.Platform("demo.group_owner").Implies(permission.ChatAdmin)`，以 `registry.Permissions(...)` 登记。隐含关系只能写单个权限，保持无环。

  用 `adapter.New(Demo, Start).Use(register)` 接入接收 `*adapter.Registry[*instance]` 的登记函数。先验证允许和拒绝两种身份，再向插件公开动作。

## 登录页面与回调

账号字段用 Schema 声明。扫码登录等交互做成扩展页面，静态文件单独放一个目录，在 `plugin.yaml` 声明，整个目录都会打包：

```yaml
pages:
  dir: web
  items:
    - {id: login, title: Connect account}
```

页面用到的接口与平台回调在平台对象上登记。为此让平台类型嵌入 `*adapter.Builder[*instance]` 并实现 `adapter.HTTPRegistrar`。下例假设已有 `createLogin`、`verifyToken` 和 `handleWebhook` 方法，导入 `net/http`、`sdk/permission/request` 和 `sdk/web`。

```go
func (p *platform) RegisterHTTP(routes web.Registrar) {
	routes.HTTP(http.MethodPost, "/login").Handle(http.HandlerFunc(p.createLogin))
	routes.HTTP(http.MethodPost, "/webhook").Permission(request.Check(p.verifyToken)).
		Handle(http.HandlerFunc(p.handleWebhook))
}
```

- 接口默认只接受本 Adapter 页面的请求（`request.OwnPage`）。页面用 `AlonaBot.request` 调用，用 `AlonaBot.renderQRCode` 绘制二维码。
- 登录凭据按账号 ID 存在 Adapter 自己的存储中。页面不能改写账号表单，提示用户在账号对话框填写账号标识。
- 平台回调用 `request.Check` 校验请求头中的令牌，签名为 `func(context.Context, request.Head) (request.Decision, error)`。签名覆盖正文时改用 `request.Anyone`，在处理函数中验签后才写入。
- 配置解析错误只报告字段和原因，避免输出 `ConfigJSON`。

详见[登录页面与回调](https://alonabot.github.io/docs/develop/adapter-http)。

## 热开发与全自动真实联调

1. **热开发与 `core.lock` 衔接**：默认用 `alonabot run . <配套插件目录...> --data-dir <dir> --log-level debug` 启用热重载；修改 Go 源码、清单、Schema、`pages` 或 `core_config.json` 内该 Adapter 的单个实例配置后会自动重建或热重启对应实例。允许直接挂载用户现有 Core 数据目录以复用已配置账号，但同一 `--data-dir` 受 `core.lock` 独占：只跑 CLI 调试（`adapter instance/actions/call`、`logs --follow`）时直接连现有 `--admin-url` 无需重启；需要源码热重载时先有序停掉原 Core 再以同一 `--data-dir` 启动，调试结束后还原。
2. **原生高阶能力主动发现**：实现平台能力前速查锁定 SDK 的 `sdk/adapter`、`contracts/configschema/declaration.go` 与 `docs/reference/protocol/builtin-services.md`，按平台实际能力积极实现 `adapter/format`、`command/menu`、`Editor`/`Deleter`/`NodesReader` 以及条件化配置字段 `condition`。
3. **只问一次的真实联调与能力探测**：离线与模拟往返通过后，询问用户一次是否执行真实平台联调（不做即跳过）。若做，静默按优先级自动探测工具并推进，**中途不反复打扰用户**：
   - **第一级（测试号 / 协议 API + CLI）**：用测试账号或协议端触发入站，配合 `alonabot adapter actions <instance>`、`alonabot adapter call <op> --to '<sid>'`、`POST /api/v1/debug/events` 与 `alonabot logs --follow` 校验入出站与回执。
   - **第二级（网页版 IM 浏览器自动化）**：用 Playwright / Browser MCP 打开已登录的网页版 IM 发消息、等回复并截图核对真实渲染。
   - **第三级（直连用户桌面客户端）**：找不到可用网页版时，直接通过 Computer Use / 桌面 GUI 自动化操作用户本机客户端发送测试消息并截屏验真（文本/Markdown、图片/媒体、卡片/按钮、引用/编辑/撤回、断线续接、停机无新投递）。
   - **第四级（无任何自动入站工具）**：保持热重载与实时日志流就绪，先完成 CLI 出站校验，再向用户提供一次极简选择（发一条测试消息实时核对，或直接按离线结果收尾）。
   - 涉及登录页等 Web 页面时，同步用浏览器自动化检查页面加载、二维码渲染、Console 零报错与凭据写入。

## 故障定位

| 现象 | 核对与复验 |
| --- | --- |
| 进程准备成功，账号没上线 | `test` 仅检查注册。查看 `run` 使用的数据目录、实例配置、账号验证和 `Start` 返回值，检查是否仍在使用 CLI 占位实现 |
| `Emit` 报 InvalidArgument | 对照平台类型、实例、账号、SID、ChatType 和 Actor 的实例字段，用两个账号在同一群重现 |
| 重连后重复或丢消息 | 对照 `ctx.Cursor`、平台下一页语义和最后一次成功写入，检查是否传 nil 或重放队列满的事件 |
| 停机后仍有请求 | 阻塞模拟平台读取，执行 Stop，确认接收循环退出、后续没有 Emit，其他实例继续工作 |
| stdio 首帧损坏或版本协商失败 | 标准输出留给协议，日志走 stderr。对齐 Core、配套 CLI 与实际 SDK，重建后以原传输方式复现，参见[协议](https://alonabot.github.io/docs/internals/wire-protocol) |

复用官方实现前先对照它的 go.mod。可参考 [Telegram](https://github.com/AlonaBot/alonabot-adapter-telegram) 和 [OneBot 11](https://github.com/AlonaBot/alonabot-adapter-onebot11)。
