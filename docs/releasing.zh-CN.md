# 发布流程

[English](releasing.md) | 简体中文

## 发一个新版本

`scripts/release/prepare.py` 可以帮忙做前两步：`notes` 从上个标签以来的提交起草更新日志，`bump <版本号>` 改两处版本号并把 `[Unreleased]` 移到新版本下，`check` 在打标签前检查版本号、更新日志和标签。它只改本地文件。

1. 改 `pubspec.yaml` 的 `version` 和 `lib/version.dart` 的 `appVersion`（`flutter test` 会检查两者一致）。
2. 在 `CHANGELOG.md` 里把 `[Unreleased]` 的内容移到新版本下面。
3. 提交，打标签并推送：

   ```sh
   git tag v3.1.2
   git push origin main v3.1.2
   ```

4. GitHub Actions CI 工作流（`.github/workflows/ci.yml`）会构建 Flutter Web 客户端、运行全部测试、构建 Docker 镜像，并推送到 GHCR：`ghcr.io/strange-dragon/webmusic:<sha>`（`main` 分支额外打 `:latest`，标签 `vX.Y.Z` 时额外打 `:vX.Y.Z`）。**不构建任何桌面安装包**。

## 需要配置的 Secrets 和 Variables

在仓库的 Settings → Secrets and variables → Actions 里添加。

### Docker 仓库 (GHCR)

| 名称 | 类型 | 内容 |
| --- | --- | --- |
| `GITHUB_TOKEN` | Secret | GitHub Actions 自动提供，无需手动配置。 |

工作流会用内置的 `GITHUB_TOKEN` 登录 `ghcr.io` 并推送镜像。无需额外密钥。

### 可选：自定义仓库

如需推送到其他仓库，请添加对应凭据并相应修改 `.github/workflows/ci.yml`。

## 本地构建 Docker 镜像

```sh
# 需 Flutter 3.50+ 与 Docker
flutter pub get
flutter build web --release
docker build --tag webmusic:local .
docker run --detach --name webmusic \
  --publish 7654:7654 \
  --env YPM_DATA_DIR=/data \
  --env YPM_MUSIC_DIR=/music \
  webmusic:local
```

Dockerfile 为多阶段构建：构建阶段编译服务端 AOT 可执行文件与 QuickJS 原生库；运行阶段仅把极简 scratch 镜像、web 打包产物、可执行文件与 QuickJS `.so` 拷贝进去。