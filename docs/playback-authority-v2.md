# Playback authority v2 / 播放控制 v2

webMusic's server owns the per-account queue, current index, repeat/shuffle,
desired play/pause state and playback transitions. The active browser is an
audio renderer: it resolves and plays the approved track, seeks, adjusts the
local audio output, and reports actual playing/position. The server does not
play audio or bypass a browser's autoplay policy.

服务端拥有账号的队列、当前索引、循环/随机、期望播放状态和所有队列转换。
浏览器仅负责显示、解析并输出当前音频、定位、输出音量及上报实际播放进度。
用户不需要安装新的服务，也不需要更换原有音源/插件。

## API and ownership / 接口与设备租约

Use the existing authenticated, same-account API (`/api/v1`). Mutations
require the same account context; renderer-only operations additionally require
the active device ID and its `X-YPM-Playback-Instance` page lease. `GET
/api/v1/playback/session` is the full canonical state, including the playback
revision; use it to refresh after a conflict. The account token is not the
restricted MCP playback credential.

- `POST /api/v1/playback/authority/activate`: `deviceId`,
  `expectedRevision`, initial `snapshot`. Negotiates authority version 2
  and returns the canonical session. The initial snapshot is migration input
  only, not a standing right to overwrite a queue.
- `POST /api/v1/playback/authority/intent`: `expectedRevision`,
  `intentId`, `action`, `payload`; include the device ID and active lease
  for a renderer-side action. The server applies the action to its canonical
  state and returns the resulting session and renderer transition. A same-account
  application can submit normal control requests without a renderer lease.
  Device-only observations and transitions remain fenced. A retry must use
  the same intent ID and arguments, never synthesize a second action after an
  uncertain response. For artist-style one-shot random ordering, use
  `replaceQueue` with `shuffleOnce: true` and the unshuffled source list;
  this is different from changing the persistent global shuffle mode.
- `POST /api/v1/playback/authority/observe`: active renderer, `deviceId`,
  `expectedRevision`, `positionMs`, `playing`. Actual progress and playing
  are observations, not a replacement queue or a new play/pause decision.
- `POST /api/v1/playback/authority/station`: active renderer requests a
  station refill with `deviceId` and `expectedRevision`. The server selects
  the existing account-scoped station plugin and the canonical queue's seed,
  and checks the lease/revision again before applying the result.
  Arbitrary client-provided refill tracks are not a trusted station result.

A renderer reporting a track that the source explicitly marks `unavailable`
uses the fenced `sourceUnavailable` intent (current key and queue index).
The server selects the next entry in the existing order; a repeat-one failure
does not retry itself. Repeat-off stops at the end. With wrapping, the pass
attempts at most one queue traversal and pauses if nothing plays. The queue
is not deleted. A user can retry a track later. Failed background preloads,
sign-in/setup, generic network errors, and browser autoplay denials are not
track-unavailable reports.

The same queue reducer handles the browser, external authenticated clients and
the authorized MCP compatibility adapter. The browser does not maintain a second
authoritative queue. Queue decisions have a revision fence; changing tracks or
the lease invalidates stale renderer callbacks. A release or app restart restores
a paused queue. Actual audible output still depends on the selected browser's
autoplay state/audio device. A command accepted by the server is not proof that
sound was heard.

旧版 `player.json` 仅用于迁移前兼容；启用 v2 后由服务端权威会话投影为
旧格式，不允许旧文档绕过权威会话覆写队列。清空队列也属于有效状态。旧 NAS
面板的 MCP 接口仍使用原有显式账号授权、活动设备及不透明目标检查，参见
[面板控制接口](panel-playback-v1.md)。常规控制不应使用 MCP 密钥获取更多
权限。不同账号的播放状态及插件登录仍隔离。

