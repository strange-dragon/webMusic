# YesPlayMusic NAS Web — 进度台账

> 唯一进度来源。每完成一项立刻写这里，不靠对话记忆。
> 最后更新：2026-12-02（第二阶段：多浏览器兼容与插件交互）

## 目标

把 `qier222/yesplaymusic`（上游 main = Flutter 3.50 桌面版 v3.0.0）改成 NAS 上的 Web 服务：
页面样式与交互保持不变、支持原项目的 `plugin.json` 插件、功能齐全。

架构：单个 Dart 进程（shelf）同时提供 Flutter Web 前端 + `/api/*`；SQLite 存用户/会话/用户态/收藏；
插件宿主在服务端跑 QuickJS（FFI）；音频与图片一律经服务端同源代理。

## 进度总览

| 批次 | 内容 | 状态 |
| --- | --- | --- |
| A | 鉴权与骨架（SQLite + PBKDF2 + 会话 cookie） | 完成 |
| B | 媒体与曲库（Range 透传、图片代理、扫描索引） | 完成 |
| A2 | 去 `dart:io`（Web 化修正，11 个文件） | 完成 |
| C | 插件宿主（QuickJS FFI + 11 条路由） | 完成 |
| D | 收藏落库 + 曲库搜索 + 「我喜欢的音乐」 | 完成 |
| E | Dockerfile / compose / .dockerignore | 已写，**未实际 build**（本机无 docker） |
| — | 设置页去桌面残留（死开关/假窗口/快捷键/存储/关于） | 完成 |
| F | 迷你播放器（Document PiP 桌面歌词窗） | 代码完成、真实窗口已取证；**按钮点击未自动化验证**，见偏差 |
| G | 传输性能（gzip / ETag / 本地 CanvasKit） | 完成 |
| H | 多浏览器插件生命周期与客户端交互 | 代码完成；**Dart 测试 / 浏览器实测待运行** |

上一轮基线测试：`server` 144 项通过（6 秒），根项目与 `server/` 的 `dart analyze` 均为 0 issue。本阶段新增 3 项 `KeyedMutex` 测试尚未运行；当前工作环境没有 Dart / Flutter SDK。
客户端已是纯 Web 代码（`package:web` / `dart:js_interop`），VM 上的 widget 测试编译不了，
验收改用真实浏览器 CDP 截图，见「已知偏差」。

## A. 鉴权与骨架 — 完成（2026-12-01）

- [x] `server/lib/src/db.dart`：SQLite（WAL），表 `users/sessions/state/meta`
- [x] `server/lib/src/auth.dart`：PBKDF2(120k) 密码、会话 token、HttpOnly cookie
- [x] `server/lib/src/api.dart`：`/api/login`、`/api/logout`、`/api/me`、`/api/users`、`/api/state/<key>`、`/api/log`
- [x] 首启建 `admin` 并打印随机密码（只打一次，日志里不含明文哈希）
- [x] 客户端 `backend/api.dart`、`backend/store.dart`、`pages/sign_in_page.dart`
- [x] 实测：401/200、错误密码、重名 409、普通用户 403、用户数据隔离

## B. 媒体与曲库 — 完成

- [x] `server/lib/src/media.dart`：`/api/stream/<source>/<id>`（Range 透传、206/416、ETag）、`/api/img?u=&w=`（磁盘缓存）
- [x] `server/lib/src/library_routes.dart`：`/api/library`、`/scan`、`/cover`、`/lyrics`、`/folders`、`/search`
- [x] 路径白名单 `ServerConfig.allowsPath`（只允许音乐目录 + 封面缓存），越权 404
- [x] 首启后台扫描 + 索引落 JSON，重启不清空
- [x] 实测：WAV 整传、`bytes=0-1023`→206、`bytes=-512`→尾部、越界→416、`/etc/passwd`→404、封面 PNG 200、双语 LRC

## A2. 去 dart:io — 完成

`dart:io` 在 Web 上能编译、但任何调用都会抛异常，必须清干净：

