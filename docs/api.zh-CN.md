# HTTP API 与原生客户端认证

本文记录当前 NAS HTTP API 的客户端调用方式。现有 Web 客户端继续使用 HttpOnly Cookie；Android / iOS 等原生客户端可以使用独立、可撤销的 Bearer API Token。

## 基础地址

使用部署实例的同源地址，例如：

- `https://music.example.com`
- `http://192.168.1.10:7654`（仅建议在可信 LAN 内使用）

建议通过 HTTPS 访问。不要把服务端 API 暴露到不可信公网后再使用明文 HTTP。

## 认证方式

### Web 浏览器

Web 登录接口仍然是：

- `POST /api/login`：JSON body 包含 `name` 和 `password`，服务端设置 HttpOnly `ypm_session` Cookie。
- `GET /api/me`：读取当前登录用户。
- `POST /api/logout`：销毁当前 Cookie 对应的会话并清除 Cookie。

浏览器不应读取或自行保存 Cookie 内容。

### 原生客户端

原生客户端不需要模拟浏览器 Cookie，也不应长期保存账号密码。首次连接时输入 NAS 基础地址和 API Token；客户端通过 `/api/me` 验证后，将地址与 Token 安全存放在 Android Keystore / iOS Keychain。Token 可随时在 Web 管理端撤销。

Token 管理接口只接受有效的浏览器 Cookie 会话，Bearer Token 本身不能创建、列出或撤销其他 Token：

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/api/tokens` | 列出当前用户的 Token 元数据，不返回密钥 |
| POST | `/api/tokens` | 创建 Token，密钥只在创建响应中返回一次 |
| DELETE | `/api/tokens?id={id}` | 撤销当前用户的指定 Token |

创建请求：

```json
{
  "name": "Android phone",
  "expiresInDays": 90
}
```

- `name` 必须为 1–64 个字符，用于识别设备。
- `expiresInDays` 可选，默认 90，允许 1–365 天。
- 创建响应包含 `id`、设备名称、创建时间、过期时间和一次性 `token` 字段。
- Token 只显示一次；服务端数据库只保存 SHA-256 摘要。
- 修改账号密码会撤销该用户所有 API Token；撤销或过期的 Token 会立即失效。
- Token 目前拥有该用户完整的 API 权限，没有细粒度 scopes。请按密码级别保管，不要放进 URL、日志、崩溃报告或源码仓库。

调用受保护接口时使用：

```http
Authorization: Bearer ypm_api_...
Accept: application/json
```

例如：

```sh
curl -H "Authorization: Bearer $YPM_API_TOKEN" \
  https://music.example.com/api/me
