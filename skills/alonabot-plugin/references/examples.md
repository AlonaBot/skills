# 从问候到持久化待办

用官方模板创建新项目，保留 `projectFiles` 和 `component.FromFS`。示例约定每个会话中的每位用户各有一条当前待办，`/todo set 买牛奶` 覆盖自己的旧值，`/todo done` 标为完成。完整多条清单见[存储教程](https://alonabot.github.io/docs/tutorial/storage)，需要排序、删除和并发追加时用表记录每条待办，避免读改写同一个 JSON 数组丢更新。

待办要保存数据，所以从一开始就分出功能包和 `store`。以后增加提醒等功能时，在 `internal/` 下新建功能包，已有文件不用搬动。示例的 module 为 `example.com/alonabot-plugin-todo`，替换成自己的路径。

| 文件 | 只负责 |
| --- | --- |
| `plugin.go` | 创建插件，注册各功能 |
| `internal/todo/handler.go` | 命令参数、身份和回复 |
| `internal/todo/todo.go` | “已完成的不再显示”等业务规则 |
| `internal/store/todo.go` | 键名和编解码 |

`plugin.go`：

```go
package plugin

import (
	"embed"

	"example.com/alonabot-plugin-todo/internal/todo"
	"github.com/AlonaBot/AlonaBot/sdk"
	"github.com/AlonaBot/AlonaBot/sdk/component"
)

//go:embed plugin.yaml plugin_config_schema.json i18n
var projectFiles embed.FS

// New 创建待办插件，每次调用返回独立的实例。
func New() *sdk.Plugin {
	p := sdk.NewPlugin(component.FromFS(projectFiles))
	todo.Register(p.Sub("todo"))
	return p
}
```

`internal/store/todo.go`：

```go
// Package store 读写插件的全部持久化数据，不判断业务规则。
package store

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"

	"github.com/AlonaBot/AlonaBot/sdk/kv"
)

// Owner 标识待办的主人，同一用户在不同会话中的待办互不相通。
type Owner struct {
	Session string
	User    string
}

// Todo 是一条待办。
type Todo struct {
	Text string `json:"text"`
	Done bool   `json:"done"`
}

func todoKey(owner Owner) string {
	return "todo/" + url.PathEscape(owner.Session) + "/" + url.PathEscape(owner.User)
}

// SaveTodo 覆盖 owner 的待办。
func SaveTodo(ctx context.Context, owner Owner, todo Todo) error {
	value, err := json.Marshal(todo)
	if err != nil {
		return fmt.Errorf("encode todo: %w", err)
	}
	return kv.Set(ctx, todoKey(owner), value)
}

// LoadTodo 读取 owner 的待办，从未保存过时 ok 为 false。
func LoadTodo(ctx context.Context, owner Owner) (todo Todo, ok bool, err error) {
	value, ok, err := kv.Get(ctx, todoKey(owner))
	if err != nil || !ok {
		return Todo{}, false, err
	}
	if err := json.Unmarshal(value, &todo); err != nil {
		return Todo{}, false, fmt.Errorf("decode todo: %w", err)
	}
	return todo, true, nil
}
```

`internal/todo/todo.go`。提醒等其他功能需要当前待办时调用 `Current`，完成规则就只有这一份。

```go
package todo

import (
	"context"

	"example.com/alonabot-plugin-todo/internal/store"
)

// Current 返回 owner 尚未完成的待办，没有待办或已经完成时 ok 为 false。
func Current(ctx context.Context, owner store.Owner) (text string, ok bool, err error) {
	item, found, err := store.LoadTodo(ctx, owner)
	if err != nil || !found || item.Done {
		return "", false, err
	}
	return item.Text, true, nil
}

// Complete 把 owner 的当前待办标为完成，没有未完成的待办时返回 false 且不写入。
func Complete(ctx context.Context, owner store.Owner) (bool, error) {
	text, ok, err := Current(ctx, owner)
	if err != nil || !ok {
		return false, err
	}
	return true, store.SaveTodo(ctx, owner, store.Todo{Text: text, Done: true})
}
```

`internal/todo/handler.go`。`set` 只有保存和回复，直接调用 `store`。

```go
// Package todo 提供待办命令和待办的完成规则。
package todo

import (
	"example.com/alonabot-plugin-todo/internal/store"
	"github.com/AlonaBot/AlonaBot/sdk"
)

type setArgs struct {
	Text string `arg:"text,raw"`
}

// Register 登记待办命令。
func Register(s *sdk.SubPlugin) {
	group := s.Group("todo")
	group.Command("set").Description("Replace your current task").Handle(set)
	group.Command("show").Description("Show your current task").Handle(show)
	group.Command("done").Description("Finish your current task").Handle(done)
}

func ownerOf(c *sdk.CommandContext) store.Owner {
	return store.Owner{Session: c.Session(), User: c.User()}
}

func set(c *sdk.CommandContext, args setArgs) error {
	if err := store.SaveTodo(c, ownerOf(c), store.Todo{Text: args.Text}); err != nil {
		return err
	}
	return c.Reply(c.T("saved"))
}

func show(c *sdk.CommandContext) error {
	text, ok, err := Current(c, ownerOf(c))
	if err != nil {
		return err
	}
	if !ok {
		return c.Reply(c.T("empty"))
	}
	return c.Reply(text)
}

func done(c *sdk.CommandContext) error {
	ok, err := Complete(c, ownerOf(c))
	if err != nil {
		return err
	}
	if !ok {
		return c.Reply(c.T("empty"))
	}
	return c.Reply(c.T("done"))
}
```

将 `i18n/en-US.json` 改成 `{"messages":{"saved":"Saved","empty":"No task","done":"Done"}}`，`zh-CN.json` 改成 `{"messages":{"saved":"已保存","empty":"暂无待办","done":"已完成"}}`。保存成功而回复失败时，待办已经生效。不要把读取错误显示成“暂无待办”。

用下面的测试替换原 hello 测试 `plugin_test.go`。

```go
package plugin

import (
	"testing"

	"github.com/AlonaBot/AlonaBot/plugintest"
)

func TestTodo(t *testing.T) {
	h := plugintest.New(t).Plugin(New()).Start()
	alice := plugintest.User{ID: "alice"}
	room := plugintest.Group("room")
	h.Text(room, alice, "/todo set buy  milk").RequireReply(t, "Saved")
	h.Text(room, alice, "/todo show").RequireReply(t, "buy  milk")
	h.Text(room, plugintest.User{ID: "bob"}, "/todo show").RequireReply(t, "No task")
	h.Text(plugintest.Private(alice.ID), alice, "/todo show").RequireReply(t, "No task")
	h.Text(room, alice, "/todo done").RequireReply(t, "Done")
	h.Text(room, alice, "/todo show").RequireReply(t, "No task")
}
```

执行 `go test ./...`、`alonabot check .`、`alonabot test .`。用同一数据目录重启开发实例，验证同一身份与会话可以读回原文。只在新建的测试数据目录做清空演练。

## 让 Agent 查询静态帮助

用户询问“如何查看待办”时，提供只读帮助工具。将以下代码放到 `internal/help/tool.go`，包名为 `help`，导入 `github.com/AlonaBot/AlonaBot/sdk`、`github.com/AlonaBot/AlonaBot/sdk/permission/caller` 与 `github.com/AlonaBot/AlonaBot/sdk/tool`，在 `New` 调用 `help.Register(p.Sub("help"))`。工具返回结构化数据，未知主题由 `Found` 区分。无需读取真实用户的待办。

```go
type helpQuery struct {
	Topic string `json:"topic"`
}

type helpResult struct {
	Found   bool   `json:"found"`
	Command string `json:"command"`
}

func lookupHelp(_ *sdk.ToolContext, q helpQuery) (helpResult, error) {
	if q.Topic == "todo" {
		return helpResult{Found: true, Command: "/todo show"}, nil
	}
	return helpResult{}, nil
}

// Register 登记命令查询工具。
func Register(s *sdk.SubPlugin) {
	s.Tool("lookup_help").Description("Look up a command by topic").
		Effect(tool.ReadOnly).Permission(caller.ID("@agent")).Handle(lookupHelp)
}
```

核对工具注册及 `{"topic":"todo"}`、未知主题两种返回。涉及修改订阅时另设写工具，声明实际副作用、调用方及用户权限；要求确认的操作只在获准后执行。工具参数中的用户 ID 不能代替调用上下文的真实身份。
