# webMusic Web / NAS 部署

本分支沿用上游 YesPlayMusic 的 Flutter 页面、播放器状态、歌曲模型和插件协议；浏览器负责界面、用户交互和音频播放，NAS 服务端负责音乐扫描、账号、插件运行及持久化数据。

本页是唯一的部署说明入口。推荐用 Dockge 或其他 Docker Compose 工具直接在线部署：粘贴下面的 Compose 内容，工具会自动拉取 GHCR 中的预构建镜像，不需要先在 NAS 上下载 Compose 文件，也不需要安装 Flutter、Dart 或 Node.js。源码构建方式见文末。

## 在线 Compose 部署（推荐）

在 Dockge 中新建 stack，把下面的内容粘贴到 Compose 编辑器里，按后面的说明修改卷路径和端口，然后部署。其他 Compose 工具同样可以直接使用这份配置。

```yaml
services:
  webmusic:
    image: ${YPM_IMAGE:-ghcr.io/strange-dragon/webmusic:latest}
    container_name: webmusic
    restart: unless-stopped
    pull_policy: always
    # Set PUID/PGID to the owner of the data directory on the NAS.
    user: "${PUID:-10001}:${PGID:-10001}"
    ports:
      - "${WEBMUSIC_PORT:-8080}:8080"
    volumes:
      # Music to index. Read-only is enough: covers extracted from tags are
      # written under /data.
      - ./music:/music:ro
      # Database, plugins, caches, logs. Back this up.
      - ./data:/data
    environment:
      TZ: ${TZ:-Asia/Taipei}
      # Absolute URL the browser uses, needed when a plugin or a media link has
      # to be handed out with a host. Empty means same origin as the request.
      YPM_PUBLIC_URL: ${YPM_PUBLIC_URL:-}
      # Where "source code" and the update check point.
      YPM_REPO_URL: ${YPM_REPO_URL:-https://github.com/strange-dragon/webMusic}
```

### 卷路径与端口

- `./music:/music:ro`： NAS 上的音乐目录，只需要只读权限。在 Dockge 中，相对路径按 stack 所在目录解析；请把左侧改成 NAS 上实际的绝对路径，例如 `/volume1/music:/music:ro`。
- `./data:/data`：数据库、账号、插件、设置和缓存目录。同样建议改成 NAS 上的实际路径，并定期备份。不要删除此目录。
- `${WEBMUSIC_PORT:-8080}:8080`：把 NAS 的 8080 端口映射到容器。若端口已被占用，把左侧默认值改为其他端口，例如 `8090:8080`。
- `user: "${PUID:-10001}:${PGID:-10001}"`：容器默认使用 UID/GID 10001。建议改成拥有 `data/` 目录的 NAS 用户，例如 `1026:100`。不要让容器以 root 运行来绕开权限问题。

上面的 `${变量:-默认值}` 由 Docker Compose 解析：不设置变量时使用默认值，可以直接粘贴使用。要修改时，最简单的做法是直接改 YAML 里的值，例如 `user: "1026:100"`、`- "8090:8080"`、`TZ: Asia/Singapore`；也可以在 stack 的 `.env` 文件中设置同名变量（见下文「配置变量」）。`YPM_PUBLIC_URL` 和 `YPM_REPO_URL` 的说明见下文。

### 首次启动

部署后查看容器日志。在 Dockge 中直接打开该 stack 的日志；命令行执行：

```bash
docker compose logs -f webmusic
```

首次启动会创建 `admin` 账号，并在日志中输出一次初始密码。请立即保存密码。随后访问：

```text
http://NAS地址:8080
```

如果修改了端口映射，请使用修改后的端口。

### 配置变量

下表变量写入 stack 的 `.env` 文件即可覆盖 Compose 内容中的默认值；直接修改 YAML 中对应的值效果相同。

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `PUID` | `10001` | 容器运行 UID |
| `PGID` | `10001` | 容器运行 GID |
| `WEBMUSIC_PORT` | `8080` | NAS 对外映射端口 |
| `TZ` | `Asia/Taipei` | 容器时区 |
| `YPM_PUBLIC_URL` | 空 | 配置反向代理域名时填写完整 HTTPS 地址 |
| `YPM_REPO_URL` | webMusic GitHub 仓库 | 关于/更新信息指向的仓库 |
| `YPM_IMAGE` | `ghcr.io/strange-dragon/webmusic:latest` | 自定义镜像及标签 |

例如，使用新加坡时区并把 WebMusic 映射到 8090 端口，在 `.env` 中写入：

```dotenv
WEBMUSIC_PORT=8090
TZ=Asia/Singapore
```

### GHCR 镜像可见性

GitHub Actions 在主分支 CI 和 Docker 冒烟测试通过后，会自动发布：

- `ghcr.io/strange-dragon/webmusic:latest`：主分支最新构建。
- `ghcr.io/strange-dragon/webmusic:sha-提交短标识`：对应提交的不可变追踪标签。
- `ghcr.io/strange-dragon/webmusic:v版本号`：推送 `v*` 格式 Git Tag 时发布，同时更新 `latest`。

仓库首次发布 GHCR Package 后，请在 GitHub 仓库的 **Packages → webmusic → Package settings** 中将包的可见性设为 **Public**。只有公开包才能让 NAS 无需登录直接拉取。若包仍为 Private，需要先执行 GHCR 登录并配置访问权限。

### 更新

在 Dockge 中打开该 stack，使用 Update（更新）操作，Dockge 会先拉取最新镜像再重建容器。在命令行则执行：

```bash
docker compose pull
docker compose up -d
```

升级前建议备份 `data/`。不要删除此目录，否则账号、收藏、每用户播放状态及插件数据会丢失。

## 从源码构建（可选）

需要安装与项目 `pubspec.yaml` 匹配的 Flutter SDK，并准备 Docker Compose。在项目根目录执行：

```bash
flutter pub get
flutter build web --release
docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

`docker-compose.build.yml` 是源码构建覆盖配置，会在本地构建 Docker 镜像；仓库里的 `docker-compose.yml` 默认拉取 GHCR 预构建镜像。不要把旧版本的 `build/web` 与新服务端混用。

首次启动的管理员密码、数据目录、端口和反向代理配置与在线 Compose 部署方式相同。

## HTTPS 与反向代理

建议通过 NAS 反向代理启用 HTTPS，并转发 `Host` 和 `X-Forwarded-Proto`。登录 Cookie 在 HTTPS 下带 `Secure` 标记。若服务需要生成绝对 URL，可在 stack 的 `.env` 中设置，或直接修改 YAML 里 `YPM_PUBLIC_URL` 的值：

```dotenv
YPM_PUBLIC_URL=https://music.example.com
```

直接同源访问则留空。修改配置后重新部署 stack 或执行 `docker compose up -d` 使配置生效。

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
