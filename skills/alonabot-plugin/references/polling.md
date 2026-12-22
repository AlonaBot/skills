# 验证 RSS 轮询与去重

目标是同一篇文章连续出现两次时只通知一次。下面是单源、单目标、只推送最新标题的练习。源由本地测试服务提供，约定 RSS 2.0 按新到旧排列，首条有稳定 GUID，首次检查即推送。多条补发和多个订阅需要按源及目标分开保存进度，按时间顺序处理未读条目。

下载解析、进度保存和推送顺序各自会变，所以分到三个文件。换成 Atom 只改 `feed.go`，改存数据库表只改 `store`，调整推送时机只改 `task.go`。示例沿用待办工程的 module 路径。

`internal/feed/feed.go` 下载并解析，不知道进度和会话。解析接收 `io.Reader`，可以用字符串直接测试。

```go
package feed

import (
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net/http"
)

type entry struct {
	ID    string `xml:"guid"`
	Title string `xml:"title"`
}

// fetchLatest 下载订阅源并返回最新条目，源中没有条目时 ok 为 false。
func fetchLatest(ctx context.Context, client *http.Client, feedURL string) (latest entry, ok bool, err error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, feedURL, nil)
	if err != nil {
		return entry{}, false, err
	}
	resp, err := client.Do(req)
	if err != nil {
		return entry{}, false, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return entry{}, false, fmt.Errorf("fetch feed: HTTP %d", resp.StatusCode)
	}
	return parseLatest(resp.Body)
}

// parseLatest 解析按新到旧排列的 RSS 2.0，首条缺少 GUID 或标题时返回错误。
func parseLatest(r io.Reader) (latest entry, ok bool, err error) {
	var document struct {
		Items []entry `xml:"channel>item"`
	}
	if err := xml.NewDecoder(r).Decode(&document); err != nil {
		return entry{}, false, fmt.Errorf("parse feed: %w", err)
	}
	if len(document.Items) == 0 {
		return entry{}, false, nil
	}
	latest = document.Items[0]
	if latest.ID == "" || latest.Title == "" {
		return entry{}, false, errors.New("missing feed item guid or title")
	}
	return latest, true, nil
}
```

`internal/store/feed.go` 保存进度。

```go
package store

import (
	"context"

	"github.com/AlonaBot/AlonaBot/sdk/kv"
)

const lastEntryKey = "feed/latest"

// LastEntryID 返回最近一次已推送条目的 GUID，从未推送过时返回空字符串。
func LastEntryID(ctx context.Context) (string, error) {
	value, _, err := kv.Get(ctx, lastEntryKey)
	return string(value), err
}

// SaveLastEntryID 记录已推送条目的 GUID。
func SaveLastEntryID(ctx context.Context, id string) error {
	return kv.Set(ctx, lastEntryKey, []byte(id))
}
```

`internal/feed/task.go` 登记任务，决定何时推送、先发送还是先保存。

```go
// Package feed 定时检查订阅源并推送最新标题。
package feed

import (
	"net/http"
	"time"

	"example.com/alonabot-plugin-todo/internal/store"
	"github.com/AlonaBot/AlonaBot/sdk"
	"github.com/AlonaBot/AlonaBot/sdk/send"
)

const pollInterval = 10 * time.Minute

// Register 登记轮询任务，client 由调用方创建并可与其他功能共用。
func Register(s *sdk.SubPlugin, client *http.Client) {
	s.Every("poll", pollInterval).Handle(func(c *sdk.TaskContext) error {
		return push(c, client, c.Config().String("feed_url"), c.Config().String("feed_session"))
	})
}

// push 把尚未推送过的最新条目发到 session，feedURL 或 session 未配置时不做任何事。
// 先发送再保存进度，保存失败时返回错误，下次轮询会重复推送同一条。
func push(c *sdk.TaskContext, client *http.Client, feedURL, session string) error {
	if feedURL == "" || session == "" {
		return nil
	}
	latest, ok, err := fetchLatest(c, client, feedURL)
	if err != nil || !ok {
		return err
	}
	last, err := store.LastEntryID(c)
	if err != nil || last == latest.ID {
		return err
	}
	if err := send.SendText(c, session, latest.Title); err != nil {
		return err
	}
	return store.SaveLastEntryID(c, latest.ID)
}
```

在 `New` 中调用 `feed.Register(p.Sub("feed"), &http.Client{})`。`New` 执行时还读不到配置，所以地址和会话在任务回调里取。在 `plugin_config_schema.json` 声明这两项：

```json
{
  "feed_url": {"type": "string", "description": "RSS feed URL", "default": ""},
  "feed_session": {"type": "string", "description": "Chat session that receives updates", "default": ""}
}
```

需要让用户在聊天里订阅时，改由命令把 `c.Session()` 和地址存进 `store`。普通用户提供任意网址时需限定允许访问的来源和重定向目标，避免访问内网。上面的代码仅适用于受信任的固定源。

用 `httptest.NewServer` 返回 `<rss><channel><item><guid>42</guid><title>News</title></item></channel></rss>`。测试中用 `plugintest.New(t).Plugin(p).Config(p, settings).Start()` 启动，`settings` 是把 `feed_url` 设为 `server.URL`、`feed_session` 设为 `test:private:alice` 的 JSON。用 `h.Trigger(p, "poll")` 触发两次，每次核对 `Outcomes`。在此只有一个任务的独立 Harness 内，用 `r := h.Trigger(p, "poll")` 后执行 `r.Sends = append(r.Sends, h.TakeBackgroundSends()...)`，再对首次调用执行 `r.RequireReply(t, "News")`，第二次检查零发送。v0.6.1 的主动推送可能归入后台，多个后台任务共用 Harness 时还需按目标和内容区分。再让源返回 HTTP 503，检查错误可见、进度未变。

此例按顺序触发。若多次轮询可能重叠，应按订阅串行处理。需要恢复物理发送结果时改用 `send.Send`，持久化已确认回执并据平台能力核对未知结果。见[定时任务](https://alonabot.github.io/docs/advanced/schedule)。
