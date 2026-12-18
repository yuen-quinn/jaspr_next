# Next.js 兼容性矩阵

本文件记录 `jaspr_next` 对 Next.js 的 1:1 兼容目标与当前状态，作为实现和验收的基线。

状态说明：

- **已完成**：行为、文件约定与 HTTP/导航语义已对齐并有测试覆盖。
- **部分**：已有基础实现，但与 Next.js 语义存在已知差异。
- **待实现**：尚未实现或仅为占位。
- **不适用**：与 Dart/Jaspr 技术栈无关或明确不计划复刻的内部实现（例如 React RSC wire protocol、字节级 HTML 一致性）。

“1:1”验收标准是**外部可观察行为等价**：相同的目录约定、URL、HTTP 状态/头/流式输出、缓存与再验证语义、导航/滚动行为以及公共 API 形状；不要求内部实现或 HTML 字节级一致。

## 1. App Router 文件约定

| 约定 | 状态 | 说明 |
| --- | --- | --- |
| `page.dart` | 已完成 | `PageModule(load: ...)`，SSR + 数据加载 |
| `layout.dart` | 已完成 | 嵌套布局、`load()` 与页面并发、布局跨软导航保持 |
| `loading.dart` | 部分 | 已扫描并注册链路中每一级的 loading 模板；流式 Suspense 边界待 M4 |
| `error.dart` | 部分 | 服务端错误边界 + `errorResetButton` 客户端重试；完整客户端错误边界待 M3 |
| `not_found.dart` | 已完成 | 路由段最近祖先 not-found |
| `global-error.dart` | 部分 | 根级错误边界无 layout 渲染与 reset 按钮已支持；客户端错误边界待 M3 |
| `template.dart` | 部分 | 扫描/渲染顺序与 SSR 标记已完成；软导航重挂载待 M3 客户端路由 |
| `default.dart` | 已完成 | `@slot/default.dart` 作为未匹配平行路由的回退 |
| `route.dart`（Route Handler） | 部分 | 支持常用 HTTP 方法、GET 自动 HEAD、自动 OPTIONS/Allow；流式响应待 M4 |
| 路由组 `(group)` | 已完成 | 不影响 URL |
| 私有目录 `_folder` | 已完成 | 不参与路由 |
| 动态段 `[slug]` | 已完成 | |
| Catch-all `[...slug]` | 已完成 | |
| 可选 catch-all `[[...slug]]` | 已完成 | 匹配、构建与 typed route paths 支持 |
| 平行路由 `@slot` | 部分 | 扫描/匹配/默认回退、`ctx.slot(name)` 与软导航 slot 替换已完成；布局内独立 loading/状态保持待完善 |
| 拦截路由 `(.)`/`(..)`/`(...)` | 部分 | URL 解析、硬加载优先级与基于来源路径的软导航拦截已完成；弹窗关闭/保留源页面语义待完善 |
| `middleware.dart` | 部分 | matcher、next/rewrite/redirect/json、cookies/headers 已实现；完整 Next 运行时语义待补（M6） |

## 2. 渲染与客户端

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| Server Components（默认服务端渲染） | 已完成 | Jaspr 服务端组件模型 |
| Client Components（`@client`） | 已完成 | Jaspr 0.24 `@client`，`jaspr_next codegen` 生成 server sources，`jaspr_builder` 生成 options |
| 客户端编译与资源分发 | 已完成 | `jaspr_next dev/build` 运行 `build_runner` 并编译 `lib/main.client.dart` 为 `main.client.dart.js`（含 deferred chunk），随 `web/` 提供 |
| 客户端水合 | 已完成 | 首次加载水合；软导航新增 island 通过重挂客户端根完成水合（已有 island 状态会重置） |
| Server -> Client props 序列化 | 部分 | 基础 JSON 类型与 `@encoder`/`@decoder` 由 Jaspr 支持；错误诊断与扩展类型约定待补 |
| 服务端组件作为 children 传入客户端组件 | 已完成 | Jaspr slot / `ComponentMount` |
| 客户端路由运行时 | 部分 | Jaspr 客户端路由已接管软导航、hooks、Link、prefetch、router cache、history/scroll、loading、action 表单、错误重试与新 island 水合；拦截路由弹窗、平行路由独立更新待完善 |
| 软导航 / loading 骨架 | 部分 | 有客户端入口时由 Jaspr 客户端运行时接管；无客户端入口时保留原生 JS 运行时 |
| 流式 SSR / Suspense | 部分 | `JasprNextConfig.streaming` + `Suspense` 已实现 shell 先发、乱序/嵌套边界后续分块；deferred chunk 内客户端组件水合待完善 |
| Partial Prerendering (PPR) | 部分 | `PrerenderConfig(partial: true)` 存储静态 shell，请求时流式渲染 Suspense 动态洞；shell 再生成/复杂缓存语义待完善 |
| 客户端错误边界 / 恢复 | 部分 | `errorResetButton()` + 客户端重试已实现；完整错误边界捕获待 M3 |
| 导航期间 head 标签替换 | 部分 | title/description/meta/lang/dir 已支持；完整 metadata 流式合并待实现（M2/M4） |
| 渐进增强（无 JS 可用） | 已完成 | 原生表单 POST + 303；JS 增强 action |

