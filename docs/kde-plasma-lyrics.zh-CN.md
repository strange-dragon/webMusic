# KDE Plasma 歌词集成技术方案

> 状态：设计阶段。本文定义可选的 Linux/KDE 桌面集成边界，不代表功能已经实现。

## 目标

在 CachyOS + KDE Plasma + Firefox 环境中，为正在 NAS / Web 页面播放的 webMusic 提供：

1. KDE 桌面歌词（Plasma 小部件或独立悬浮歌词窗）。
2. KDE 系统媒体控制与硬件媒体键。
3. 从桌面控制播放、暂停、上一首、下一首和进度。
4. 桌面歌词与网页播放器保持同一份播放状态、歌词时间轴和翻译模式。

桌面集成必须是可选组件。webMusic 的 Web / NAS / Docker 部署不能依赖 KDE、D-Bus、Firefox 扩展或本机守护进程。

## 现状审计

当前 main 已有以下能力：

- `lib/pip/pip_controller.dart` 从 AppState 生成轻量播放快照，包含歌曲信息、封面、播放状态、音量、进度和前后歌词。
- `web/pip.js` 提供独立迷你窗口；Chromium 使用 Document Picture-in-Picture，其他浏览器走弹出窗口降级路径。
- PiP 窗口支持歌词点击跳转、播放控制、切歌、音量和进度拖动。
- `lib/media_session_web.dart` 已接入 Media Session API，可向支持的浏览器 / 系统媒体面板发布歌曲元数据、封面、播放状态和媒体控制。

这些能力应继续复用。不能再造第二套播放器状态或歌词解析器。

## 为什么不能只靠网页完成 KDE 状态栏歌词

Web 页面没有权限直接创建 Plasma 原生面板控件，也不能直接注册任意 D-Bus 服务。Media Session 主要解决系统媒体元数据和媒体键，不包含通用歌词展示接口。因此，状态栏歌词需要一个用户主动安装的桌面侧组件。

## 推荐架构

采用三个可独立升级的组件：

```text
webMusic Web（NAS / HTTPS）
    │ 结构化播放快照、桌面控制命令
    ▼
Firefox WebExtension
    │ Native Messaging（Firefox 官方本机通信通道）
    ▼
本机 Native Messaging Host（用户会话）
    │ D-Bus
    ├── MPRIS：标准媒体元数据、状态、进度和控制
    └── webMusic Lyrics：当前 / 上一句 / 下一句、翻译、时间戳
             │
             ▼
      KDE Plasma Lyrics Widget
      或独立悬浮歌词窗
```

### 1. Web 页面

在现有 AppState / PipSnapshot 的基础上增加明确版本号的桌面消息协议。消息只包含必要字段：

- track：稳定歌曲 key、标题、艺人、专辑、封面 URL。
- playback：playing、position、duration、volume、muted。
- lyrics：当前行、前后行、毫秒时间戳、原文和翻译。
- capabilities：当前音乐源是否允许 seek、like、切歌等操作。

不要把整个 AppState、用户凭据、插件配置或任意 API 响应传给桌面端。位置更新应节流；歌曲、歌词行、播放状态变化即时推送。

### 2. Firefox 扩展与 Native Messaging

- 扩展仅允许来自用户配置的 webMusic HTTPS 源的页面建立桥接。
- 页面与扩展之间使用有版本号、固定类型和字段白名单的消息。
- 扩展通过 Firefox Native Messaging 启动本机 host；不开放任意 TCP 端口。
- host 只接受固定 schema 和有限命令，不执行 shell、不接受任意 D-Bus 方法名。
- 对播放控制、seek、音量等命令做数值范围校验。
- 不转发登录 Cookie、访问令牌、插件代码或任意网页内容。
- Native Messaging host manifest 只注册到 Firefox，不要求 root 常驻服务。

### 3. 本机 D-Bus Host

建议使用 Rust + zbus 实现用户态进程：

