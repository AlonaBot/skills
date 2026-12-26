# 一条测试要能指出一个用户可见的回归

先读已有用例，再写下“改错哪一行会让谁遇到什么问题”。已有断言能发现时直接复用。一次性探针留在临时工程。长期保留能保护行为的测试，尤其是用户隔离、权限、升级数据和失败后的副作用。

## 同一需求的两种验证

反例：Mock 命令注册器，断言 `.Menu()`、`.Handle()` 和数据库方法依次调用，再测 getter。即使命令路由拼错或没有发出回复，这些测试也可能通过。

对模板项目用 `testing` 和 `github.com/AlonaBot/AlonaBot/plugintest`。一条检查覆盖真实 Core、命令分派、翻译、回复数量和内容。

```go
func TestHello(t *testing.T) {
	h := plugintest.New(t).Plugin(New()).Start()
	user := plugintest.User{ID: "alice"}
	h.Text(plugintest.Private(user.ID), user, "/hello").RequireReply(t, "Hello AlonaBot")
}
```

| 变更 | 能区分正确和错误的观察 | 可省略的工作 |
| --- | --- | --- |
| 文案 | 更新已有回复预期，检查翻译键 | 为每个翻译再建一套 Core |
| 关键词 | 命中与未命中，检查后者没有发送 | 重测 Go 子串函数 |
| 权限 | 普通用户被拒且状态未改，管理员成功 | 仅断言注册了权限 |
| 会话状态 | 同群不同用户、同人不同会话读回各自值 | 每层都造一个存储 Mock |
| 升级 | 用旧数据升级、重启并读回，失败时仍可恢复 | 只测空库建表 |
| 周期推送 | `h.Trigger(p, "poll")` 两次，同一条目只推一次 | 用 `time.Sleep` 猜调度时机 |
| 外部依赖 | `httptest` 模拟非成功响应，断言游标未推进 | 在常规测试依赖真实账号 |

纯解析、排序或过滤有多个业务分支时直接测函数。少数关键路径做集成验证。`go test -race ./...` 用于并发路径，`alonabot check .` 查工程声明，`alonabot test .` 查离线加载，平台联调另记账号范围和实际结果。失败后先定位最小复现，修复后重跑相关路径。

## 四层验证路径与诚实汇报

按改动风险自下而上选取覆盖层，交接报告必须如实区分实际跑过的层级：

1. **单元与静态检查**：`go test` / `go vet` / 前端 `typecheck`、`lint`、`vitest`，低成本锁定业务分支和类型契约。
2. **离线与 Core 级调试**：`alonabot check .`、`alonabot test .`、`alonabot build .`，以及 `alonabot run --console` 或 `POST /api/v1/debug/events` 注入事件校验回复。
3. **热开发本地闭环**：`alonabot run .`（默认 `--reload=true`）或 SPA WebUI 的 Vite 代理 HMR，配合 `alonabot logs --follow` 快速回归。
4. **真实联调（Live E2E）**：用户同意后，通过浏览器自动化（WebUI/扩展页：登录、Console/Network 零错、截图）或聊天平台链路（测试号/协议 API → 网页版 IM → 直连桌面客户端 Computer Use 截屏）核对真实渲染与交互。未执行真实联调时明确写“未运行真实联调”，绝不把模拟或离线结果表述为实机效果。

## 交付前逆向审查

从用户看到的回复追到入口，能否删掉中途只转发的函数？逐项看新增依赖、接口、配置、后台任务和测试，找出它防止的具体故障。再看 diff 中删除的检查是否仍由上游负责，回执、错误、历史数据和权限是否保全。删除无效部分后重跑受影响的检查。审查意见例：“`delivery.go` 的批次循环在第三条失败后仍保存末尾位置，重启将漏发。只保存连续成功的位置，用第二条失败的批次复现。”
