# 验证 RSS 轮询与去重

目标是同一篇文章连续出现两次时只通知一次。下面是单源、单目标、只推送最新标题的练习。源由本地测试服务提供，约定 RSS 2.0 按新到旧排列，首条有稳定 GUID，首次检查即推送。多条补发和多个订阅需要按源及目标分开保存进度，按时间顺序处理未读条目。

将以下函数放入模板的 `poll.go`，在 `New` 中调用 `registerPoll(p, client, feedURL, sid, interval)`。实际工程从已验证的配置和订阅读取参数，配置只在启动后可用时改在任务回调中取值。`sid` 来自订阅命令的 `c.Session()`，普通用户提供任意网址时需限定允许访问的来源和重定向目标，避免访问内网。下面仅适用于受信任的固定源。

```go
package plugin

import (
	"encoding/xml"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/AlonaBot/AlonaBot/sdk"
	"github.com/AlonaBot/AlonaBot/sdk/kv"
	"github.com/AlonaBot/AlonaBot/sdk/send"
)

func registerPoll(p *sdk.Plugin, client *http.Client, feedURL, sid string, interval time.Duration) {
	p.Every("poll", interval).Handle(func(c *sdk.TaskContext) error {
		req, err := http.NewRequestWithContext(c, http.MethodGet, feedURL, nil)
		if err != nil {
			return err
		}
		resp, err := client.Do(req)
		if err != nil {
			return err
		}
		defer resp.Body.Close()
		if resp.StatusCode != http.StatusOK {
			return fmt.Errorf("fetch feed: HTTP %d", resp.StatusCode)
		}
		var feed struct {
			Items []struct {
				ID    string `xml:"guid"`
				Title string `xml:"title"`
			} `xml:"channel>item"`
		}
		if err := xml.NewDecoder(resp.Body).Decode(&feed); err != nil {
			return err
		}
		if len(feed.Items) == 0 {
			return nil
		}
		latest := feed.Items[0]
		if latest.ID == "" || latest.Title == "" {
			return errors.New("missing feed item guid or title")
		}
		const key = "feed/latest"
		last, ok, err := kv.Get(c, key)
		if err != nil {
			return err
		}
		if ok && string(last) == latest.ID {
			return nil
		}
		if err := send.SendText(c, sid, latest.Title); err != nil {
			return err
		}
		return kv.Set(c, key, []byte(latest.ID))
	})
}
```

用 `httptest.NewServer` 返回 `<rss><channel><item><guid>42</guid><title>News</title></item></channel></rss>`。测试中在 `p := New()` 后、`Start()` 前登记一次任务，传入 `server.Client()`、`server.URL`、测试会话 SID 和 `time.Hour`。用 `h.Trigger(p, "poll")` 触发两次，每次核对 `Outcomes`。在此只有一个任务的独立 Harness 内，用 `r := h.Trigger(p, "poll")` 后执行 `r.Sends = append(r.Sends, h.TakeBackgroundSends()...)`，再对首次调用执行 `r.RequireReply(t, "News")`，第二次检查零发送。v0.6.1 的主动推送可能归入后台，多个后台任务共用 Harness 时还需按目标和内容区分。再让源返回 HTTP 503，检查错误可见、游标未变。

此例按顺序触发。若多次轮询可能重叠，应按订阅串行处理。消息送达后游标写入失败仍可能重复；需要恢复物理发送结果时改用 `send.Send`，持久化已确认回执并据平台能力核对未知结果。见[定时任务](https://alonabot.github.io/docs/advanced/schedule)。