- [x] 新增 `lib/platform_info.dart`（`defaultTargetPlatform` 替代 `Platform.*`）
- [x] 新增 `lib/backend/vfs.dart`（`readDoc/writeDoc/deleteDoc` = localStorage + 服务端镜像）
- [x] `state.dart`：prefs / player.json / search_history / released 全走 vfs；删客户端本地索引；曲库目录归服务端
- [x] `cover_color.dart`、`data.dart`、`cache/image_cache.dart`、`pages/plugin_*.dart`、`shell.dart`、`settings.dart`、`shortcuts*.dart` 去 io
- [x] `dart:io` 在 `lib/` 归零

## C. 插件宿主 — 完成

- [x] `server/native/build.sh`：clang/gcc 编 `libypm_qjs.{so,dylib}`（QuickJS amalgam + C shim）
- [x] `server/lib/plugin/qjs.dart`：去掉 `@Native`/`@DefaultAsset`，改 `DynamicLibrary.open` + `lookupFunction`；
      查找顺序 `YPM_QJS_LIB` → exe 同目录 → `native/out/` → `<prefix>/lib/`
- [x] `server/lib/src/plugin_routes.dart`：11 条路由（list/reload/invoke/settings/language/locale/icon/fetch/install/discard/latest-version）
- [x] 安装走「服务器目录 / GitHub 链接」，Web 上隐藏「选择本地文件夹」
- [x] 实测：`demo` 插件 `invoke search` → `{"tracks":[{"name":"hello 晴"}]}`；
      **编译后的 exe + 同目录 .dylib** 也能起插件（即 Docker 布局）

## D. 收藏与搜索 — 完成

- [x] `db.dart`：`favorites(user_id, key, json, added_at)`
- [x] `server/lib/src/favorites_routes.dart`：`GET /api/favorites`、`POST /api/favorites`、`POST /api/favorites/batch`
- [x] `GET /api/library/search?q=&kind=` 走 `LocalSource.search`（大小写折叠、中文子串）
- [x] 客户端：`Op.like/isLiked/playlists/playlist` 接入本地源；红心走服务端；曲库出现「我喜欢的音乐」
- [x] 实测：点红心后 `GET /api/favorites` 有记录、取消后清空、刷新页面红心仍在

**偏差：FTS5 未采用。** 实测 `unicode61` 只支持前缀匹配（`七里` 搜不到 `七里香`），
`trigram` 又不支持 2 字中文查询，语义都比现在的 `contains` 差，故保留服务端子串搜索。

## F. 迷你播放器（Document PiP）— 2026-12-01

- [x] `web/pip.js`：380×220 置顶小窗，自带 CSS —— Archivo + 同一套 CJK fallback、
      22px 圆角、亮/暗主题 token 由 Dart 注入、`0 12px 32px -8px` 阴影、6% 描边
- [x] 图标不用位图：`mask-image` 直接复用 `assets/icons/*.svg`，与播放条像素一致
- [x] 窗口内容：封面 + 标题 + 艺人 + 三行歌词（当前行高亮、双语副行、点行 seek）
      + 进度条（CSS 补间，`performance.now()` 锚定，后台标签页不漂移）+ 时间
      + 上一首 / 播放暂停 / 下一首 + 音量拖动与静音 + 红心 + 关闭
- [x] 键盘：Space 播放暂停、←→ 切歌、↑↓ 音量；`prefers-reduced-motion` 关过渡
- [x] 尺寸自适应：`@media` 四档（≤118 / 140 / 196px，≥296px），拖窄拖高都不塌
- [x] 降级：非 Chromium 走 `window.open` 小窗；两者都失败回传 `blocked` 并 toast
- [x] 封面缺失：虚线空框改成「音符字形 + raised 底」占位；双击封面拉回主窗口
- [x] 尺寸兜底：`requestWindow` 的 380×220 在 Chrome 里只是 hint（实测开成 1210×752），
      mount 后用 `fit()` 调 `resizeTo` 收一次，之后用户手动改尺寸不再干预