## 3. 数据、缓存与 Server Actions

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| 路由段缓存 | 已完成 | `PageModule(cache: RouteCache(...))` |
| 数据缓存与 tags | 已完成 | `cached(...)`、`revalidateTag` |
| 路径再验证 | 已完成 | `revalidatePath`，含 ISR 标记失效 |
| 静态生成 / ISR | 已完成 | `PrerenderConfig`、`_manifest.json`、STALE-while-revalidate |
| `fetch` 风格缓存语义 | 部分 | `fetch()` 支持 auto/force-cache/no-store、`revalidate` 与 tags；only-if-cached 暂无 peek 接口 |
| `unstable_cache` / `cacheTag` | 部分 | `unstableCache(keys, tags, revalidate)` 已实现；`cacheTag()` 动态打标待补 |
| `cookies()` / `headers()` / `draftMode()` | 已完成 | 基于请求 Zone 的独立 API，标记动态 API 使用 |
| `after()` | 已完成 | 响应产出后执行任务 |
| Server Actions | 部分 | 表单/JSON、redirect/error、body 限制、allowed origins、错误 digest 已实现；`useActionState`/`useOptimistic` 等价 hooks 待补 |
| `dynamic` / `revalidate` / `fetchCache` 段配置 | 部分 | `PageModule.dynamic/revalidate/fetchCache` 已接入路由缓存与 fetch 默认值；动态 API 自动禁用缓存待完善 |
| router cache 失效同步 | 部分 | 客户端 30s router cache + action 后清空；与服务端 tag 再验证的联动待完善 |

## 4. Next.js 公共 API

| API | 状态 | 说明 |
| --- | --- | --- |
| `next/link` | 已完成 | `Link` 组件输出 `data-nj-link` 并接入客户端软导航 |
| `next/navigation` | 已完成 | hooks、`redirect`、`permanentRedirect`、`notFound` 已提供 |
| `next/headers` | 待实现 | M5/M6 |
| `next/cookies` | 待实现 | M5/M6 |
| `next/cache` | 部分 | 已有 `revalidatePath` / `revalidateTag`；`unstable_cache` 等 M5 |
| `next/server` | 部分 | `NextRequest` / `NextResponse` 已独立成包；补齐流式与运行时差异（M6） |
| `next/image` | 部分 | 响应式 `srcset`/`sizes`、懒加载、`loader` 已实现；内置图片优化端点待补 |
| `next/font` | 部分 | `Font.google`（Google Fonts link）与 `Font.local`（@font-face）已提供；构建期自托管/子集化待补 |
| `next/script` | 已完成 | 支持 `beforeInteractive` / `afterInteractive` / `lazyOnload` 策略 |
| `next/dynamic` | 部分 | `Dynamic(loader, loading, ssr:)` 服务端等待与客户端 FutureBuilder 已实现；自动代码拆分待补 |
| `next/metadata` | 部分 | `Metadata` / `generateMetadata`、OpenGraph/Twitter/Robots/icons 已接入；metadata 文件图标与配置继承待补 |
| `server-only` / `client-only` | 待实现 | M1/M6 |
| `next/router`（Pages Router） | 部分 | 复用 `useRouter`/router hooks 与 `withRouter`；Pages 专属事件与 `_app` 状态待补 |
| `next/head`（Pages Router） | 已完成 | `Head` 组件注入 title/meta/head |

