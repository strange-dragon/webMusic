# webMusic Web / NAS 部署

本分支沿用上游 YesPlayMusic 的 Flutter 页面、播放器状态、歌曲模型和插件协议；浏览器负责界面、用户交互和音频播放，NAS 服务端负责音乐扫描、账号、插件运行及持久化数据。

本页是唯一的部署说明入口。下面提供完整的 Docker Compose 配置，可直接复制用于任何 Docker Compose 工具，工具会自动拉取 GHCR 中的预构建镜像。不需要安装 Flutter、Dart 或 Node.js。源码构建方式见文末。

## Compose 配置

将下面的内容保存为 `docker-compose.yml`，或直接粘贴到你使用的 Compose 编辑器中。相对路径 `./music` 与 `./data` 以该 Compose 文件所在目录为基准；建议改成 NAS 上的实际绝对路径（例如 `/volume1/music:/music:ro`、`/volume1/webmusic/data:/data`），并确保 `data` 目录由容器用户可写。

```yaml
services:
  webmusic:
    image: ghcr.io/strange-dragon/webmusic:latest
    container_name: webmusic
    restart: unless-stopped
    pull_policy: always
    user: "1000:1000"
    ports:
      - "7654:7654"
    volumes:
      # Music to index. Read-only is enough: covers extracted from tags are
      # written under /data.
      - ./music:/music:ro
      # Database, plugins, caches, logs. Back this up.
      - ./data:/data
    environment:
      TZ: Asia/Taipei
      # Absolute URL the browser uses, needed when a plugin or a media link has
      # to be handed out with a host. Empty means same origin as the request.
      YPM_PUBLIC_URL: ""
      # Where "source code" and the update check point.
      YPM_REPO_URL: "https://github.com/strange-dragon/webMusic"
```

### 常用修改

- 端口：把 `"7654:7654"` 左侧改为你想要的宿主机端口（例如 `"8080:7654"` 或 `"8090:7654"`），右侧 `7654` 为容器内监听端口，服务端代码已默认监听 7654，如需改动请同时修改 `YPM_PORT` 环境变量或 docker-compose.yml 中的端口映射右侧值。
- 用户：把 `user: "1000:1000"` 改为拥有 `data` 目录的 NAS 用户 UID:GID（例如 `"1026:100"`）。不要用 root 绕开权限问题。
- 音乐目录：把 `./music:/music:ro` 左侧改为 NAS 上的实际音乐路径（只读挂载）。
- 数据目录：把 `./data:/data` 左侧改为 NAS 上的实际数据路径，**务必持久化并定期备份**。
- 时区：把 `TZ: Asia/Taipei` 改为你的时区（如 `Asia/Shanghai`、`Asia/Singapore`、`UTC`）。
- 指纹识别（可选）：到 <https://acoustid.org/new-application> 免费申请一个应用 Key，在 Compose 的 `environment` 里加一行 `YPM_ACOUSTID_KEY: "你的key"`。之后在“刮削歌曲”对话框里点“指纹识别”，就可以靠音频本身识别标签缺失或写错的歌曲。镜像内的指纹工具 `fpcalc` 只有 x86_64 版本；ARM 的 NAS 上此功能不可用。
- 公开地址：配置反向代理 HTTPS 后，把 `YPM_PUBLIC_URL: ""` 改为完整地址（如 `https://music.example.com`），用于生成绝对链接。
- 仓库地址：想指向自己的 fork 时，修改 `YPM_REPO_URL`。

### 首次启动

**重要：启动前必须确保 `data` 目录权限正确。** 容器默认以 UID:GID `1000:1000` 运行，宿主机上的 `./data` 目录（或你映射的实际数据目录）必须由该用户可写。两种方式任选其一：

1. **改宿主机目录所有权**（推荐，适合首次部署）：
   ```bash
   sudo chown -R 1000:1000 ./data
   ```
2. **改 Compose 里的用户**（适合已有数据目录）：
   把 `user: "1000:1000"` 改为拥有数据目录的 NAS 用户 UID:GID（例如 `"1026:100"`）。

完成权限设置后：

```bash
docker compose pull
docker compose up -d
```

查看日志获取初始管理员密码：

```bash
docker compose logs -f webmusic
```

随后访问：

```
http://NAS地址:7654
```

（若修改了端口映射，请使用修改后的端口。）

### 更新

```bash
docker compose pull
docker compose up -d
```

升级前建议备份 `data/`。不要删除此目录，否则账号、收藏、播放状态及插件数据会丢失。

## 从源码构建（可选）

需要安装与项目 `pubspec.yaml` 匹配的 Flutter SDK。在项目根目录执行：

```bash
flutter pub get
flutter build web --release
docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build
```

`docker-compose.build.yml` 是源码构建覆盖配置，会在本地构建 Docker 镜像；仓库里的 `docker-compose.yml` 默认拉取 GHCR 预构建镜像。不要把旧版本的 `build/web` 与新服务端混用。

首次启动的管理员密码、数据目录、端口和反向代理配置与在线部署方式相同。

## HTTPS 与反向代理

建议通过 NAS 反向代理启用 HTTPS，并转发 `Host` 和 `X-Forwarded-Proto`。登录 Cookie 在 HTTPS 下带 `Secure` 标记。若服务需要生成绝对 URL，把 Compose 里的 `YPM_PUBLIC_URL` 改为完整 HTTPS 地址（如 `https://music.example.com`）。直接同源访问则留空。修改后执行 `docker compose up -d` 使配置生效。

如需把“关于 / 更新”指向自己的 fork，修改 `YPM_REPO_URL`。

## 数据与备份

`data/` 保存数据库、账号、插件、插件设置和缓存，是必须持久化及定期备份的目录。音乐目录以只读方式挂载即可。不要挂载 Docker Socket 或无关宿主机目录，也不要把 `data/` 暴露给不可信用户。

## 浏览器能力边界

- 原版歌单、搜索、歌词、曲库、播放队列、音质与插件业务模型尽量沿用；音频输出使用浏览器 `<audio>` 和 Web Audio。
- 支持 Media Session 的浏览器可向系统媒体面板提供曲名、封面、播放状态和进度。快捷键仅在网页获得焦点时生效，不是系统级全局热键。
- 浏览器不能读取用户电脑上的任意目录；音乐扫描、标签和封面提取由 NAS 服务端完成。首次打开可跟踪扫描进度，索引完成后页面会自动更新；添加或移除目录由管理员操作，同一批目录更改合并扫描。插件文件夹选择指 NAS 容器可见目录，不是客户端本地目录。
- 插件是 NAS 全局共享实例，插件设置、登录状态、运行语言和本地程序授权对所有用户共享；插件卡片的停用只对当前浏览器生效。收藏、播放状态与普通偏好按用户隔离。
- NAS 版提供经过认证的 MCP Streamable HTTP 端点。连接方式见 [MCP 配置与限制](docs/mcp.zh-CN.md)；执行播放和音乐源工具时，已登录浏览器必须保持在线。
- `host.signInPrompt` 支持把二维码和登录状态送到浏览器弹窗，但插件账号全局共享，只有管理员可以发起登录/登出；`host.language()` 也采用 NAS 端共享语言设置。 `host.spawn` 与 `host.ipc` 作用于容器内部，不是 NAS 宿主机或用户电脑。 `host.openURL`、`host.webSignIn` 在浏览器版不可用；插件应在自己的页面内提供可点击链接，跨域 Cookie 登录则应提供手动 Cookie 或令牌输入。