- [x] `lib/pip/`：`pip_snapshot`（纯函数 + 单测）、`pip_bridge`（`js_interop_unsafe`，回调保活）、
      `pip_controller`（250ms ticker + 签名去抖，10Hz 进度不会 10Hz 重建 DOM）、`pip_icon`（自绘）
- [x] 底栏 `_PipSeg`：窗口宽 >1100 才显示，打开时下方出小圆点
- [x] 9 语言 ARB（`miniPip` / `miniPipClose` / `toastPipBlocked`）+ `flutter gen-l10n`
- [x] 真实窗口取证：有头 Chrome 打开 PiP 窗，抓到 `晴天` 三行双语歌词、
      heart/previous/pause/next/volume/close 六个图标、`0:00 / 1:30`，无 `undefined`/`NaN`

## 设置页去桌面残留 — 完成

- [x] 删播放区块三个死开关（`keepRunning`/`trackChangeNotification`/`island` 及其字段）
- [x] `WindowButtons` Web 上不显示；`_syncWindowPrefs` 删除
- [x] 快捷键：Web 换一套避开浏览器保留键（Shift+数字切页、⌘⇧S 随机），隐藏「全局快捷键」卡片与全局列
- [x] 存储面板改为**服务端卷空间**：大字=磁盘已用，副标 `/ 共 460.4 GB`，
      进度条=音频/图片/封面/其他，一行 `剩余 205.5 GB · 曲库 2 首 · 31 KB`；按钮只清缓存不动曲库
- [x] `lib/version.dart` 集中 `appVersionWeb`/`repoPage`（占位）/`releasesPage`；服务端 `YPM_REPO_URL` 下发
- [x] 关于页：`3.0.0-web（Web/NAS 改造版）`、GitHub 行「源码（Web 改造版）· 基于上游」
- [x] Web 上隐藏「日志文件」行（服务端没有可打开的 Finder 窗口）
- [x] 9 语言 ARB 同步 + `flutter gen-l10n`

## G. 传输性能 — 2026-12-01

起因：辉哥问「是不是有性能问题」。逐层测下来，业务代码没有典型卡顿源，**瓶颈在静态资源传输与缓存策略**。

体检结论：

| 层 | 指标 | 结论 |
| --- | --- | --- |
| 服务端接口 | `/api/health` 0.9–1.3 ms，`/api/library/tracks` 0.9 ms | 正常 |
| 全局状态 | 挂在 AppState 上的只有 4 处（main / media_session / pip / 内部），且只在主题、语言变化时整树重建 | 正常 |
| 播放进度 | 10 Hz 只走 `pos`，`DistinctListenable` 按秒去重后才通知 | 正常 |
| 列表 | 6 处 `ListView.builder`，无「Column 全量渲染」 | 正常 |
| 可视化 | `PlayingBars` 仅在像素位移 >0.5px 时 repaint，不 rebuild / 不 relayout | 正常 |
| 落盘 | 播放位置 2 秒去抖 | 正常 |

四个真问题（前两个在服务端，后两个在构建产物；全部已修）：

1. **静态资源零压缩**。`main.dart.js` 7 565 475 B、`canvaskit.wasm` 7 315 452 B 原样下发，首屏合计约 15.7 MB。
   现按 `Accept-Encoding` 流式 gzip（`.js/.mjs/.json/.css/.html/.svg/.wasm/.ttf/.otf/.xml/.map/.txt`），
   已压缩格式（png/jpg/woff2/音频）跳过。实测：
   `main.dart.js` 7 565 475 → **1 902 284（-75%）**、`canvaskit.wasm` 7 315 452 → **2 955 725（-60%）**、
   `Archivo-700.ttf` 121 440 → **43 741（-64%）**、png 不压。
2. **缓存策略让升级看起来「没生效」**。Flutter 产物名不带 hash，原来却给
   `public, max-age=31536000, immutable`：访问过一次的浏览器一年内都吃旧 JS，
   表现就是「改了没反应 / 像卡住」，只能 ⌘⇧R。
   现改为 `cache-control: no-cache` + 强 ETag（size/mtime/编码），命中走 304。
   实测二次访问 `status=304 bytes=0`；文件一改 mtime 变、ETag 变，立刻拿到新版。