- 注册标准 MPRIS 服务，供 KDE 媒体控制器、媒体键和兼容客户端使用。
- 通过独立、带版本号的 D-Bus 接口发布歌词行和翻译。
- 进程只在 Firefox Native Messaging 连接期间运行；断开后清空播放状态并释放服务。
- 不需要监听 LAN，不需要 root 权限，也不需要访问 NAS 音乐目录。

MPRIS 负责标准媒体控制；歌词属于 webMusic 扩展接口，避免把非标准字段塞入 MPRIS 元数据。

### 4. KDE 展示层

优先开发 Plasma 6 小部件：

- 面板模式显示当前歌词，可选原文 / 翻译 / 双行。
- 点击歌词可 seek；点击歌曲标题可打开 webMusic 页面。
- 可配置字体、字号、最大宽度、对齐、背景透明度和是否显示前后句。
- 面板空间不足时可切换为独立悬浮窗。
- 所有设置由 Plasma 小部件管理，不污染 NAS Web 设置。

## 关键兼容性与安全约束

- Firefox 扩展需要用户明确安装；不能假设网页能静默安装本机组件。
- Native Messaging host 与扩展 ID / manifest 必须匹配，打包时提供可验证的安装脚本和卸载脚本。
- KDE Plasma 5 与 6 的小部件 API 可能不同；首个目标限定 Plasma 6，避免一开始维护两套 UI。
- Web 页面在 HTTPS 部署；本机桥接不通过暴露 LAN 的 HTTP/WebSocket 端口实现。
- 多个 webMusic 标签页同时存在时，只允许一个活动播放源持有桌面控制权；按最近用户交互 / 实际播放状态仲裁，不能让后台旧标签覆盖新标签。
- 浏览器关闭、扩展断开、NAS 离线时，桌面组件必须进入明确的 disconnected 状态，不显示过期歌词。
- 本机组件不可成为 Web / NAS 容器运行的前置依赖。

## 分阶段实施

### Phase 1：消息协议与浏览器桥接

- 定义并测试桌面消息 schema、版本协商、节流和多标签仲裁。
- 开发 Firefox 扩展及 Native Messaging Host 最小原型。
- 验证仅能连接配置的 webMusic 源，且 host 不暴露网络监听端口。
- 先用 D-Bus 调试客户端验证歌曲、歌词、进度和控制命令。

### Phase 2：MPRIS 与 Plasma 歌词小部件

- 完成 MPRIS 元数据、播放状态、进度和控制。
- 实现 Plasma 6 面板歌词小部件。
- 加入断线清理、标签页切换、重连和权限测试。

### Phase 3：打包与体验完善

- 提供 CachyOS / Arch 安装包或用户级安装脚本。
- 提供 Firefox 扩展安装、Native Messaging host 注册和完整卸载流程。
- 提供配置界面、日志诊断和版本兼容检查。
- 验证 KDE 登录 / 注销、休眠唤醒和浏览器升级后的恢复行为。

## 验收标准

- Web / NAS / Docker 原有构建和运行不受桌面组件影响。
- Firefox 播放时，Plasma 歌词与网页歌词行一致，翻译模式一致，点击歌词能准确 seek。
- KDE 媒体面板及硬件媒体键能控制当前播放标签页。
- 关闭标签页或 Firefox 后，MPRIS 状态和歌词及时清空。
- 多标签页切换不会出现旧标签抢占或重复播放控制。
- 安装和卸载均不要求修改系统级配置，不遗留后台进程或监听端口。

## 本阶段不做的事情

- 不把 KDE / D-Bus / Firefox 扩展依赖加入 NAS Docker 镜像。
- 不重新实现音频引擎、歌词下载、歌词解析或歌曲队列。
- 不尝试由网页直接修改 Plasma 面板或系统托盘。
- 不以轮询公网服务或开放本机 LAN 端口作为桥接方案。
