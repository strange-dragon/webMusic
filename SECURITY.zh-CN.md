# 安全说明

[English](SECURITY.md) | 简体中文

## 报告漏洞

请不要在公开 Issue 里报告安全问题。请在仓库的 **Security → Report a vulnerability** 里私下提交，写清楚受影响的版本、复现步骤和可能的影响。收到后会尽快回复。

只有最新发布的版本会收到安全修复。

## 插件的信任模型

YesPlayMusic 本身不带任何在线音乐服务，在线音乐源都由单独安装的插件提供。**安装插件就是在 NAS 容器里运行别人写的代码**，请只安装你信任的插件。

应用对插件做了这些限制：

| 能力 | 限制 |
| --- | --- |
| 运行环境 | 插件跑在内置的 QuickJS 引擎里，每个插件一个独立线程，没有 Node.js，也没有 QuickJS 的 `std` / `os` 模块，不能直接读写文件或启动进程。内存上限 128 MB，单次调用有超时，死循环会被停止。 |
| 代码 | 只能加载插件自己目录里的模块，不能 `import` 目录以外的文件（包括通过软链接）。 |
| 网络 | 只能访问 `plugin.json` 的 `permissions.network` 里列出的主机，重定向到列表外的主机也会被拦下。请求走容器配置的代理。 |
| 存储 | 可以通过 `host.storage` 读写自己的 `storage.json`、通过 `host.setting` 读自己的设置、通过 `host.files` 读写自己数据目录里的 `files/`。 |
| 播放地址 | 只能是 http(s) 地址，或插件自己目录 / 数据目录里的文件。 |
| 本地程序 | 只能启动 `permissions.process` 里列出的容器内程序，并且必须由 NAS 管理员单独授权（默认关闭）。程序以容器运行用户的权限执行；非 root 运行仍不代表插件没有风险，尤其要注意容器挂载的目录。 |
| IPC 通道 | `host.ipc` 只能连接 `permissions.ipc` 里声明的容器内 Unix Socket / 管道；它不会连接用户电脑上的应用，也不会自动访问 NAS 宿主机的 IPC。 |
| 二维码登录 | `host.signInPrompt` 可在管理员发起的插件登录流程中把二维码和状态显示到浏览器弹窗；插件登录状态在 NAS 全局共享。 |
| 网页登录 | `host.webSignIn` 在浏览器版不可用：浏览器不能把跨域 HttpOnly Cookie 交给服务端插件。插件应使用 `host.signInPrompt`、手动 Cookie 或令牌输入方式。 |

需要注意的地方：

- `permissions.network` 写 `*` 的插件可以访问任意网站，包括容器网络可达的内网服务。
- 插件保存的登录状态（Cookie、Token）和你在插件设置里填的密码，以明文存在 NAS 数据目录的 `storage.json`、`settings.json` 里；请限制 `data/` 的宿主机目录权限并纳入备份保护。
- 不要把插件能安装当成安全审核。插件的自动更新默认关闭，可按插件开启；新版新增权限时仍需手动确认。见[更新插件](docs/plugins.zh-CN.md#更新插件)。

## 浏览器 / NAS 部署

- `host.openURL` 与 `host.webSignIn` 不适用于无头 NAS 服务端。`host.openURL` 是同步插件 API，无法可靠地转发成浏览器弹窗；插件应在自己的页面中显示可点击链接。`host.webSignIn` 因跨域与 HttpOnly Cookie 隔离而不可用。
- 插件安装、设置、卸载、本地程序授权以及共享账号的登录/登出由 NAS 管理员控制；普通用户只能使用已安装插件和管理员配置的共享账号。
- 建议容器以非 root 用户运行，只读挂载音乐目录，不要挂载 Docker Socket 或无关宿主机目录。
