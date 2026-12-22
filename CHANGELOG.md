# 更新日志

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

- 音频格式与音质：原始音源优先直出，保留插件音质设置；按需无损封装或转换不受支持的音频，保留采样率、精度和声道，并修复 ReplayGain 防削顶及 Firefox 启动等待。
- Audio format and quality: keep the original stream and explicit plugin quality preference; on-demand lossless compatibility preserves decoded sampling rate, sample precision and channels, with ReplayGain peak protection and Firefox playback-start recovery.

- 播放器控制统一为服务端权威会话：队列、选曲、循环/随机及控制动作由后端决定；浏览器保留原界面和本机音频输出，旧面板控制协议保持兼容。
- Playback controls now use a server-authoritative session for queue, track selection, repeat/shuffle and intents. The browser retains the existing UI and local audio output; the panel control contract remains compatible.

## [3.1.1-web] - 2026-12-02

- 同步上游 YesPlayMusic 3.1.1 的兼容改进，并保留 webMusic 的 NAS 服务端、多用户隔离和 MCP 安全实现。
- 新增印尼语、意大利语、荷兰语、波兰语、葡萄牙语、泰语、土耳其语和越南语界面语言。
- 修复真实鼠标点击菜单项目时，背景层提前关闭菜单的问题。
- 评论区统一收窄至 570px，评论数在空间不足时收缩，发布按钮与评论内容右缘对齐。
- 侧栏导航图标改用半透明颜色，让专辑封面背景可以透出。
- 修复插件运行时异常退出后，待处理的 UI 对话框和播放器快照请求未即时清理的问题。
- 播放队列预载：后台预取后续最多 5 首歌曲的歌词与封面颜色；音频仍交由浏览器和 NAS 缓存处理，不重复下载。
- 更新应用与 NAS API 版本标记为 3.1.1 / 3.1.1-web。

[Unreleased]: https://github.com/strange-dragon/webMusic/compare/v3.1.1-web...HEAD
[3.1.1-web]: https://github.com/strange-dragon/webMusic/tree/feature/upstream-plugin-parity