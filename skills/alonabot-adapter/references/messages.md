# 从一条私聊验证收发

下面用测试代替平台连接，保留 CLI 创建的 `adapter.go`。先把入站转换放在 `messages.go`。例子约定私聊 ID 等于对方平台 ID，每次物理发送只含一个文本片段。

```go
package component

import (
	"context"
	"time"

	"github.com/AlonaBot/AlonaBot/sdk/adapter"
	"github.com/AlonaBot/AlonaBot/sdk/message"
)

func (i *instance) receive(ctx context.Context, account *adapter.Context, sender, id, text string, cursor []byte) (bool, error) {
	event := account.Chat(sender, message.ChatPrivate).Actor(sender, sender).At(time.Now()).
		Message(id, message.Chain{message.Text(text)})
	return account.Emit(ctx, event, adapter.Cursor(cursor))
}
```

在 `messages_test.go` 模拟一次队列满和一次平台已确认的回复。这里的 `SendText` 只在测试编译时存在。接真实平台后删除这个模拟方法，改用模拟平台服务验证生产发送路径。

```go
package component

import (
	"context"
	"testing"
	"time"

	"github.com/AlonaBot/AlonaBot/sdk/adapter"
	"github.com/AlonaBot/AlonaBot/sdk/errcode"
	"github.com/AlonaBot/AlonaBot/sdk/message"
)

type fullQueue struct {
	adapter.Core
	event *message.Event
}

func (q *fullQueue) Emit(_ context.Context, ev *message.Event, _ ...adapter.EmitOption) (bool, error) {
	q.event = ev
	return false, nil
}

func (*instance) SendText(_ context.Context, to string, text message.TextSegment) (*message.SendResult, *errcode.Error) {
	if text.Text != "pong" {
		return nil, errcode.InvalidArgument.New("unexpected reply")
	}
	receipt := adapter.NewReceipt(to)
	receipt.Add(message.PartResult{Status: message.PartAccepted, SegmentIndexes: []uint32{0}, PlatformMessageIDs: []string{"42"}})
	return receipt.Result(time.Now(), nil)
}

func TestPrivateMessage(t *testing.T) {
	i := &instance{account: adapter.Account{ID: "bot"}}
	q := &fullQueue{}
	account := adapter.NewContext(t.Context(), adapter.StartRequest{InstanceID: "work"}, q)
	accepted, err := i.receive(t.Context(), account, "alice", "41", "ping", []byte("next"))
	if err != nil || accepted || q.event.Session != "work:private:alice" || q.event.Actor.ExternalUserID != "alice" {
		t.Fatalf("delivery = %+v, %t, %v", q.event, accepted, err)
	}
	result, safe := i.SendText(t.Context(), q.event.Session, message.TextSegment{Text: "pong"})
	if safe != nil || result.Session != q.event.Session || result.PrimaryPlatformMessageID != "42" {
		t.Fatalf("send = %+v, %v", result, safe)
	}
}
```

运行 `go test ./...`。这两次调用独立验证字段映射和发送回执。队列满时被丢弃的事件不会触发插件回复。生产接收循环中逐条等待 `Emit`，返回 `false, nil` 表示游标已保存、事件未入队，继续下一条，不要重放。同一次平台更新包含多条事件时用 `EmitBatch` 一起提交。省略 `adapter.Cursor` 保留旧游标，传 nil 会清空。遇错误保留原因并按平台续接规则恢复。没有事件、只有游标变化时调用 `SaveCursor`。断线和恢复用 `ReportConnection` 上报，致命错误用 `ReportFailure`，此后交付和游标写入关闭，即使报告失败也保持关闭。

## 多段发送

优先在生产实例实现 `adapter.TextSender` 等片段接口，由 SDK 规划组合。平台必须自行分组时才实现 `SendChain`。发出第一条前检查完整组合，无法表示时返回 `errcode.Unsupported`。例如第一条已确认，第二条结果未知，第三条还没发，在发送函数内保留每一项。`safe` 是第二条的非空平台安全错误，`acceptedAt` 是首条确认时间。

```go
receipt := adapter.NewReceipt(to)
receipt.Add(message.PartResult{SegmentIndexes: []uint32{0}, Status: message.PartAccepted, PlatformMessageIDs: []string{"42"}})
receipt.Add(message.PartResult{SegmentIndexes: []uint32{1}, Status: message.PartUnknown, Error: safe})
receipt.MarkNotAttempted([]uint32{2})
return receipt.Result(acceptedAt, nil)
```

断言 `SendPartial`、已确认 ID、第二条错误和第三条 `PartNotAttempted`。整链重发会重复第一条。编辑保留回执与错误，撤回按输入顺序记录，失败或未知后停止。详见[消息收发](https://alonabot.github.io/docs/develop/adapter-messaging)。

## 验证重连和停止

在测试文件中增加一个模拟平台，保存传入 `Start` 的 `*adapter.Context`，返回独立账号。用 [Standalone Bot](https://alonabot.github.io/docs/tutorial/standalone-adapter) 让 SDK 实际保存游标。下面是测试夹具，固定账号只用于本地测试。

```go
type mockAccount struct {
	*instance
	ctx *adapter.Context
}

func startMock(t *testing.T, name, dir string, onEvent func(context.Context, *message.Event) error) (*adapter.Bot, *mockAccount) {
	t.Helper()
	mock := &mockAccount{}
	a := adapter.New(adapter.Namespace("demo"), func(ctx *adapter.Context) (*instance, error) {
		mock.ctx = ctx
		mock.instance = &instance{account: adapter.Account{ID: "bot-" + ctx.InstanceID}}
		return mock.instance, nil
	})
	bot, err := adapter.NewBot(a).Instance(name, nil).DataDir(dir).OnEvent(onEvent).Start(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	return bot, mock
}
```

1. 测试中创建 `dir := t.TempDir()` 和 `ctx := t.Context()`，用 `bot, work := startMock(t, "work", dir, onEvent)` 启动账号，另用独立目录启动 `home`。`onEvent` 保存收到的事件并返回 nil。
2. 调用 `work.receive(ctx, work.ctx, "alice", "41", "ping", []byte("next"))`，检查返回值，核对回调收到的账号 `bot-work` 与会话 `work:private:alice`。调用 `bot.Send(ctx, "work:private:alice", message.Text("pong"))`，检查回执 `42`。Standalone 在回调返回后保存游标，队列满场景仍用上面的假 Core 测试。
3. 等 `bot.Stop(ctx)` 成功后，再次调用 `work.receive` 应返回错误，`home` 仍能投递。复用原目录与 `work` 名称再启动一次，检查 `string(work.ctx.Cursor) == "next"`。停止剩余实例。实际平台若有阻塞读取，另验证取消能让循环退出。