## 5. 配置与工具链

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| `appDir` / `port` / `webDir` / `debug` | 已完成 | `JasprNextConfig` |
| `trailingSlash` | 已完成 | 308 规范化 |
| `redirects` / `rewrites` / `headers` | 部分 | 基础规则已实现；`beforeFiles`/`afterFiles`/`fallback` 分阶段语义待补（M6） |
| `basePath` / `assetPrefix` | 待实现 | M6 |
| `env` | 已完成 | `jaspr_next_env` + `.env` 加载 |
| `images` | 待实现 | M6 |
| `output: standalone` / `export` | 部分 | 已有 Docker/单可执行文件与静态页面产物；`export` 模式待补（M8） |
| `serverActions` 配置 | 待实现 | M5 |
| `i18n` | 已完成 | 路由前缀、检测、翻译、cookie 切换 |
| typed routes | 已完成 | 静态、动态、catch-all、可选 catch-all helper |
| `dev` / `build` / `start` | 部分 | 已有客户端构建、dev 自动重载、运行时错误 overlay、构建路由/体积报告；增量 HMR 与编译错误 overlay 待完善 |
| Docker 部署 | 已完成 | 多阶段构建；需随客户端产物更新（M1/M8） |
| 测试客户端 | 已完成 | `jaspr_next_test` |

## 6. Pages Router（M7）

| 约定 | 状态 |
| --- | --- |
| `pages/` 文件路由与动态段 | 已完成 | 静态、`[id]`、`[...rest]`、可选 catch-all 与 `index` |
| `_app.dart` / `_document.dart` | 已完成 | `_app` 包装与 `PagesDocument`（lang/head/html/body 属性/body 包装） |
| `404.dart` / `500.dart` / `error.dart` | 已完成 | 自定义 404/500/error 页面 |
| `pages/api/**` | 已完成 | 复用 `ApiRouteModule` 与 HEAD/OPTIONS 语义 |
| `getServerSideProps` | 已完成 | 每请求执行，支持 props/redirect/notFound |
| `getStaticProps` / `getStaticPaths` | 已完成 | `getStaticProps` 缓存 + `getStaticPaths` 构建期预渲染 + `fallback: false` 严格拦截 |
| `getInitialProps` | 已完成 | 按请求执行 |
| 与 App Router 共存优先级 | 已完成 | App Router 匹配优先，Pages Router 作为回退 |

## 7. 行为契约要点（验收基线）

1. **路由优先级**：静态段 > 动态段 > catch-all；路由组不影响 URL；平行/拦截路由遵循 Next.js 匹配顺序。
2. **HTTP 语义**：页面仅接受 GET/HEAD（其余 405 + `Allow`）；重定向状态码与 `Location` 保持一致；404/500 使用对应边界组件并保留状态码。
3. **错误隔离**：失败页面的 meta/headers/cookies 不泄漏到 error/not-found 渲染。
4. **缓存**：`revalidatePath('/x')` 使 `/x` 及其子路径失效；`revalidateTag` 使带 tag 的数据/路由/预渲染页失效；回滚事务不触发失效。
5. **导航**：同源链接软导航；共享 layout 不重挂载；`template` 重挂载；目标段先展示最近 `loading`；滚动复位；前进/后退恢复。
6. **流式输出**：先输出 shell，再按边界输出 fallback 替换；流中错误不破坏已发送 shell，降级为错误边界/客户端错误。
7. **Server Actions**：表单原生 POST -> 303；JS 下返回 JSON 并软刷新；跨源请求拒绝；`redirect`/`notFound`/`revalidate*` 在 action 内生效。
8. **Metadata**：从根到叶合并，深层覆盖同名项；title 支持模板；viewport 独立于 metadata。

## 8. 明确不追求

- React Server Components 的二进制/JSON wire protocol 与 React 组件语义。
- Next.js 的字节级 SSR HTML、内部 chunk 命名或 Turbopack 实现细节。
- React 生态包直接兼容；只对齐 Next.js 自身对外 API 与行为。