3. **CanvasKit 从 gstatic CDN 拉**（比压缩严重得多）。构建产物 `useLocalCanvasKit` 未设置，
   `flutter_bootstrap` 于是去 `https://www.gstatic.com/flutter-canvaskit/<rev>/` 取 7.3 MB，
   本地 `canvaskit/` 完全没被使用。国内网络下这一步常几十秒甚至失败 → 白屏。
   改 `web/index.html` 为官方模板（`{{flutter_js}}` + `{{flutter_build_config}}`）并显式
   `canvasKitBaseUrl: 'canvaskit/'`（相对 `<base href>`，反代子路径同样正确）。
4. **旧 Service Worker 残留**。之前版本注册过 SW，会一直返回它缓存的旧 `main.dart.js`，
   强刷也未必顶用。入口加一次性注销 + 清 CacheStorage（仅在确有注册时执行，老用户清一次即止）。

测试：新增 `server/test/web_static_test.dart` 9 项（gzip 往返、`q=0`、png 不压、304、两种编码 ETag 不同、
深链回退、缺构建 503、越界不泄露、Vary 头），全量 **153 通过 / 0 失败，7.5 s**。

端到端验证：新增 `server/tool/verify_web.js`（纯 HTTP，不起浏览器），断言
「入口指向本地 CanvasKit」「每个 gzip 响应解压后与磁盘文件 SHA-256 一致」「二次访问 304 / 0 B」
「Chrome 实际加载的 `canvaskit/chromium/` 两份可服务」。实测 Chrome 首屏 **14.04 MB → 4.46 MB（-68%）**，
全部检查通过；入口两个内联脚本 `new Function` 语法校验 0 错误，`main.dart.js` / `pip.js` `node --check` 通过，
无未替换占位符。

真实渲染验收（2026-12-01 19:57）：在内置浏览器里打开应用，临时注入的启动探针回传
`canvas=1(1184x1488) scene=1 glass=1 resources=28 failed=1 bad=me:401`，无 `error` / `unhandledrejection`；
传输仅 14 KB，说明资产走的是 304 而不是重下。探针验完即移除，最终构建产物已确认 0 残留，
并再次启动成功（客户端日志 `YesPlayMusic web client starting`）。

未做（可选）：构建期预生成 `.gz`（省掉首次约 130 ms 压缩）、切 `--wasm`/skwasm 渲染器
（更快，但要重测观感与兼容性）。

## 验收记录

| 项 | 方式 | 结果 |
| --- | --- | --- |
| 服务端测试 | `dart test`（server） | 153 通过 / 0 失败，7.5s |
| 静态检查 | `dart analyze` ×2 | 0 issue |
| 客户端测试 | `flutter test`（VM） | **不可用**：`dart:js_interop` 在 VM 上不存在，见下 |
| 前端构建 | `flutter build web --release --source-maps` | 成功（53 MB） |
| 存储面板 | CDP 截图 | 真实磁盘数字，非假数据 |
| 关于页 | CDP 截图 | 版本/改造说明正确 |
| 插件 | curl | list 起 isolate，invoke 返回插件结果 |
| 收藏 | curl + 截图 | 红心刷新不丢 |
| 容器布局 | 编译 exe + 同目录 .dylib | 插件正常加载 |
| 真实浏览器渲染 | 内置浏览器预览 + 临时启动探针（回传 canvas 尺寸、资源数、错误） | **canvas=1（1184×1488）**、scene/glass 各 1、28 请求仅 `me:401`（未登录）、0 JS 错误 |
| 静态资源压缩 | curl 对比裸传 / gzip / 304 | js -75%、wasm -60%、字体 -64%，二次访问 0 字节 |
| 迷你播放器 | 有头 Chrome 真实 PiP 窗 + CDP 读 DOM | 三行双语歌词、六个图标、时间进度均正确；**按钮点击未自动化验证**，见偏差 |

