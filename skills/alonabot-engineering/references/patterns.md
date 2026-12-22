# 按变化选择解耦办法

先写出已经发生的变化，再查表。变化还没发生时写最直接的代码，等第二种情况出现再改。每种办法都要付出多读一层的代价，条件不满足就不用。

| 已经发生的变化 | 办法 |
| --- | --- |
| 多家服务做同一件事，请求和解析各不相同 | [策略](#策略) |
| 由配置决定用哪个实现 | [工厂函数](#工厂函数) |
| 外部数据的格式和自己的业务类型不同 | [适配器](#适配器) |
| 完成一件事要按顺序调用对方好几个接口 | [外观](#外观) |
| 每次调用都要加同一项处理，如限流 | [装饰器](#装饰器) |
| 检查或处理步骤因订阅、用户而增减 | [责任链](#责任链) |
| 状态超过三种，只有部分变化合法 | [状态机](#状态机) |
| 一件事完成后，别的插件要跟着反应 | [发布订阅](#发布订阅) |
| 操作要排队执行，重启后继续 | [任务表](#任务表) |
| 流程固定，只有个别步骤不同 | [传入函数](#传入函数) |

## 策略

搜索流程固定，各家服务只有请求和解析不同。接口由使用它的流程定义，只列流程要用的方法。

```go
// searcher 是搜索流程对一家服务的全部要求。
type searcher interface {
	request(ctx context.Context, query string) (*http.Request, error)
	decode(body io.Reader) ([]Result, error)
}

func search(ctx context.Context, client *http.Client, service searcher, query string) ([]Result, error) {
	req, err := service.request(ctx, query)
	if err != nil {
		return nil, fmt.Errorf("build search request: %w", err)
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("search: HTTP %d", resp.StatusCode)
	}
	return service.decode(resp.Body)
}
```

新增一家服务只加一个实现文件，`search` 不变。完整例子见 [alonabot-plugin-websearch](https://github.com/AlonaBot/alonabot-plugin-websearch) 的 `internal/search`。

**不用的情况**：只接一家服务，或几家只有地址和密钥不同，这时传参数即可。

## 工厂函数

把“配置值对应哪个实现”集中在一处，其余代码只见到接口。

```go
func newSearcher(provider, key string) (searcher, error) {
	switch provider {
	case "tavily":
		return tavily{key: key}, nil
	case "serper":
		return serper{key: key}, nil
	default:
		return nil, fmt.Errorf("unknown search provider %q", provider)
	}
}
```

未知值返回错误，让用户看到配置写错了。

**不用的情况**：只有一个实现。也不要让各实现在 `init` 里登记到全局表，那样读者找不到有哪些选项。

## 适配器

外部数据在进入业务前转成自己的类型，对方改字段时只改这里。

```go
// Push 是业务使用的推送事件。
type Push struct {
	Repo   string
	Branch string
}

// decodePush 把 GitHub 的 push 通知转成 Push，不是分支推送时返回错误。
func decodePush(raw []byte) (Push, error) {
	var payload struct {
		Ref        string `json:"ref"`
		Repository struct {
			FullName string `json:"full_name"`
		} `json:"repository"`
	}
	if err := json.Unmarshal(raw, &payload); err != nil {
		return Push{}, fmt.Errorf("decode push: %w", err)
	}
	branch, ok := strings.CutPrefix(payload.Ref, "refs/heads/")
	if !ok {
		return Push{}, fmt.Errorf("decode push: ref %q is not a branch", payload.Ref)
	}
	return Push{Repo: payload.Repository.FullName, Branch: branch}, nil
}
```

**不用的情况**：两边字段完全一致且都由自己维护，直接共用一个类型。

## 外观

对方要求先申请、再上传、最后确认。把顺序和清理收进一个方法，调用方只关心“传一个文件，得到地址”。

```go
// Upload 上传文件并返回访问地址。
// 上传内容失败时会取消本次申请，取消失败的原因一并返回。
func (c *Client) Upload(ctx context.Context, name string, body io.Reader) (string, error) {
	id, err := c.createUpload(ctx, name)
	if err != nil {
		return "", err
	}
	if err := c.sendContent(ctx, id, body); err != nil {
		return "", errors.Join(err, c.cancelUpload(context.WithoutCancel(ctx), id))
	}
	return c.finishUpload(ctx, id)
}
```

**不用的情况**：对方一次请求就能完成，外面再包一层只是改了名字。

## 装饰器

用同样的接口包住原对象，调用方不知道多了一层。平台文档规定了请求间隔时，把限流放进 `http.RoundTripper`，所有请求自动遵守。

```go
// spacedTransport 让相邻两次请求的开始时间至少相隔 gap。
type spacedTransport struct {
	next http.RoundTripper
	gap  time.Duration

	mu   sync.Mutex
	free time.Time // 下一次请求最早的开始时间，由 mu 保护
}

func (t *spacedTransport) RoundTrip(req *http.Request) (*http.Response, error) {
	t.mu.Lock()
	start := time.Now()
	if t.free.After(start) {
		start = t.free
	}
	t.free = start.Add(t.gap)
	t.mu.Unlock()

	select {
	case <-time.After(time.Until(start)):
		return t.next.RoundTrip(req)
	case <-req.Context().Done():
		if req.Body != nil {
			req.Body.Close() // RoundTripper 约定出错时也要关闭请求体
		}
		return nil, req.Context().Err()
	}
}
```

在 `New` 里用 `&http.Client{Transport: &spacedTransport{next: http.DefaultTransport, gap: time.Second}}` 创建一次并共用。

**不用的情况**：只有一处调用需要，直接写在那里。包到第三层还看不出请求经过了什么时，合并它们。

## 责任链

每条订阅启用的条件不同，按订阅组出要执行的检查，执行处不关心有几个。

```go
type rule func(Article) bool

// rulesFor 返回 sub 启用的全部过滤条件，没有条件时返回空列表。
func rulesFor(sub Subscription) []rule {
	var rules []rule
	if len(sub.Keywords) > 0 {
		rules = append(rules, func(a Article) bool { return matchesTitle(a.Title, sub.Keywords) })
	}
	if sub.Author != "" {
		rules = append(rules, func(a Article) bool { return a.Author == sub.Author })
	}
	return rules
}

// accepts 判断文章是否满足全部条件。
func accepts(article Article, rules []rule) bool {
	for _, allow := range rules {
		if !allow(article) {
			return false
		}
	}
	return true
}
```

**不用的情况**：步骤固定、每次都执行，按顺序调用函数更容易读。消息命令的前置条件用 SDK 的 `Rule` 和 `Permission`，不用自己再搭一条链。

## 状态机

把合法的变化列成一张表，非法变化在一个地方被拒绝。

```go
type Status string

const (
	Pending   Status = "pending"
	Sending   Status = "sending"
	Delivered Status = "delivered"
	Unknown   Status = "unknown" // 平台没有明确答复，核对后才能决定是否重发
)

var allowed = map[Status][]Status{
	Pending: {Sending},
	Sending: {Delivered, Unknown, Pending},
	Unknown: {Delivered, Pending},
}

// Move 改变投递状态，不允许的变化返回错误且状态不变。
func (d *Delivery) Move(to Status) error {
	if !slices.Contains(allowed[d.Status], to) {
		return fmt.Errorf("delivery %d: cannot move from %s to %s", d.ID, d.Status, to)
	}
	d.Status = to
	return nil
}
```

**不用的情况**：只有“开、关”两种状态，用布尔值。

## 发布订阅

发布方只宣布事实，不知道谁在听。声明放在双方都能导入的公开包里。

```go
// TodoCompleted 表示一条待办已经保存为完成。
type TodoCompleted struct {
	Session string `json:"session"`
	Text    string `json:"text"`
}

var Completed = pubsub.Topic[TodoCompleted]("alonabot-plugin-todo/completed")

// announce 在完成状态保存后调用，返回错误时待办仍然是已完成。
func announce(ctx context.Context, session, text string) error {
	_, err := Completed.Publish(ctx, TodoCompleted{Session: session, Text: text})
	return err
}
```

**不用的情况**：同一插件内的功能直接调用函数，顺序和错误都看得见。必须知道对方是否成功时用 RPC，广播可能丢失。

## 任务表

收到请求时只保存“要做什么”，由定时任务逐条执行。每条记录要带齐重启后重新执行所需的数据。

```go
// Job 是一条待发送的通知。
type Job struct {
	ID      int64
	Session string
	Text    string
}

// deliverNext 发送最早的一条通知。
// 发送后、标记完成前中断时，重启后会再次发送同一条。
func deliverNext(c *sdk.TaskContext) error {
	job, ok, err := store.NextJob(c)
	if err != nil || !ok {
		return err
	}
	if err := send.SendText(c, job.Session, job.Text); err != nil {
		return err
	}
	return store.FinishJob(c, job.ID)
}
```

同一条失败时怎么处理，按 `runtime.md` 的“调用失败和部分成功”决定，不要默认重发。完整例子见 [alonabot-plugin-github-cards](https://github.com/FlanChanXwO/alonabot-plugin-github-cards) 的 Webhook 队列。

**不用的情况**：操作很快，失败后用户会自己再试一次，直接执行。

## 传入函数

翻页流程固定，每个平台取一页的方式不同。把不同的步骤作为参数，代替用嵌入结构体模仿的继承。

```go
// eachPage 从头依次读取每一页并交给 handle，直到没有下一页。
// 任何一步失败都立即返回，之前已经交给 handle 的页不会撤销。
func eachPage(
	ctx context.Context,
	fetch func(ctx context.Context, cursor string) (articles []Article, next string, err error),
	handle func([]Article) error,
) error {
	cursor := ""
	for {
		articles, next, err := fetch(ctx, cursor)
		if err != nil {
			return fmt.Errorf("read page %q: %w", cursor, err)
		}
		if err := handle(articles); err != nil {
			return err
		}
		if next == "" {
			return nil
		}
		cursor = next
	}
}
```

**不用的情况**：需要传三个以上相关函数时，它们已经是一个接口，改用策略。

## 其他经典模式

| 模式 | 在组件里的写法 |
| --- | --- |
| 单例 | 不用。`New` 创建一次并传给使用者，见 `design.md` 的“依赖从 New 传入” |
| 建造者 | 普通数据直接写结构体字面量。SDK 的链式注册已经是建造者 |
| 抽象工厂 | 用返回接口的工厂函数 |
| 观察者 | 跨插件用发布订阅，插件内直接调用 |
| 命令 | 需要保存和恢复时用任务表，否则传函数 |
| 模板方法 | 传入函数或策略 |
| 迭代器 | `range`，需要惰性读取时返回 `iter.Seq2` |
| 访问者 | 对类型写 `switch`，例如遍历 `message.Chain` |
| 中介者 | 由功能包的业务文件协调 |
| 备忘录 | 数据库事务，或修改前保留旧值 |
| 原型 | 写明复制深度的 `Clone` 方法 |
| 桥接、组合、享元、代理 | 先用小接口和普通结构体。确有对应结构时再引入 |

代码注释写它解决的业务问题，类型按职责命名，例如 `searcher`、`rule`，不写 `SearchStrategy`、`RuleChainManager`。
