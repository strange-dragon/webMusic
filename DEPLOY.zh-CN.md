# webMusic Web / NAS 部署

本分支沿用上游 YesPlayMusic 的 Flutter 页面、播放器状态、歌曲模型和插件协议；浏览器负责界面、用户交互和音频播放，NAS 服务端负责音乐扫描、账号、插件运行及持久化数据。

提供两种部署方式：

- **纯 Docker Compose（推荐）**：NAS 不需要安装 Flutter、Dart 或 Node.js，直接拉取 GitHub Container Registry（GHCR）中的预构建镜像。
- **源码构建**：适合开发者或需要自行修改服务端、Web 客户端的用户，需要 Flutter SDK。

## 方式一：纯 Docker Compose 部署（推荐）

### 1. 准备目录

在 NAS 上创建应用目录：

```bash
mkdir -p ~/webmusic/data ~/webmusic/music
cd ~/webmusic
```

将音乐文件放入 `music/`，也可以在 Compose 文件中把音乐目录映射到 NAS 上已有的实际路径。

### 2. 下载 Compose 文件

```bash
curl -fsSL https://raw.githubusercontent.com/strange-dragon/webMusic/main/docker-compose.yml -o docker-compose.yml
```

此文件默认使用预构建镜像 `ghcr.io/strange-dragon/webmusic:latest`，不会在 NAS 上执行 Docker build。

### 3. 配置运行用户（建议）

让容器使用当前 NAS 用户的 UID/GID 访问数据目录：

```bash
printf 'PUID=%s\nPGID=%s\n' "$(id -u)" "$(id -g)" > .env
```

确保当前用户拥有数据目录：

```bash
chown -R "$(id -u):$(id -g)" data
```

如果 NAS 不方便调整目录所有权，可以不设置 `PUID`、`PGID`，容器会使用默认 UID/GID 10001；此时需要确保宿主机的 `data/` 目录允许 UID/GID 10001 读写。不要为了绕过权限问题把容器改为 root。

### 4. 按需调整配置

Compose 文件支持通过同目录下的 `.env` 覆盖配置：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `PUID` | `10001` | 容器运行 UID |
| `PGID` | `10001` | 容器运行 GID |
| `WEBMUSIC_PORT` | `8080` | NAS 对外映射端口 |
| `TZ` | `Asia/Taipei` | 容器时区 |
| `YPM_PUBLIC_URL` | 空 | 配置反向代理域名时填写完整 HTTPS 地址 |
| `YPM_REPO_URL` | webMusic GitHub 仓库 | 关于/更新信息指向的仓库 |
| `YPM_IMAGE` | `ghcr.io/strange-dragon/webmusic:latest` | 自定义镜像及标签 |

例如，使用新加坡时区并把 WebMusic 映射到 8090 端口：

```dotenv
WEBMUSIC_PORT=8090
TZ=Asia/Singapore
```

如果使用已有音乐目录，编辑 `docker-compose.yml` 中的卷映射，将 `./music:/music:ro` 左侧改成 NAS 上的绝对路径。音乐目录只需要只读权限。

### 5. 拉取并启动

```bash
docker compose pull
docker compose up -d
```

查看启动日志和首次生成的管理员密码：

```bash
docker compose logs -f webmusic
```

首次启动会创建 `admin` 账号，并在容器日志中输出一次初始密码。请立即保存密码。随后访问：

```text
http://NAS地址:8080
```

如果修改了 `WEBMUSIC_PORT`，请使用修改后的端口。

### 6. GHCR 镜像可见性

GitHub Actions 在主分支 CI 和 Docker 冒烟测试通过后，会自动发布：

- `ghcr.io/strange-dragon/webmusic:latest`：主分支最新构建。
- `ghcr.io/strange-dragon/webmusic:sha-提交短标识`：对应提交的不可变追踪标签。
- `ghcr.io/strange-dragon/webmusic:v版本号`：推送 `v*` 格式 Git Tag 时发布，同时更新 `latest`。

