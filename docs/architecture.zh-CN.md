# 客户端 / 服务端架构边界

本文定义 webMusic 后续 Web、Android、iOS 客户端共用的架构边界。它是渐进式重构约束，不代表移动端 API 已经全部实现。

## 目标

服务端作为唯一的业务数据与音乐源服务入口；Web 和未来移动端都是客户端。新增客户端时，应复用服务端业务能力，不复制数据库、插件运行时、媒体代理或 NAS 文件访问逻辑。

架构关系：

- NAS Server：认证、用户权限、曲库、搜索、媒体流、收藏、用户状态、插件运行时、持久化、缓存、HTTP API 和 MCP 网关。
- Web Client：Flutter Web UI、Web Audio、浏览器 PiP、Media Session 和浏览器存储。
- Mobile Client：Flutter Native UI、原生音频、后台播放通知、系统媒体控制。
- packages/ypm_core：平台无关的数据模型、序列化、协议和纯逻辑。

## 职责边界

### 服务端唯一负责

- 用户、会话、权限验证和用户隔离。
- SQLite 持久化：收藏、用户状态、账号数据、插件设置及其他服务端数据。
- NAS 文件系统：音乐目录扫描、标签与封面读取、索引、歌词文件、媒体 Range 请求。
- 音乐源插件的安装、沙箱运行、网络权限、插件数据及插件配置。
- 远端图片与音频代理、缓存和服务端可访问性检查。
- 可跨设备同步的业务数据及后续设备 / 播放会话协调。
- HTTP API 的输入校验、授权和稳定响应格式。

业务规则应放在不依赖 Shelf Request / Response 的服务类中；路由层只做协议适配：解析请求、调用服务、映射响应。逐步把当前 Routes 类中的业务操作迁入 service，而不是一次性重写。

### 客户端负责

- 页面、导航、输入、展示、交互和客户端缓存。
- 当前设备的音频输出、音频焦点、系统媒体控制、耳机按键和设备级通知。
- Web 专属的 Document PiP、Media Session、浏览器存储等适配。
- 移动端专属的原生音频会话、后台播放通知、系统集成等适配。
- 将用户操作转换为 API 请求；不得自行访问 NAS 文件路径、SQLite 或插件运行时内部状态。

播放器的设备播放执行属于客户端能力；歌曲、音乐源、收藏、播放队列的可同步数据及跨设备控制协议属于服务端契约。不能把 Web Audio 或 Flutter Web 的 AppState 当成未来移动端必须复用的服务端逻辑。

### 播放会话模型（下一阶段）

跨设备播放状态以 `ypm_core` 的 `PlaybackQueueSnapshot` 为共同数据模型。字段映射以现有 Web `player.json` 为基准：歌曲引用、队列索引、播放位置、来源、队列名称、随机播放、循环模式和原始队列顺序都保留；API 使用毫秒位置并显式携带播放状态。旧 Web 本地文档继续保持秒单位且不保存 playing，因此恢复行为仍为暂停。设备注册、活动设备租约和远程命令由服务端管理；实际音频解码与输出仍由当前设备的 PlaybackEngine 执行。

### 共享包

packages/ypm_core 只放平台无关的模型、枚举、序列化、协议和纯逻辑：

- 不导入 Flutter、dart:io、FFI 或浏览器 API。
- 不放数据库实现、HTTP 路由、文件系统访问或 UI 状态。
- Web 与移动端可共享的数据模型必须有稳定 JSON 表示，并有序列化回归测试。

## 当前实现审计

| 能力 | 当前归属 | 移动端可直接复用情况 |
| --- | --- | --- |
| 账号与会话 | 服务端 Auth / ApiRouter | 账号 API 已存在；目前主要依赖 HttpOnly Cookie，缺少通用移动端凭据管理 |
| 曲库扫描、索引、搜索、歌词 | 服务端 LibraryService / LocalSource + Shelf 路由适配器 | 业务服务已与 HTTP 层拆开，可供其他传输层复用 |
| 音频源解析、格式识别 | 服务端 MediaService | 已从 Shelf 路由抽离；可由不同服务端传输适配器复用 |
| 图片缓存身份、缩放策略、MIME 元数据与落盘 | 服务端 ImageCacheService | 已从 HTTP 路由抽离；网络安全检查与 HTTP 响应仍由适配器负责 |
| 音频流、图片代理、Range HTTP 传输 | 服务端 MediaRoutes | 仍是 Shelf HTTP 适配层；Range 解析规则已抽为 MediaByteRange，后续可替换传输适配器 |
| 收藏 | 服务端 FavoriteService / Db | 已由独立服务持久化并按用户隔离 |
| 用户状态 | 服务端 UserStateService / Db | 已从 HTTP 路由抽离，可供其他传输层复用 |
| 插件目录与运行时 | 服务端 PluginCatalogService / PluginRuntimeRegistry / PluginSource / QuickJS | 插件目录发现、manifest ID 去重与运行实例生命周期分别由 Catalog / Registry 管理；UI 对话由 PluginInteractionService 协调，插件音源解析与短期缓存由 PluginStreamService 管理，实际呈现仍由客户端负责 |
| 播放器状态与控制 | Web AppState / Web Audio；原生端 AppState / just_audio 适配器 | 共享队列快照与设备会话 API 已具备；原生音频适配器已加入，后台媒体服务与平台工程仍待完成 |
| PiP、Media Session | Web 客户端浏览器适配 | 必须保留为 Web 平台适配，不应移入服务端 |
| MCP | 服务端网关 + 当前浏览器执行桥 | 播放器及部分音乐源工具仍要求浏览器在线，不能视为移动端 REST API 的替代品 |