## 过程中修掉的坑（防复发）

1. `shelf_router` 的 `mount('/')` 不匹配子路径 → 逐个 `install(router)`。
2. `dart:io` 在 Web 上编译通过但调用即抛 → 全量去 io。
3. Splash 用 `Text` 缺 `Directionality` → 整页灰屏；补 `Directionality` + `Overlay`。
4. `me()` 把 401 当异常 → 永远进不了登录页；改 401 返回 null。
5. 登录页用 Material `TextField` 在无 `MaterialApp` 下缺本地化崩溃 → 换项目自带 `InputBox`，**视觉零改动**。
6. `~/flutter/bin/dart` 这个包装脚本会在 `~/flutter/bin/cache` 写 stamp，沙箱里被拦 →
   跑测试请直接用 `~/flutter/bin/cache/dart-sdk/bin/dart`。
7. `local_source_test` 用 `mkfifo` 造「卡住的读」，worker 阻塞在 `open(2)` 里杀不掉，
   测试进程退出时无限等该 isolate → 测试末尾补一个 writer 让读返回。
8. `server/lib/l10n/messages.dart` 由脚本生成时把参数写成了字面量
   （`{'seconds': 'seconds'}`），导致所有带参文案显示 `seconds` 这种占位名 → 全量修正为 `'$seconds'`。
9. 服务端文案默认英文，测试里硬编码中文断言会挂 → 改断言 `L.tabAlbums` 或语言无关片段。

## 已知偏差 / 风险

- **Docker 镜像未实际构建**（本机无 docker/podman）。已逐条静态核对：`dart:stable` 现基于
  `debian:trixie-slim`，故运行时基座从 bookworm 改为 trixie 并 `COPY --from=dart:stable /runtime/ /`，
  避免 AOT 二进制的 glibc 不匹配；`mkdir -p /out` 已补。首次 `docker compose up --build` 仍需在 NAS 上验证。
- **客户端 widget 测试跑不了**：`lib/media_session.dart`、`backend/store.dart`、`backend/vfs.dart` 直接用
  `package:web` / `dart:js_interop`，这些库在 VM 上不存在，`flutter test` 编译即失败
  （`Dart library 'dart:js_interop' is not available on this platform`）。
  试过 `flutter test --platform chrome`，本机跑 27 分钟无输出（Chrome 测试通道起不来），已停掉。
  客户端的验收因此只有两条：`dart analyze` 0 issue + 真浏览器 CDP 截图。要在 CI 里补测试，需要先把
  这些 web-only 引用收进条件导入。
- 仓库地址仍是占位 `https://github.com/your-name/yesplaymusic-web`，上线前改 `YPM_REPO_URL` 或 `lib/version.dart`。
- 插件是**服务端全局单例**；按用户隔离的只有 `state` 与 `favorites`。
- 曲库目录填的是**服务端**路径（浏览器看不到 NAS 文件系统），设置页有提示。
- 增量扫描与 NFC 归一化未做：全量扫描 + JSON 索引够用（万首级秒级）。
- **本机不能跑浏览器自动化**（辉哥 2026-12-01 明确）：每次起有头 Chrome 都会把机器拖卡，
  且本机 Chrome 渲染进程会 `Inspector.targetCrashed`，CDP 调用全部无响应。验收一律改为
  「人工点一下 + 反馈现象」或纯静态核对（选择器/图标/命令三张表都能脚本查）。
- **PiP 按钮的鼠标点击没有被自动化验证**：Flutter 画进 canvas，没有 DOM 可测量；
  `Page.captureScreenshot` 默认还输出缩放图（1088 宽 vs CSS 1440），按比例换算的坐标一直没打中底栏最右那一段。
  `navigator.userActivation.isActive` 实测为 `true`，说明浏览器没拦；`ypmPip.open()`（带 userGesture）
  已实测能开出正确内容的窗。**人工点一次按钮即可闭环**，代码路径是 `_PipSeg.onTap → pip.toggle → bridge.open()`。
