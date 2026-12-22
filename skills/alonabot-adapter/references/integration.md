# 逐步接入平台能力

## 先确认平台能做什么

- 标准文本实现 `SendText(ctx context.Context, to string, text message.TextSegment) (*message.SendResult, *errcode.Error)`。从 `to` 解析目标会话，调用平台，平台确认后才填 `PartAccepted`。会话实例和 `req.InstanceID` 对应，群 ID 与发言者 ID 分开。入站引用有快照时用 `message.ReferenceSegment.Snapshot` 传同目标 `ForwardItem`，出站省略快照。
- 入站媒体实现 `adapter.PlatformFileReader.ReadPlatformFile`，按 fileID 与偏移读取。出站调用 `core.ReadMedia(ctx, token, offset, length)`，每次请求 1 B 至 1 MiB，先消费最后一块再检查 `eof`，继续时用返回的 `nextOffset`。平台要 URL 时用 `core.MediaURL`，核对有效期和平台可达性，避免记录带授权的地址。
- 平台支持编辑、撤回、展开合并转发或命令菜单时，在实例上实现对应的可选接口。未实现的操作会返回 `errcode.Unsupported`。

  | 平台能力 | 实例实现的接口 |
  | --- | --- |
  | 编辑已发送的消息 | `adapter.Editor` |
  | 撤回消息 | `adapter.Deleter` |
  | 读取合并转发或引用消息的节点 | `adapter.NodesReader` |
  | 整体同步命令菜单 | `adapter.CommandSynchronizer` |
  | 按范围和语言管理命令菜单 | `adapter.CommandMenuController` |

- 用 `Registry.Support` 补充格式策略，`WithCombinations` 描述组合限制。`WithCheck` 只读检查，不做上传或发送。缺少决定性元数据时返回 unknown，真正发送前仍检查组合。声明与已实现方法保持一致。
- 平台专有能力读[扩展指南](https://alonabot.github.io/docs/develop/adapter-extensions)。共享包只放具名数据类型和声明。以 `demo` 为例，消息用 `message.ExtensionFormat[Card]("demo.card", 1)` 和 `registry.Messages(adapter.Handle(card, (*instance).SendCard))`，事件用 `registry.Events(event.Event[Joined]("demo.joined", 1))`。动作用 `action.Action[Params, Result](name, version, scope)` 与 `registry.Actions(adapter.HandleAction(definition, handler))`，按平台动作真实范围选 scope。平台权限使用平台前缀，隐含关系保持无环。先验证允许和拒绝两种身份，再向插件公开动作。

## 账号设置页面

常规字段先用 Schema。扫码登录等交互按[配置页指南](https://alonabot.github.io/docs/develop/adapter-http)在平台对象同步注册，账号离线时仍需可用。下例假设已有 `configPage` 方法，导入 `net/http` 和 `sdk/web`。

```go
func (p *platform) RegisterHTTP(routes web.Registrar) {
	routes.HTTP(http.MethodGet, "/setup").PageTitle("Account setup").
		PagePurpose(web.PageInstanceConfig).Handle(http.HandlerFunc(p.configPage))
}
```

保留默认管理认证。页面从 `window.AlonaBot.getConfigContext` 读取上下文，用 `renderQRCode` 绘制二维码，完成后一次调用 `completeConfig({patch})` 回填，由用户保存。平台回调单独注册，采用 `web.AuthPlatformToken` 时由 Adapter 校验令牌或签名。配置解析错误只报告字段和原因，避免输出 `ConfigJSON`。

## 故障定位

| 现象 | 核对与复验 |
| --- | --- |
| 进程准备成功，账号没上线 | `test` 仅检查注册。查看 `run` 使用的数据目录、实例配置、账号验证和 `Start` 返回值，检查是否仍在使用 CLI 占位实现 |
| `Deliver` 报 InvalidArgument | 对照平台类型、实例、账号、SID、ChatType 和 Actor 的实例字段，用两个账号在同一群重现 |
| 重连后重复或丢消息 | 对照 `StartRequest.Cursor`、平台下一页语义和最后一次成功写入，检查是否传 nil 或重放队列满的事件 |
| 停机后仍有请求 | 阻塞模拟平台读取，执行 Stop，确认接收循环退出、后续没有 Deliver，其他实例继续工作 |
| stdio 首帧损坏或版本协商失败 | 标准输出留给协议，日志走 stderr。对齐 Core、配套 CLI 与实际 SDK，重建后以原传输方式复现，参见[协议](https://alonabot.github.io/docs/internals/wire-protocol) |

复用官方实现前先对照它的 go.mod。可参考 [Telegram](https://github.com/AlonaBot/alonabot-adapter-telegram) 和 [OneBot 11](https://github.com/AlonaBot/alonabot-adapter-onebot11)。