当前已经有第一层分离：Flutter 通过 lib/backend/api.dart 调用 HTTP API；NAS 服务端独立运行 Shelf；平台无关类型放在 ypm_core。曲库、收藏、缓存、用户状态、插件运行时注册表和插件 UI 交互协调已拆成不依赖 Shelf 的 LibraryService、FavoriteService、CacheService、UserStateService、PluginRuntimeRegistry、PluginInteractionService，并由 HTTP 适配层调用。QuickJS 运行时本身通过 PluginSource 隔离在独立 isolate；插件安装 / 更新编排仍由 PluginRoutes 管理，媒体 HTTP 传输适配层仍需继续拆分与补齐契约测试，MCP 的传输边界仍需逐步检查；客户端播放状态也仍是 Web 进程内状态。

## API 契约规则

后续新增或调整 API 必须遵守：

1. **传输无关**：业务服务不接收 Shelf 请求对象；HTTP 只是当前传输适配器。
2. **版本兼容**：现有 /api/* 路径先保持兼容。新契约逐步进入明确版本前缀（计划为 /api/v1/*），旧路径通过适配层转发；不得直接破坏现有 Web 构建。
3. **认证可移植**：浏览器继续使用 HttpOnly Cookie；原生客户端使用可撤销的 Bearer API Token。不得把账号密码长期保存在移动端，也不得把 MCP Token 当作通用 REST Token。
4. **用户隔离**：所有个人数据和插件实例按服务端识别出的 user ID 隔离；客户端不能通过请求参数指定或伪造 user ID。
5. **统一错误**：错误响应使用 JSON，至少包含稳定的机器可读 code 和面向用户的 message；HTTP 状态码表达通用类别，客户端不得依赖中文错误文案分支。
6. **幂等与分页**：可重试的写操作明确幂等语义；列表接口提供稳定分页 / 游标规则，避免移动网络重试造成重复操作。
7. **媒体接口**：保留标准 Range、HEAD、Content-Type、缓存与取消语义，移动端不得绕过服务端去访问容器文件路径。
8. **契约测试**：服务端测试验证认证、权限、响应 schema 和隔离；客户端测试验证请求映射。浏览器测试只覆盖 Web 平台行为。

## 移动端直接调用前的缺口

以下是明确的后续工作，不应以“Web 页面可运行”代替：

- [x] 增加独立 API Token 生命周期：创建、只显示一次、列出元数据、撤销、90 天默认过期（允许 1–365 天）；数据库只保存 Token 哈希。
- [x] 让受保护的 API 接受 Cookie 或 Bearer；Token 管理端点强制 Cookie，登录 / 登出继续保留浏览器 Cookie 语义。
- [x] 增加 `/api/v1/*` 版本入口，旧 `/api/*` 路径保持兼容；[进行中] 将 REST API 错误统一为机器可读错误码（MCP 协议响应保留协议规定格式）。
- [x] 把曲库、收藏、缓存和用户状态的核心操作迁移到独立服务层；媒体音源解析、格式识别、图片缓存策略和 Range 解析已拆分；音乐源目录发现已拆为 PluginCatalogService；搜索、推荐、榜单与歌单仍通过原有 Source / Op 协议调用，版本化 API 文档已明确原生客户端复用方式。
- [x] 抽离插件运行时注册表与 UI 交互协调服务：实例按插件 / 用户隔离，生命周期操作按插件串行化；登录提示、确认对话框、播放器快照请求按插件 / 用户 / UI 会话隔离。HTTP 路由只负责认证、参数校验和调用服务。实际 UI 呈现仍由客户端执行，移动端适配器待实现。
- [x] 定义播放会话 / 设备模型：设备注册、当前设备、队列、播放状态、进度上报、远程控制及冲突策略。播放音频本身仍由目标设备执行。
- [进行中] 原生播放引擎使用 just_audio；audio_service 负责 Android 媒体通知、锁屏控制和 iOS Control Center，NAS 地址 / API Token 使用安全凭据存储，封面与音频请求按同源策略附加 Bearer Token。仍需 Android / iOS 工程、Manifest / Info.plist 后台能力配置及真机验证。
- [ ] 增加完整的 API 契约测试和文档；之后再建立 Android / iOS 客户端，不先复制 Web 状态层。

## 渐进式实施顺序

1. [进行中] 固化 API 边界和能力清单；继续为登录、登出、用户状态、收藏、曲库和媒体接口补齐契约测试。
2. [已完成基础版] 增加 Bearer Token 与设备凭据管理，保持 Cookie 登录兼容；后续补设置页管理界面和细粒度权限。
3. [进行中] 抽离领域服务与 HTTP 路由：曲库、收藏、缓存、用户状态、插件运行时注册表、插件 UI 交互和插件音源解析 / 短期缓存已完成服务层拆分；媒体音源解析、图片缓存策略及 Range 解析已拆分，Shelf 媒体传输仍留在适配层；`/api/v1/*` 已提供版本化入口；继续检查插件安装 / 更新编排和 MCP 模块，并保持旧 API 路径兼容。
4. [待做] 完成音乐源 / 插件的移动端调用协议，并明确哪些插件 UI 能力需要客户端交互。
5. [待做] 设计跨设备播放会话协议，先补服务端与 Web 适配，再开发移动端音频执行层。

每一阶段都应可独立测试、可回滚；不做一次性大规模重写。
