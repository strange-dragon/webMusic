# HTTP API 与原生客户端认证

本文记录当前 NAS HTTP API 的客户端调用方式。现有 Web 客户端继续使用 HttpOnly Cookie；Android / iOS 等原生客户端可以使用独立、可撤销的 Bearer API Token。

## 基础地址

使用部署实例的同源地址，例如：

- `https://music.example.com`
- `http://192.168.1.10:8080`（仅建议在可信 LAN 内使用）

建议通过 HTTPS 访问。不要把服务端 API 暴露到不可信公网后再使用明文 HTTP。

## 认证方式

### Web 浏览器

Web 登录接口仍然是：

- `POST /api/login`：JSON body 包含 `name` 和 `password`，服务端设置 HttpOnly `ypm_session` Cookie。
- `GET /api/me`：读取当前登录用户。
- `POST /api/logout`：销毁当前 Cookie 对应的会话并清除 Cookie。

浏览器不应读取或自行保存 Cookie 内容。

### 原生客户端

原生客户端不需要模拟浏览器 Cookie，也不应长期保存账号密码。先在已登录的 Web 页面中创建专属 API Token，再将 Token 安全存放在系统凭据存储（Android Keystore / iOS Keychain）中。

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
| 媒体 | `/api/stream/{source}/{id}`, `/api/img` | 音频流支持单段 Range 与 HEAD；图片代理会校验公网目标并缓存；客户端负责实际解码和输出 |
| 插件 | `/api/plugins/*` | 插件执行和音源解析在服务端；签名音源 URL 不会直接暴露给客户端，实际流经 `/api/stream/*`；需要 UI 确认或播放器状态的功能仍可能依赖客户端桥接 |
| MCP | `/mcp` | 使用独立的 MCP Token，不是 REST API Token |

媒体音频源解析与图片缓存策略由独立服务提供，Shelf 路由负责 HTTP Range / 代理传输和 SSRF 网络检查。`GET /api/stream/{source}/{id}` 支持 `Range: bytes=...`、`HEAD`、`206 Partial Content`、`416 Range Not Satisfiable`；`GET /api/img?u={url}&w={width}` 对支持缩放参数的网易云 / QQ 图片地址附加尺寸提示，并缓存远端图片。媒体请求仍需有效用户认证，客户端不得绕过服务端访问 NAS 文件路径。

当前已提供 `/api/v1/*` 版本化入口，并将其转发到兼容路由；现有 `/api/*` 路径继续保留，Web 客户端无需立即迁移。新增 API 契约优先记录在版本化路径下。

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

## 移动端能力边界

Bearer Token 解决的是原生客户端身份认证，不代表移动端播放器已完成。移动端可直接读取曲库、收藏、用户状态和媒体流；但以下能力仍需单独设计和实现：

- 原生音频播放、后台播放、音频焦点和系统媒体控制由移动端实现。
- 当前队列和播放状态主要保存在 Web 客户端 AppState 中，尚无完整的跨设备播放会话 / 远程控制 API。
- MCP 的部分播放器及音乐源工具通过当前浏览器执行桥工作，不能代替移动端原生播放协议。
- 部分插件依赖二维码、网页登录、确认弹窗等客户端交互，需要定义可跨端的异步交互契约。

因此，现阶段可以把 API Token 用于原生客户端开发和 API 集成测试，但完整移动端播放器仍需完成播放会话、音乐源交互和客户端音频层。
