# 开发 AlonaBot WebUI 组件

> AlonaBot 0.7.0 · 最后更新 2026-12-26

`role: webui` 是 AlonaBot 的管理控制台组件。Core 负责提供 `/api/v1/*` 管理接口、`/api/auth/*` 认证与插件扩展页代理；WebUI 负责将这些能力组织为可交互的管理界面。若只需为单个插件提供专属管理视图，优先在插件自身的 `plugin.yaml` 声明 `pages` 扩展页，而不是定制整套 WebUI。

## 1. 形态选择与清单声明

在 Go module 外用脚手架创建基础工程，或参考官方 [alonabot-webui](https://github.com/AlonaBot/alonabot-webui)：

```fish
alonabot init alonabot-webui-custom --role webui
```

`plugin.yaml` 必须声明 `role: webui`、静态资源目录 `assets` 与兼容的 Admin API 主版本范围（AlonaBot v0.7.0 为 `3`）：

```yaml
id: alonabot-webui-custom
name: Custom WebUI
version: 0.1.0
author: YourName
role: webui
description: Custom admin console for AlonaBot.
source: github.com/owner/alonabot-webui-custom
icon: assets/icons/webui.svg
assets: dist
admin_api_min_major: 3
admin_api_max_major: 3
```

WebUI 有两种形态：
- **纯静态 WebUI**：不含 Go 源码，`assets` 指向构建产物目录（如 `dist` 或 `assets`）。Core 启动时直接挂载静态文件并处理 gzip 压缩、条件缓存与 SPA 路由，开发与维护成本最低。
- **带 Go 后台的 WebUI**：除静态资源外还包含 `package plugin`，通过 `sdk/web` 在 `/plugins/<id>/*` 提供聚合统计、商店缓存或偏好持久化等轻量后台路由（如官方 WebUI 的 `/stats`、`/users`、`/store`、`/changelog/seen`）。只在确实需要服务端聚合或持久化时采用。

## 2. Admin API 契约要点（v0.7.0）

详细端点清单见锁定 SDK 的 `docs/reference/management/api.md` 及各子文档，开发前先核对：

- **前缀与版本**：管理接口固定前缀 `/api/v1`，认证接口为 `/api/auth/`；`admin_api_major`（当前为 `3`）仅用于兼容性校验，不体现在路径前缀中。
- **统一错误体**：JSON 管理接口错误返回 `{"code":"...","safe_message":"..."}`，其中 400 为参数错、401 未登录、403 权限不足、404 不存在、409 冲突或陈旧配置、412 前置条件不满足或 GitHub 令牌无效、429 限流（带 `retry_at`）。认证接口错误为纯文本。
- **409 二次确认流**：高风险写操作返回 HTTP 409 与 `{"affected":["..."]}`，界面必须展示受影响对象并在管理员确认后携带 `confirm: true`（安装请求按接口要求填对应字段）重发。
- **插件扩展页加载**：不要在通用 WebUI 中硬编码特定插件或特定官方 Agent 的业务页面；扩展页通过 Core 提供的 `/plugin-pages/<plugin_id>/...` 契约动态挂载，用量统计（`/usage`）与执行任务列表面向全部组件开放。

## 3. 双路径热开发

1. **SPA 前端工程（如 React + Vite + TypeScript）**：
   - 保持本机 Core 运行（可直接复用用户运行中的 Core，无需重启）。
   - 前端 DevServer 代理 `/api`、`/plugins`、`/plugin-pages` 到本机 Core；因 Core 按 `base_url` 校验 `Host` 与 `Origin`，代理必须开启 `changeOrigin: true` 并将请求头 `origin` 改写为 Core 地址：

   ```ts
   const core = 'http://127.0.0.1:7650';
   const forward = { target: core, changeOrigin: true, headers: { origin: core } };
   export default defineConfig({
     server: { proxy: { '/api': forward, '/plugins': forward, '/plugin-pages': forward } },
   });
   ```

   - 若同时修改 WebUI 自带 Go 后台，则由 `alonabot run <webui-dir> --data-dir <dir>` 自动热重载 Go 进程，Vite 继续代理到该 Core 端口。
2. **纯静态 WebUI（无打包器）**：直接执行 `alonabot run <webui-dir> --data-dir <dir>`，Core 通过 `os.DirFS` 直接挂载 `assets` 目录提供文件。

## 4. 构建、浏览器验真与打包

1. **前端静态检查与构建**：按工程脚本运行类型检查、Lint、单测与生产构建（如 `npm run typecheck && npm run lint && npm run test && npm run build`），确认 `plugin.yaml` 指向的 `assets` 目录（如 `dist/`）已刷新且包含入口文件。
2. **归档与清单校验**：必须先完成前端构建，再执行 `alonabot check .`、`alonabot test .`（含 Go 后台时）与 `alonabot pack . --out bin`，用 `tar -tzf` 核对压缩包内同时包含 `plugin.yaml`、`assets` 静态产物（以及可选二进制）。
3. **浏览器自动化真实联调**：按[全自动化开发、热调试与真实联调](autopilot-e2e.md)执行——询问用户一次是否做真实联调；同意后用 Playwright / Browser MCP 打开 DevServer 或 Core 地址，验证登录流（含未开启 TOTP 时不误展示二次验证码框）、核心交互、SSE 实时日志/遥测、Console 零报错、Network 无异常 `4xx`/`5xx`，并截屏核对页面布局与窄屏适配。
