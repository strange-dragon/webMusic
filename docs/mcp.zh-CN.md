# MCP（NAS / Web 版）

webMusic 将 MCP 协议入口放在 NAS 服务端，工具执行则由当前账号已登录的浏览器完成。这样可以复用 YesPlayMusic 上游的工具定义，同时确保播放控制、队列、歌词和音乐源操作使用正确用户的 `AppState`。

## 连接地址与认证

- MCP endpoint：`https://你的 NAS 域名/mcp`（如果使用反向代理子路径，以设置页生成的地址为准）。
- 传输：Streamable HTTP，支持 `POST /mcp`、`GET /mcp`（SSE 通知）和 `DELETE /mcp`。
- 协议版本：`2025-03-26`，兼容 `2024-11-05`。
- 鉴权：必须使用设置页生成的该 NAS 用户专属 Bearer Token。NAS 版不允许关闭 Token 鉴权。
- 健康检查：`GET /health`。

在 webMusic 中打开「设置 → MCP Server」，启用 MCP，然后复制 HTTP 客户端配置或 Bearer Token。每个 NAS 用户有独立的 MCP Token、会话和浏览器执行桥接；不要把 Token 分享给其他用户。

NAS MCP 与网页服务共用同一个 HTTP/HTTPS 端口，不需要额外开放 MCP 专用端口。反向代理需要把 `/mcp`、`/health` 和 `/api/mcp/*` 转发到 webMusic 服务，并允许长连接及 SSE 响应通过。

## 浏览器执行桥接

NAS 服务端不持有网页播放器的实时状态。登录用户打开 webMusic 后，页面会启动一个经过 Cookie 认证的浏览器桥接轮询器：

1. MCP 客户端向 NAS 的 `/mcp` 发送 JSON-RPC 请求。
2. NAS 校验 Bearer Token，并把请求放入对应用户的待处理队列。
3. 该用户当前持有桥接租约的浏览器取出请求，使用上游 MCP 工具注册表和本地 `AppState` 执行。
4. 浏览器把 JSON-RPC 结果回传 NAS，再由 NAS 返回 MCP 客户端。

同一账号多个标签页只会有一个标签页持有执行租约；原标签页失联后，其他标签页会在租约过期后接管。

**使用限制：** 播放器与音乐源工具需要该用户至少有一个已登录且保持运行的 webMusic 浏览器页面。关闭浏览器、退出账号或浏览器长期休眠时，工具请求无法执行，网关会在等待超时后返回错误。NAS 本地曲库的索引和文件由服务端管理，但涉及播放器状态或网页音乐源的操作仍需要浏览器桥接。

## 工具与 Resources

工具沿用上游 MCP 注册表，包括：

- 播放器：当前播放信息、播放 / 暂停 / 上下曲、进度、音量、循环和随机播放。
- 歌词：获取当前或指定歌曲歌词，支持纯文本、LRC 和时间轴行。
- 搜索、发现、音乐源、曲库和歌单：按已加载音乐源实际支持的操作动态暴露。
- 懒加载：默认只暴露核心工具和发现工具；调用 `ypm_discover_tools` 可按类别或关键词发现并解锁扩展工具。
- 参数校验：工具参数按公开的 JSON Schema 校验；必填项缺失、类型或枚举不符、数值越界及额外字段都会被拒绝。
- 只读模式：设置页启用后，会屏蔽会修改远端或用户持久数据的工具，例如歌单编辑、喜欢 / 不喜欢歌曲和评论；播放控制、队列操作和页面导航仍可用。
- 封面：支持 `get_now_playing` 的可选封面图片附件。

Resources：

- `ypm://now-playing`：当前曲目、播放状态、进度、音量和模式。
- `ypm://queue`：播放队列及当前索引。
- `ypm://sources`：已加载音乐源、登录状态和支持的操作。

当客户端支持 SSE 时，工具动态解锁会发送 `notifications/tools/list_changed`，提示客户端刷新工具列表。通知带有递增事件 ID，客户端可用 `Last-Event-ID` 恢复最近 100 条事件；超出缓存窗口时会收到工具列表刷新通知。

## stdio 客户端

只支持 stdio 的客户端可以使用设置页生成的桥接配置。桥接脚本位于仓库 `bin/ypm_mcp_bridge.dart`，需要在可运行 Dart SDK 的客户端机器上执行；配置会把请求转发到 NAS endpoint，并附上 Bearer Token。必须显式提供 `--url` 或 `YPM_MCP_URL`；桥接程序不再回退到 localhost，也不会启动桌面客户端。

## 安全说明

- Bearer Token 按 NAS 用户隔离，建议通过 HTTPS 和可信反向代理访问。
- 若请求带有 `Origin`，服务端只接受与 `publicUrl` 同源的请求；未配置 `publicUrl` 时拒绝所有带 `Origin` 的请求。反向代理应保留正确的 `Host`，并将 `publicUrl` 配置为 NAS 对外访问地址。原生 MCP 客户端通常不发送 `Origin`，不受此限制。
- MCP endpoint 不使用浏览器登录 Cookie 作为外部客户端凭据。
- MCP 工具只能访问当前用户浏览器加载的音乐源与播放器状态。
- 浏览器桥接请求通过当前用户的登录 Cookie 认证；其他用户不能读取或领取该用户的待处理请求。
- 服务端每个用户最多保留 32 个 MCP 会话和 32 个待处理请求；单会话最多 4 条 SSE 连接，空闲且无 SSE 连接的会话会在 30 分钟后清理。
- MCP 与桥接 JSON 请求体上限为 8 MiB；会话删除、请求取消、Token 轮换或关闭 MCP 时，会清理对应的待处理桥接请求。


stdio 桥接进程支持通过 `--url` 连接 NAS MCP endpoint，并订阅 SSE 通知；断线后使用 `Last-Event-ID` 重连，同时支持并发请求和取消通知。