- Document PiP 仅 Chromium 116+（https 或 localhost）；Safari / Firefox 走 `window.open` 降级小窗，
  再失败回传 `blocked` 并 toast。
- PiP 窗尺寸：Chrome 把 `requestWindow({width,height})` 当 hint，实测按主窗尺寸打开（1210×752），
  已在 mount 后 `resizeTo(380,220)` 兜底；用户之后手动拖拽的尺寸不受影响。

## 待办

- [ ] PiP 按钮人工点一次确认（自动化坐标没打中，功能本身已用 `open()` 验证）
- [ ] PiP 窗在 380×220 / 拖窄 / 拖高三种尺寸下的观感复核（`?pipPreview=1` 可直接看）
- [ ] 可选：构建期预压缩 `.gz`；或 `flutter build web --wasm` 换 skwasm 渲染器
- [ ] Docker 首次构建验证（NAS）
- [ ] 仓库地址替换为真实地址

## 2026-12-01 浏览器 / NAS 二次适配

- 插件播放：在线 `stream` 结果统一转为同源 `/api/stream` 地址；短时间缓存插件签名 URL 和请求头，Range 请求复用同一结果，回传音质、码率、大小与 ReplayGain 信息。
- 图片代理：限制浏览器输入的图片 URL 为公网 HTTP(S)，手动跟随并逐跳校验重定向，连接建立后再检查实际对端 IP，降低 SSRF 与 DNS rebinding 风险。
- 插件权限：NAS 本地程序权限持久化在服务端数据库，仅管理员可以授予或撤销；插件安装、卸载、设置也由管理员控制；普通用户获取插件列表时不会拿到文本/密码配置。
- 浏览器多用户：服务端插件保持全局共享，浏览器禁用插件仅影响该浏览器；用户状态在登录后从服务端恢复，删除也同步到服务端。
- 曲库：扫描接口限制为管理员，增加扫描冷却；服务端文件路径检查真实路径并拒绝越界符号链接；显式删除全部音乐目录后，重启不会自动恢复默认目录。
- 认证：密码重置会撤销旧会话；服务端校验 90 天会话最长寿命；HTTPS 请求的登录 Cookie 加 `Secure`。
- 容器：Dockerfile 使用非 root 运行用户，Compose 支持设置 NAS 目录拥有者 UID/GID；替换 `your-name` 仓库占位值。
- 桌面残留：移除网页端“打开客户端文件管理器”入口；`host.openURL` 与 `host.webSignIn` 明确标记为浏览器版不支持；`host.spawn` / `host.ipc` 仅作用于容器内部。
- 文档：添加 `DEPLOY.zh-CN.md`，并将 README、安全指南和插件指南调整为 Web / NAS 语义。

本轮没有 Dart / Flutter / Docker 工具链，未执行 Dart 分析、Dart 测试或 Docker 镜像构建。新增了公网 URL 和符号链接路径测试，必须在具备 Dart SDK 的环境中运行后才能视为通过。

## 2026-12-02 第一阶段：浏览器播放与客户端适配

- 音频启动：Flutter 启动时注册页面手势监听，在首次点击 / 按键时预热共享 `AudioContext`；播放器复用该上下文。
- 播放恢复：切歌清零旧时长；恢复进度延后到媒体元数据可用后应用；当前音频元素的 `playing` / `pause` / `error` 同步应用状态；下一首播放 Promise 异常会显示错误。
- 快捷键：Web 默认上一首 / 下一首 / 音量等由 `Alt+方向键` 迁移为 `Alt+Shift+方向键`，静音改为 `Alt+Shift+M`；系统全局快捷键保持关闭。快捷键配置版本升为 2，迁移旧默认值并保留自定义键位。
- Media Session：增加安全上下文与 API 可用性检测；元数据签名包括曲名 / 歌手 / 专辑 / 封面；校验 seek 参数。
- 新增 `test/shortcut_config_test.dart`，覆盖 Web 默认键位、旧配置迁移和自定义键位保留。
- 详细记录见 `STEP1-REPORT.zh-CN.md`。