```

当请求同时包含 Cookie 和 Authorization 时，服务端优先验证 Authorization；若 Bearer 凭据无效，不会退回使用 Cookie。Token 管理端点仍强制要求 Cookie 会话，避免一个已泄露的设备 Token 再创建新的长期凭据。

## 当前 API 能力

| 领域 | 当前路径示例 | 备注 |
| --- | --- | --- |
| 账号 | `/api/me`, `/api/users` | 用户管理受管理员权限限制 |
| 用户状态 | `/api/state/{key}` | 每用户隔离，适合偏好和小型 JSON 文档 |
| 收藏 | `/api/favorites`, `/api/favorites/batch` | 服务端持久化 |
| 本地曲库 | `/api/library`, `/api/library/search`, `/api/library/lyrics` | 文件扫描与索引由 NAS 执行 |
| 刮削 | `/api/library/scrape/*` | 封面、简介、曲目表、歌词、指纹识别，见 [刮削](scraping.zh-CN.md) |
| 媒体 | `/api/stream/{source}/{id}`, `/api/img` | 音频流支持单段 Range 与 HEAD；图片代理会校验公网目标并缓存；客户端负责实际解码和输出 |
| 插件 | `/api/plugins/*` | 插件执行和音源解析在服务端；签名音源 URL 不会直接暴露给客户端，实际流经 `/api/stream/*`；需要 UI 确认或播放器状态的功能仍可能依赖客户端桥接 |
| MCP | `/mcp` | 使用独立的 MCP Token，不是 REST API Token |

媒体音频源解析与图片缓存策略由独立服务提供，Shelf 路由负责 HTTP Range / 代理传输和 SSRF 网络检查。`GET /api/stream/{source}/{id}` 支持 `Range: bytes=...`、`HEAD`、`206 Partial Content`、`416 Range Not Satisfiable`；`GET /api/img?u={url}&w={width}` 对支持缩放参数的网易云 / QQ 图片地址附加尺寸提示，并缓存远端图片。媒体请求仍需有效用户认证，客户端不得绕过服务端访问 NAS 文件路径。

当前已提供 `/api/v1/*` 版本化入口，并将其转发到兼容路由；现有 `/api/*` 路径继续保留，Web 客户端无需立即迁移。新增 API 契约优先记录在版本化路径下。

## 原生客户端音频流请求

音乐源的 `stream` 操作仍沿用原插件协议。NAS 返回的 `AudioStream.url` 可能是相对路径（例如 `/api/stream/{source}/{id}`），原生客户端必须相对于配置的 NAS 基础地址解析，不能把相对 URL 直接交给原生音频解码器。

- 请求 NAS 同源的 `/api/stream/*` 时附带 `Authorization: Bearer ...`，并支持标准 HTTP Range，以便拖动进度条和断点读取。
- 只有确认请求目标与已配置 NAS 地址同源时才附加 Bearer Token；第三方 CDN / 外部流地址不得收到 NAS Token。
- 插件上游鉴权 Header 由 NAS 代理保存和使用，原生客户端只请求 NAS 的流代理，不直接访问插件上游地址。
- 图片统一使用 `/api/img` 或 `/api/library/cover` 代理；原生端同样只对 NAS 同源 API 图片请求附加 Bearer Token，第三方图片源不接收 NAS Token。
- 原生客户端应使用 `AudioStream.headers` 中的源请求头，同时保留服务端认证头的优先级。

## 音乐源调用契约

原生客户端与 Web 使用同一套音乐源插件协议，不另建一套搜索、歌单或推荐业务实现。插件目录由服务端扫描并按插件 manifest 的 `id` 标识；每个认证用户拥有独立的插件运行实例、设置和数据。

版本化调用入口：

- `POST /api/v1/plugins/list`：获取当前用户可用的音乐源及其能力（沿用原项目的插件列表结构）。
- `POST /api/v1/plugins/{id}/invoke`：调用音乐源操作。请求体沿用现有协议：

```json
{
  "op": "search",
  "params": {
    "query": "歌曲名称",
    "kind": "tracks",
    "offset": 0
  }
}
```

`op` 名称直接对应 `packages/ypm_core` 中的 `Op` 常量和原插件导出函数；`params` 结构也沿用现有客户端调用，不由服务端重新命名。账号与配置仍沿用原插件协议：

- `account`、`signIn`、`signOut`：查询账号、登录和退出登录；登录流程可能需要客户端展示二维码或提示，因此应同时提供有效的 `uiSession`。
- `testConnection`：使用尚未保存的设置测试连接，参数为 `{"settings":{"key":"value"}}`。
- `GET /api/v1/plugins/{id}/settings`：读取当前用户的插件设置。
- `POST /api/v1/plugins/{id}/settings`：保存单项设置，JSON body 为 `{"key":"server","value":"https://example.com"}`。插件设置和运行数据按 NAS 用户隔离。

常用发现与歌单操作如下：

| op | params | 说明 |
| --- | --- | --- |
| `home` | `{}` | 音源首页 / 推荐内容 |
| `browse` | `{"page":"..." }` | 首页分类、榜单或专题分页 |
| `search` | `{"query":"...","kind":"tracks","offset":0}` | 搜索；kind 使用 tracks、albums、artists、playlists 等原协议枚举 |
| `suggest` | `{"query":"..."}` | 搜索建议 |
| `hotSearches` | `{}` | 热门搜索词 |
| `playlists` | `{}` | 当前账号歌单 |
| `playlist` | `{"id":"..."}` | 歌单详情及曲目 |
| `album` / `artist` | `{"id":"..."}` | 专辑 / 艺人详情 |
| `lyrics` | `{"id":"..."}` | 歌词 |

响应保持原插件数据模型的 JSON 字段和 `{data: ...}` 包装；发生插件错误时仍返回现有错误结构。需要二维码、确认弹窗或播放器快照的调用可传 `uiSession`，并使用下方 UI 交互协议完成握手。调用必须携带 Cookie 或 Bearer Token，服务端根据认证身份选择插件实例，客户端不能指定 user ID。

搜索类别、能力判断、歌曲 / 专辑 / 艺人 / 歌单字段以及操作名称都以 `ypm_core` 和原插件协议为准。不要在移动端重新实现音源规则，也不要修改 Web 页面的原有搜索、推荐、榜单和歌单交互。MCP 的音乐源工具继续通过原有 `Source` / `Op` 能力工作，不复制 MCP 逻辑到 REST 层。

## 插件客户端交互协议（当前版本）

插件代码在服务端 QuickJS isolate 中执行，但二维码展示、确认弹窗和播放器快照属于客户端能力。服务端通过用户隔离的交互队列把请求交给当前已认证的 UI 会话：

| 方法 | 路径 | 用途 |
| --- | --- | --- |
| GET | `/api/plugins/{id}/ui-dialog?session={uiSession}` | 轮询当前 UI 会话的待处理对话框或播放器快照请求 |
| POST | `/api/plugins/{id}/ui-dialog/answer` | 提交对话框确认结果或播放器快照 |
| GET | `/api/plugins/{id}/sign-in-prompt` | 获取该用户当前插件登录流程的二维码 / 文本提示 |

UI 会话标识长度必须为 16–128 个字符；请求 ID 由服务端生成。回答请求的 JSON 结构：

```json
{
  "session": "client-ui-session-id",
  "id": "server-request-id",
  "kind": "dialog",
  "confirmed": true
}
```

播放器快照回答使用 `"kind": "player"` 并提供 `snapshot` 对象。轮询响应包含 `dialog` 和 `playerRequest`，二者最多各自排队有限数量的请求；请求只对所属账号和 UI 会话可见。登录提示使用递增的 `revision`，客户端可据此避免重复渲染同一提示。

这套交互协调逻辑由服务端 `PluginInteractionService` 提供，与 Shelf 路由解耦。当前 Web 客户端仍负责实际呈现与回答；移动端可复用同一服务端协议，但需要实现自己的二维码、确认界面和播放器快照适配器。

## 跨设备播放会话 API（基础版）

设备和播放会话使用独立于 Web 页面状态的服务端契约，全部接受 Cookie 或 Bearer Token。用户身份始终从认证凭据取得，不接受客户端传入 user ID。


浏览器保留该设备的注册 ID，但每个页面使用独立租约，避免后台标签页抢占队列或消费命令。
已使用设备 ID 的原生客户端无需更改。浏览器账号文档使用版本比较；
离线编辑保留在本浏览器，另一台设备已经修改时可到「设置 → 通用」处理冲突。

| 方法 | 路径 | 用途 |
| --- | --- | --- |
| POST | `/api/v1/playback/devices` | 注册设备，body：`{"name":"Desktop","platform":"web"}` |
| GET | `/api/v1/playback/devices` | 列出当前用户的设备 |
| DELETE | `/api/v1/playback/devices/{id}` | 撤销设备 |
| POST | `/api/v1/playback/devices/{id}/claim` | 申请活动播放设备；可用 `{"takeover":true}` 明确接管 |
| POST | `/api/v1/playback/devices/{id}/heartbeat` | 续期活动设备租约 |
| POST | `/api/v1/playback/devices/{id}/release` | 主动释放播放控制权 |
| GET / PUT | `/api/v1/playback/session` | 读取 / 更新队列快照 |
| POST | `/api/v1/playback/commands` | 向当前活动设备投递远程播放命令 |
| GET | `/api/v1/playback/devices/{id}/commands` | 活动设备轮询待执行命令 |
| POST | `/api/v1/playback/devices/{id}/commands/{commandId}/complete` | 确认命令执行结果 |

活动设备租约默认 30 秒，必须定期 heartbeat；其他设备不能静默抢占，必须明确 takeover。队列快照使用 `PlaybackQueueSnapshot`，包含 track refs、index、毫秒 position、playing、来源、随机播放、循环模式及原始队列顺序。写入需要携带 `expectedRevision`，服务端以递增 revision 拒绝过期覆盖。命令只投递给活动设备，并要求设备确认；服务端只协调状态和命令，不在 NAS 上解码或输出音频。

当前 Web 客户端在插件加载完成后自动注册本浏览器设备，以浏览器本地存储保存设备 ID；只同步原 `player.json` 中可序列化的音乐源 track refs，不把本地临时音频对象或浏览器音频引擎状态发送到服务端。收到命令后调用原 AppState 的播放方法，页面和控件保持原样。

远程命令当前定义为 `play`、`pause`、`togglePlay`、`next`、`prev`、`seekTo`、`playTrack`、`playQueueAt`、`addNext`、`addToQueue`、`removeQueueAt`、`clearQueue`、`setShuffle` 和 `setRepeat`。客户端适配器应把这些命令映射到原有 AppState 方法，不应复制一套播放器状态机。

## 移动端能力边界

Bearer Token 解决的是原生客户端身份认证，不代表移动端播放器已完成。移动端可直接读取曲库、收藏、用户状态和媒体流；但以下能力仍需单独设计和实现：

- 原生音频播放、后台播放、音频焦点和系统媒体控制由移动端实现。
- 当前队列和播放状态主要保存在 Web 客户端 AppState 中，尚无完整的跨设备播放会话 / 远程控制 API。
- MCP 的部分播放器及音乐源工具通过当前浏览器执行桥工作，不能代替移动端原生播放协议。
- 部分插件依赖二维码、网页登录、确认弹窗等客户端交互，需要定义可跨端的异步交互契约。

因此，现阶段可以把 API Token 用于原生客户端开发和 API 集成测试，但完整移动端播放器仍需完成播放会话、音乐源交互和客户端音频层。
