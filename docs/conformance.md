# 一致性验收矩阵

本文件把 `docs/nextjs_parity.md` 的行为契约映射到具体测试，作为每次发布的验收清单。

## 自动化测试

| 范围 | 测试文件 | 覆盖点 |
| --- | --- | --- |
| 路由模式 | `packages/jaspr_next/test/core_test.dart` | 静态/动态/catch-all/可选 catch-all、优先级、路径构建、缓存失效 |
| 请求管线 | `packages/jaspr_next/test/behavior_test.dart` | 规范化、重定向/重写、中间件、API 方法、HEAD/OPTIONS、错误隔离、模板、平行 slot、拦截路由优先级、metadata 路由、流式 Suspense、PPR、dev reload |
| 数据与 Action | `packages/jaspr_next/test/data_actions_test.dart` | `cookies()`/`headers()`/`after()`、fetch 缓存、`unstableCache`、segment 配置、action body/origin/digest |
| 公共 API | `packages/jaspr_next/test/public_api_test.dart` | `Metadata`/`generateMetadata`、`Image`、`Script`、`redirect`/`notFound` |
| Pages Router | `packages/jaspr_next/test/pages_router_test.dart` | pages 路由、`_app`、数据函数、404、API、App Router 优先级 |
| i18n | `packages/jaspr_next/test/i18n_test.dart` | locale 检测、前缀模式、cookie、翻译、缓存/prerender 变体 |
| 中间件包 | `packages/jaspr_next_middleware/test/**` | `NextURL`、headers、cookies、matcher、`NextResponse` |
| 环境变量包 | `packages/jaspr_next_env/test/**` | dotenv 解析、展开、文件优先级、`env()` |
| CLI | `packages/jaspr_next_cli/test/**` | 扫描、代码生成、脚手架、Pages Router、平行/拦截路由 |
| ORM | `packages/jaspr_next_orm/test/**` | 查询、事务、迁移、错误映射（PostgreSQL） |
| 端到端示例 | `examples/blog/test/app_test.dart` | SSR、hydration 标记、软导航片段、action、缓存、ISR、i18n、metadata、client 组件 |

## 浏览器验收（手动/CI 可选）

在 `examples/blog` 启动 `dart run jaspr_next_cli dev`（或构建后启动）后检查：

1. 打开 `/about?q=hello`：Counter 与 RouterProbe 水合，`+` 可递增。
2. 点击 Blog：URL、标题和内容软导航更新，无整页刷新。
3. 点击文章：RouterProbe 的 pathname 与动态参数更新。
4. 浏览器后退：URL、query 与探针状态恢复。
5. `/todos` 提交表单：新 todo 出现；`window.jasprNext.invokeAction` 返回结果。
6. 禁用 JavaScript：页面仍可读，表单仍可原生 POST + 303。
7. dev 模式修改 Dart 文件：服务重启后浏览器自动 reload；运行时错误显示 overlay。
8. `curl -N` 请求启用 streaming 的页面：先收到 shell/fallback，再收到 Suspense chunk 和闭合标签。

## 当前已知缺口

- 软导航到包含新 `@client` island 的 segment 会重挂客户端根重新水合；已有 island 的本地状态会重置。
- deferred Suspense chunk 内的客户端组件不会原地水合。
- 拦截路由的弹窗关闭/保留源页面语义；平行路由 slot 的布局内独立 loading/状态保持。
- Pages Router `_document`、`getStaticPaths`/`fallback`、`next/router`、`next/head`。
- `next/font`、`next/dynamic`、图片内置优化端点、`basePath`/`assetPrefix`、rewrites 分阶段语义。
- 增量 HMR、编译错误 overlay、客户端 bundle 路由级拆分。