验收边界：本轮 `git diff --check` 通过；当前工作环境没有 Dart / Flutter SDK，故没有运行格式化、analyze、测试、Web 构建或真实浏览器验收。**第一阶段代码已修改，运行时验证仍待在 CachyOS / NAS 环境完成。**


## H. 多浏览器插件生命周期与客户端交互 — 2026-12-02

- [x] `server/lib/util/keyed_mutex.dart`：按插件 ID 串行化生命周期操作，不同插件不互相阻塞；新增同键串行、异键并行、异常释放三项测试。
- [x] 服务端 `/list`、`reload`、本地程序授权变更、安装、卸载、安装包丢弃统一使用插件级锁；列表请求在锁内重新读取权限，避免读取到等待期间已过期的授权值。
- [x] 旧插件停止回调只允许更新当前仍在运行映射中的同一实例，避免旧 isolate 的延迟回调覆盖新实例。
- [x] 插件运行语言改为 NAS 级持久化设置：新增原子初始化接口和 `/api/plugins/language` 更新接口，一次更新并广播所有运行中的插件；旧的 `/api/plugins/<id>/language` 保留为兼容别名。首次初始化只写入一次，不会被不同浏览器的启动语言互相覆盖。
- [x] 浏览器端将语言更新合并为单一请求队列；首次仅由管理员原子初始化 NAS 语言，之后只在管理员主动切换界面语言时更新，不会因不同浏览器启动而互相覆盖。
- [x] 普通用户不再看到插件账号登录/退出按钮，并在插件设置、个人主页显示 NAS 管理员统一管理提示。
- [x] 二维码登录弹窗按可用视口缩放并允许滚动，避免窄屏/低高度下 QR 界面溢出。
- [x] 插件图标 URL 加版本参数，插件升级后浏览器不会长期沿用旧图标缓存。
- [x] 英文、简体中文、繁体中文、德语、西班牙语、法语、日语、韩语、俄语文案同步；中英文插件指南说明 NAS 级多浏览器共享行为。

**验证限制：** 当前工作环境未安装 Dart / Flutter SDK，尚未运行 `dart format`、`dart analyze`、`flutter gen-l10n`、`flutter test` 或 `flutter build web`，也未做多浏览器真实交互测试。新增测试和生成本地化代码已按现有格式静态修改，但必须在有对应 SDK 的环境中运行验证后才可视为验收通过。


## 2026-12-03：桌面 Web 边界与服务端遗留入口收敛

- 移除 MCP 配置模型中的本地监听端口及可关闭鉴权字段；旧用户状态中的 `port` / `requireAuth` 会被忽略，保存后自然迁移为无端口、强制 Token 的配置。
- `/api/mcp/config` 不再持久化本地监听端口；MCP endpoint 始终由当前 Web/NAS 请求主机、反向代理前缀或 `YPM_PUBLIC_URL` 推导。
- stdio bridge 改为必须显式提供 NAS MCP URL（`--url` / `YPM_MCP_URL`），移除 localhost 默认连接及 macOS 桌面应用自动唤醒逻辑。
- 移除未被当前 Web 客户端引用的旧桌面本地 MCP Server 与图片缓存副本（`deferred/mcp/`、`deferred/image_cache.dart`）；保留 `lib/mcp/` 上游工具注册表、`lib/cache/image_cache.dart` 与浏览器执行桥接。
- 将健康检查、版本信息、客户端日志路由从服务启动组合根抽离到 `SystemRoutes`；`server.dart` 只负责服务组装、生命周期与静态资源回退。
- MCP 配置页改为只展示服务端返回的真实 endpoint；客户端生成的 HTTP / stdio 配置始终附带 Bearer Token。
- 本批改动保留现有 MCP Streamable HTTP、浏览器执行桥接、上游工具注册表和桌面 Web UI，不引入移动端适配。
- 验证：新增 MCP 配置迁移及服务系统路由测试；Dart/Flutter SDK 和 Docker 环境未在此执行上下文提供，需由统一 CI 完成静态检查、测试和 Web/Docker 构建。
