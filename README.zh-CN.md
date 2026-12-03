<div align="center">

# webMusic

**基于 YesPlayMusic 修改的浏览器 / NAS 音乐播放器，音乐源由插件提供**

Web · NAS · Docker

[![CI](https://img.shields.io/github/actions/workflow/status/strange-dragon/webMusic/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/strange-dragon/webMusic/actions/workflows/ci.yml)

[![Release](https://img.shields.io/github/v/release/strange-dragon/webMusic?style=flat-square&color=D6B0FA)](https://github.com/strange-dragon/webMusic/releases/latest)
[![License](https://img.shields.io/badge/license-GPL--3.0-8FE3C0?style=flat-square)](./LICENSE)

[English](README.md) | 简体中文

[部署](#部署) · [功能](#功能) · [截图](#截图) · [安装插件](#安装插件) · [开发插件](#开发插件) · [功能限制](#功能限制) · [架构说明](docs/architecture.zh-CN.md) · [HTTP API](docs/api.zh-CN.md) · [从源码构建](#从源码构建)

</div>

## 这是什么

webMusic 是基于上游 YesPlayMusic 3.1.1 Flutter 桌面版修改的浏览器 / NAS 项目。尽量沿用原版 Flutter 页面、播放器状态、歌曲模型和 `plugin.json` 插件协议；桌面独有能力则替换为浏览器 API 或 NAS 服务端实现。

原版桌面项目及上游代码见 [YesPlayMusic 仓库](https://github.com/qier222/YesPlayMusic)。

本分支不内置在线音乐服务：本地音乐由 NAS 扫描和播放，在线曲库、歌单、歌词及评论由插件提供。插件运行在 NAS 服务端 QuickJS 沙箱中。

## 部署

本分支不提供 macOS、Windows 或 Linux 桌面安装包。先构建 Flutter Web，再使用 Docker Compose 启动 NAS 服务端。完整步骤见 [NAS / Web 部署说明](DEPLOY.zh-CN.md)。

如需原版桌面播放器，请前往[上游 Releases](https://github.com/qier222/YesPlayMusic/releases/latest)。

## 功能

- **唱片架式的音乐库**：专辑像书脊一样排在架上，按标题或发行时间排列；歌曲按加入时间分月显示，艺人以气泡呈现。
- **3D Coverflow**：拖拽、滚轮或方向键翻阅专辑、歌单、歌曲和艺人，点一下就播放。
- **封面取色**：专辑页、正在播放页的背景跟随封面主色；6 种主题色可选（丁香紫、天蓝、薄荷、日光、玫瑰、橙焰）。
- **正在播放**：歌词和翻译、播放队列、相似歌曲、歌曲评论，同一页里切换。
- **NAS 本地音乐**：扫描挂载到服务端的音乐目录，读取标签、内嵌封面和 `.lrc` 歌词，支持 FLAC、MP3、M4A、WAV、AIFF、OGG、OPUS、APE 等格式。
- **多个音乐源**：本地音乐和提供搜索或曲库的插件都是独立的音乐源，点击或右键左下角头像即可切换；首页、发现、搜索、专辑、歌手、歌单都由当前音乐源提供。
- **浏览器媒体集成**：支持 Media Session 的浏览器可向系统媒体面板提供曲名、封面和播放状态，并接收媒体键操作；具体能力取决于浏览器。
- **键盘操作**：常用操作都有快捷键，打字时不会误触。

迷你播放器在浏览器暴露 [Document Picture-in-Picture API](https://developer.mozilla.org/en-US/docs/Web/API/Document_Picture-in-Picture_API) 时使用（Chromium 116+ 完整支持；Firefox 151 目前列为预览支持，实际取决于浏览器版本、通道及配置）。Safari 不支持 Document PiP；它的视频 PiP 只能承载 video 元素，不能显示这套自定义歌词界面。没有 Document PiP 的环境会降级为普通弹出窗口或标签页；弹窗可能被拦截，也无法保证始终置顶，因此不等同于系统级画中画。音乐库扫描由 NAS 执行，会显示进度，也可以取消。

### 截图

<table>
  <tr>
    <td colspan="2" align="center"><img src="docs/screenshots/library_ad704.webp" alt="音乐库" width="100%" /><br /><sub>音乐库：专辑排在唱片架上，下方按发行时间定位</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/coverflow_030e9.webp" alt="Coverflow" width="100%" /><br /><sub>3D Coverflow</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/album_8f721.webp" alt="专辑" width="100%" /><br /><sub>专辑：背景跟随封面主色</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/now-playing_f8359.webp" alt="正在播放" width="100%" /><br /><sub>正在播放：歌词和翻译</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/comments_5814b.webp" alt="评论" width="100%" /><br /><sub>正在播放：歌曲评论</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/home_73ccc.webp" alt="首页" width="100%" /><br /><sub>首页：由当前音乐源提供</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/search_c66d2.webp" alt="搜索" width="100%" /><br /><sub>搜索</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/playlist_0cce6.webp" alt="歌单" width="100%" /><br /><sub>歌单</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/artist_cff1f.webp" alt="歌手" width="100%" /><br /><sub>歌手</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/settings-general_7ac6d.webp" alt="设置" width="100%" /><br /><sub>设置：6 种主题色</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/settings-plugins_3829d.webp" alt="插件" width="100%" /><br /><sub>设置：插件</sub></td>
  </tr>
</table>

## 安装插件

**官方插件**

| 插件     | 适用于                                                       |
| -------- | ------------------------------------------------------------ |
| Emby     | Emby 服务器                                                  |
| Jellyfin | Jellyfin 服务器                                              |
| Plex     | Plex 服务器                                                  |
| Subsonic | Navidrome、Gonic、Airsonic、Ampache 等兼容 Subsonic 的服务器 |
| WebDAV   | NAS、Nextcloud、OpenList / AList 等 WebDAV 服务器（尚未发布） |
| Last.fm | 用自己的 API key 把听歌记录上报到 Last.fm（尚未发布） |
| ListenBrainz | 把听歌记录上报到 ListenBrainz 或兼容的自建服务（尚未发布） |
| Discord | 在 Discord 个人资料上显示正在听的歌（尚未发布） |

**第三方插件**：在 GitHub 上搜索 [`yesplaymusic-plugin`](https://github.com/topics/yesplaymusic-plugin) topic。发布插件时也请给仓库加上这个 topic。

**安装方法**：设置 → 插件 → 安装插件。官方插件点一下就能装；第三方插件粘贴 GitHub 仓库、Release 或 .zip 链接，也可以填写 NAS 容器可访问的服务端插件目录；浏览器不能读取客户端电脑上的任意本地文件夹。如果插件提供音乐源，装好后点击或右键左下角头像即可切换。

**安全**：安装插件等于在 NAS 容器中运行别人写的代码，请只安装信任的插件。应用对插件做的限制见 [SECURITY.zh-CN.md](SECURITY.zh-CN.md)，主要有：

- 每个插件跑在独立的 QuickJS 沙箱里，不能直接读写文件或启动进程，有内存和超时限制；
- 只能访问 `permissions.network` 里声明的网站；
- 只能连接 `permissions.ipc` 里声明的容器内 IPC 通道；
- 启动容器内程序（比如 `yt-dlp`）要在清单里声明，并由 NAS 管理员单独授权。

## 开发插件

一个插件就是一份 `plugin.json` 加一个 JavaScript 模块，导出哪些函数，应用就显示哪些功能。

首页和发现页由插件自己组织：应用内置了多种组件（特殊模式卡片、横向卡片架、歌曲翻页网格、排行榜、卡片网格），插件可以自由组合。需要其他形态的组件，请[提 Issue](https://github.com/strange-dragon/webMusic/issues/new/choose)。

完整接口见 [插件开发指南](docs/plugins.zh-CN.md)。

## 功能限制

NAS 版本已提供带鉴权的 MCP Streamable HTTP 服务端入口。连接方式和限制见 [MCP 使用说明](docs/mcp.zh-CN.md)；播放控制及音乐源工具需要保持一个已登录的 webMusic 浏览器页面在线。


## 从源码构建

需要与项目依赖匹配的 Flutter SDK，以及支持 Docker Compose 的 NAS：

```sh
flutter pub get
flutter build web --release
docker compose up -d --build
```

Dockerfile 会复制 `build/web`，所以每次更新都要先重新构建 Web。音乐目录以只读方式挂载，`data/` 需持久化并备份。详细说明见 [DEPLOY.zh-CN.md](DEPLOY.zh-CN.md)。

## 反馈

- 问题和建议请提 [Issue](https://github.com/strange-dragon/webMusic/issues/new/choose)。
- 安全问题请私下报告，见 [SECURITY.zh-CN.md](SECURITY.zh-CN.md)。

## 协议

[GPL-3.0](LICENSE)。使用的第三方组件及其协议见 [THIRD_PARTY_NOTICES.zh-CN.md](THIRD_PARTY_NOTICES.zh-CN.md)，版本变化见 [CHANGELOG.md](CHANGELOG.md)。
