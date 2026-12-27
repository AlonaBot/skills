---
name: alonabot-adapter
description: 为 AlonaBot v0.7.0 全自动接入聊天平台、修改、热开发调试、端到端联调或排查 Adapter 时使用，涵盖实例、事件与游标、媒体、发送编辑撤回、平台动作和扫码登录页面。
compatibility: AlonaBot 0.7.0；Go 1.27.1+，按工程 go.mod 选择工具链。
metadata:
  alonabot-version: "0.7.0"
  updated: "2026-12-27"
---

# 开发 AlonaBot Adapter

> AlonaBot 0.7.0 · 最后更新 2026-12-27

先选一条平台消息，明确机器人账号、发送者、会话和应答。只需给已有平台增加命令时用 `alonabot-plugin`。开发 Adapter 时配合 `alonabot-engineering`，把实例、入站、出站和平台客户端分开，给插件用的声明单独成包，优先验证一条消息往返与失败后的游标。单独安装时沿用项目规范，新工程默认 Google Go Style。

## 从空目录到第一个实例

1. 先核对[平台接入](https://alonabot.github.io/docs/develop/adapter)、平台官方文档与实际 SDK。新项目选最新稳定 Release 和配套 CLI，本文按 v0.7.0 验证。已有工程检查 `go list -m -json github.com/AlonaBot/AlonaBot` 的 Version、Replace 和 Dir。示例有出入时按锁定源码 `sdk/adapter` 和本地编译结果调整。
2. 在 Go module 外运行 `alonabot init alonabot-adapter-demo --role adapter --adapter-id demo`，进入目录。修改 module、`plugin.yaml` 的名称、作者、版本、说明和 `source`。商店包 ID 用 `alonabot-adapter-` 前缀。`role: adapter`，平台类型 `adapter_id` 与 `adapter.NewRegistry` 一致。编写 `adapter_config_schema.json` 前先速查锁定 SDK 的 `contracts/configschema/declaration.go`，善用 `secret`、`condition`（不同连接模式按需显示字段）、`obvious_hint` 等原生声明。检查父仓库与忽略规则，需要独立 Git 时 `git init -b main`，已有仓库按贡献指南开分支。
3. 保留生成的 `New() adapter.Adapter[*instance]`，替换 `Start(ctx *adapter.Context)` 的 Unsupported 占位。`Start` 用 `ctx.Config().Bind(&cfg)` 读取账号配置，验证平台账号，从 `ctx.Cursor` 恢复位置，启动接收并返回实例。`ctx` 的取消只属于启动阶段，接收协程使用自己的上下文。连不上平台时返回 `errcode.Unavailable`，Core 会自动重试，凭据错误用其他错误码。`Account()` 返回平台核实的身份。一个进程可有多个实例，连接、游标、取消与等待均归各自实例。启动中途失败要释放已经打开的资源。`Stop(ctx)` 取消接收、解除阻塞并等待读取退出。不要让一个账号停止时关掉其他账号。
4. 按[模拟收发与回执](references/messages.md)验证私聊往返，再逐项增加群聊、媒体和实际需要的能力。自定义事件、动作、权限、登录页面与故障定位见[能力与排障](references/integration.md)。

## 验证、热开发联调和交付

完整本地验收时在组件根目录跑通 `go test ./...`（并发加 `-race`）、`alonabot check .`、`alonabot test .`、`alonabot build .`（CLI 离线激活按零账号实例运行）。调试默认采用热开发模式：`alonabot run . <配套插件目录...> --data-dir <dir> --log-level debug`（`--reload=true` 同时支持源码重建与 `core_config.json` 中单实例配置变更热重启；复用用户已有 Core 数据目录时注意 `core.lock` 交接）。

发布官方 Adapter 时核对目标仓的发布工作流。五平台归档验证、质量检查和草稿就绪后，等待指定维护者本人在 `release-approval` 批准。分别记录归档检查、本机启用和真实平台往返结果。

本地离线与模拟往返通过后，**只询问用户一次**是否开启真实平台联调：不做则跳过；同意则按[能力与排障](references/integration.md)静默探测可用工具（测试号/协议 API → 网页版 IM 浏览器 → 找不到网页直接用桌面客户端 Computer Use 截屏验真，不反复打扰 → 无自动入站工具时单次提示），结合 `alonabot adapter instance list`、`alonabot adapter actions <instance>`、`alonabot adapter call` 与 `alonabot logs --follow` 验证收消息、回到原会话、真实渲染、断线续接和停机无新投递；调用出站操作前核实副作用。

README 写清账号权限、配置、平台限制、数据恢复和验证过的平台。按实际仓库规范提交，例如 `fix(cursor): 重连后从已保存的位置恢复`。PR 分列已验证内容、遗留问题与风险。维护 Keep a Changelog 的 `Unreleased`，发行时移到对应日期版本，核对 `source`、清单版本和 `v` 标签。在 `alonabot pack . --target linux/amd64 --out bin` 后检查归档，按[发布流程](https://alonabot.github.io/docs/advanced/publish)验证安装、授权发布和商店收录。各目标单独核实，CLI 初始化工程自行配置发布流程。升级前备份实例配置和游标，用副本验证旧账号恢复。提交、推送、PR、合并与发布按授权执行。