仓库首次发布 GHCR Package 后，请在 GitHub 仓库的 **Packages → webmusic → Package settings** 中将包的可见性设为 **Public**。只有公开包才能让 NAS 无需登录直接拉取。若包仍为 Private，需要先执行 GHCR 登录并配置访问权限。

### 7. 更新

在 Compose 文件所在目录执行：

```bash
docker compose pull
docker compose up -d
```

升级前建议备份 `data/`。不要删除此目录，否则账号、收藏、每用户播放状态及插件数据会丢失。

## 方式二：从源码构建

需要安装与项目 `pubspec.yaml` 匹配的 Flutter SDK，并准备 Docker Compose。在项目根目录执行：

```bash
flutter pub get
flutter build web --release
docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

`docker-compose.build.yml` 是源码构建覆盖配置，会在本地构建 Docker 镜像；基础 `docker-compose.yml` 则默认拉取 GHCR 预构建镜像。不要把旧版本的 `build/web` 与新服务端混用。

首次启动的管理员密码、数据目录、端口和反向代理配置与纯 Compose 部署方式相同。

## UID/GID 与卷权限

镜像默认使用非 root 用户 UID/GID 10001。Compose 可通过 `.env` 的 `PUID`、`PGID` 覆盖。确保 `data/` 对应 UID/GID 可读写。不要为了绕开权限问题把容器改为 root。

## HTTPS 与反向代理

建议通过 NAS 反向代理启用 HTTPS，并转发 `Host` 和 `X-Forwarded-Proto`。登录 Cookie 在 HTTPS 下带 `Secure` 标记。若服务需要生成绝对 URL，可在 `.env` 中设置：

```dotenv
YPM_PUBLIC_URL=https://music.example.com
```

直接同源访问则留空。修改 `.env` 后执行 `docker compose up -d` 使配置生效。

如需把“关于 / 更新”指向自己的 fork，可设置 `YPM_REPO_URL=https://github.com/你的账号/你的仓库`。默认值指向 webMusic 仓库。

## 数据与备份

`data/` 保存数据库、账号、插件、插件设置和缓存，是必须持久化及定期备份的目录。音乐目录以只读方式挂载即可。不要挂载 Docker Socket 或无关宿主机目录，也不要把 `data/` 暴露给不可信用户。

## 浏览器能力边界

- 原版歌单、搜索、歌词、曲库、播放队列、音质与插件业务模型尽量沿用；音频输出使用浏览器 `<audio>` 和 Web Audio。
- 支持 Media Session 的浏览器可向系统媒体面板提供曲名、封面、播放状态和进度。快捷键仅在网页获得焦点时生效，不是系统级全局热键。
- 浏览器不能读取用户电脑上的任意目录；音乐扫描、标签和封面提取由 NAS 服务端完成。插件文件夹选择指 NAS 容器可见目录，不是客户端本地目录。
- 插件是 NAS 全局共享实例，插件设置、登录状态、运行语言和本地程序授权对所有用户共享；插件卡片的停用只对当前浏览器生效。收藏、播放状态与普通偏好按用户隔离。
- NAS 版提供经过认证的 MCP Streamable HTTP 端点。连接方式见 [MCP 配置与限制](docs/mcp.zh-CN.md)；执行播放和音乐源工具时，已登录浏览器必须保持在线。
- `host.signInPrompt` 支持把二维码和登录状态送到浏览器弹窗，但插件账号全局共享，只有管理员可以发起登录/登出；`host.language()` 也采用 NAS 端共享语言设置。 `host.spawn` 与 `host.ipc` 作用于容器内部，不是 NAS 宿主机或用户电脑。 `host.openURL`、`host.webSignIn` 在浏览器版不可用；插件应在自己的页面内提供可点击链接，跨域 Cookie 登录则应提供手动 Cookie 或令牌输入。
