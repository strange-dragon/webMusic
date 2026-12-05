# 部署文档收敛与在线 Compose 配置设计

## Intent

用户希望部署说明放在一份主文档里，并直接给出可复制到 Dockge 等工具的 Compose 内容。主要部署路径应是在线部署：工具拉取 GHCR 预构建镜像，不再让用户先下载 `docker-compose.yml` 再启动服务。

## Goals

- 以 `DEPLOY.zh-CN.md` 作为部署说明的唯一主文档。
- 在主文档里提供完整的 Compose YAML，复制后可直接用于 Dockge 新建 stack。
- 保留本地源码构建方式，但作为次要说明。
- README 只保留简短部署入口，指向主文档。

## Non-goals

- 不修改 `docker-compose.yml` 或 `docker-compose.build.yml` 的实际编排。
- 不新增第二份 Compose 文件。
- 不增加英文版部署文档。

## Constraints

- Compose 配置必须与仓库现有 `docker-compose.yml` 保持一致。
- 主路径使用 `ghcr.io/strange-dragon/webmusic:latest` 预构建镜像。
- 文档必须说明 Dockge 中卷路径按 stack 目录解析，并提醒改成 NAS 实际路径。
- 中英文 README 的部署小节都指向同一份中文主文档。

## Approaches

1. **单一中文部署文档（采用）**：在 `DEPLOY.zh-CN.md` 内嵌 Compose YAML，删除下载 Compose 文件的步骤。维护点最少，符合用户要求。
2. **全部并入 README（不采用）**：部署步骤更显眼，但两个 README 仍会重复。
3. **新增 Dockge 专用文档（不采用）**：会再多一份需要同步的部署文档，违背收敛目标。

## Design

- `DEPLOY.zh-CN.md` 以“在线 Compose 部署（Dockge / 其他 Docker Compose 工具）”作为首要章节。
- YAML 内容直接采用 `docker-compose.yml` 当前字段：服务名 `webmusic`、镜像变量写法、容器名、重启策略、拉取策略、用户 UID/GID、端口映射、只读音乐卷、数据卷和环境变量。
- 文档写明：在 Dockge 新建 stack，粘贴 YAML，调整卷和端口，部署；Dockge 自动拉取镜像，无需下载 Compose 文件。
- 保留UID/GID、反向代理、镜像可见性、更新、备份、浏览器能力边界等说明；把“下载 Compose 文件”章节替换成粘贴 YAML 与路径配置说明。
- 源码构建章节保留于末尾，说明需先构建 `build/web`，再用 `docker-compose.build.yml` 覆盖本地构建。
- 两个 README 的部署小节改为一句入口说明，链接到 `DEPLOY.zh-CN.md`。

## Remaining decisions

无；用户已明确要求直接给出 Compose 内容，并以 Dockge 类工具部署为主。
