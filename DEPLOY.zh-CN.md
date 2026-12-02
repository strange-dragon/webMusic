# YesPlayMusic Web / NAS 部署

本分支沿用上游 YesPlayMusic 的 Flutter 页面、播放器状态、歌曲模型和插件协议；桌面文件访问与插件宿主迁移到 NAS 服务端，浏览器只负责界面、用户交互和音频播放。

## 构建浏览器端

需要安装与项目 `pubspec.yaml` 匹配的 Flutter SDK。项目根目录执行：

```bash
flutter pub get
flutter build web --release
```

Dockerfile 会复制 `build/web`，因此必须先完成 Web 构建；不要把旧版本的 `build/web` 与新服务端混用。

## 首次部署

在项目根目录准备持久化数据目录和音乐挂载目录：

```bash
mkdir -p data music
```

建议让容器以拥有 `data/` 目录的普通宿主机用户 UID/GID 运行。先确保 `data/` 归该普通用户所有，再以该用户身份执行下面的命令（不要在 root shell 里直接使用 `id -u`）：

```bash
printf 'PUID=%s\nPGID=%s\n' "$(id -u)" "$(id -g)" > .env
```

如果希望固定使用镜像默认 UID/GID 10001，也可以不创建 `.env`，并将 `data/` 的所有权设置为 `10001:10001`。将音乐放入 `music/`，或修改 `docker-compose.yml` 的挂载路径；音乐目录以只读方式挂载即可。然后启动：

```bash
docker compose up -d --build
```

首次启动时会创建 `admin` 账号，并在容器日志输出一次初始密码：

```bash
docker compose logs yesplaymusic
```

打开 `http://NAS地址:8080` 登录。`data/` 保存数据库、账号、插件、插件设置和缓存，必须备份。当前前端尚未提供完整的用户管理与改密页面，首次部署应限制在可信 LAN 或 VPN 内，不要直接暴露公网。

## UID/GID 与卷权限

镜像默认使用非 root 用户 UID/GID 10001。Compose 可通过 `.env` 的 `PUID`、`PGID` 覆盖。确保 `data/` 对应 UID/GID 可读写。不要为了绕开权限问题把容器改为 root。

## HTTPS 与反向代理

建议通过 NAS 反向代理启用 HTTPS，并转发 `Host` 和 `X-Forwarded-Proto`。登录 Cookie 在 HTTPS 下带 `Secure` 标记。若服务需要生成绝对 URL，可设置 `YPM_PUBLIC_URL=https://music.example.com`；直接同源访问则留空。

如需把“关于 / 更新”指向自己的 fork，可在 `.env` 中设置 `YPM_REPO_URL=https://github.com/你的账号/你的仓库`。默认值指向上游项目，不会自动变成你的 fork。

## 更新与备份

更新源码后重新运行 `flutter build web --release`，再运行：

```bash
docker compose up -d --build
```

升级前备份 `data/`。不要删除此目录，否则账号、收藏、每用户播放状态及插件数据会丢失。

## 浏览器能力边界

- 原版歌单、搜索、歌词、曲库、播放队列、音质与插件业务模型尽量沿用；音频输出使用浏览器 `<audio>` 和 Web Audio。
- 支持 Media Session 的浏览器可向系统媒体面板提供曲名、封面、播放状态和进度。快捷键仅在网页获得焦点时生效，不是系统级全局热键。
- 浏览器不能读取用户电脑上的任意目录；音乐扫描、标签和封面提取由 NAS 服务端完成。插件文件夹选择指 NAS 容器可见目录，不是客户端本地目录。
- 插件是 NAS 全局共享实例，插件设置、登录状态、运行语言和本地程序授权对所有用户共享；插件卡片的停用只对当前浏览器生效。收藏、播放状态与普通偏好按用户隔离。
- 原桌面版 MCP Server 当前尚未移植到 NAS 服务端。
- `host.signInPrompt` 支持把二维码和登录状态送到浏览器弹窗，但插件账号全局共享，只有管理员可以发起登录/登出；`host.language()` 也采用 NAS 端共享语言设置。`host.spawn` 与 `host.ipc` 作用于容器内部，不是 NAS 宿主机或用户电脑。`host.openURL`、`host.webSignIn` 在浏览器版不可用；插件应在自己的页面内提供可点击链接，跨域 Cookie 登录则应提供手动 Cookie 或令牌输入。
- 不要挂载 Docker Socket 或无关宿主机目录。只给音乐目录只读权限，并限制 `data/` 的宿主机访问权限。
