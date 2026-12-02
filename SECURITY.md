# Security

English | [简体中文](SECURITY.zh-CN.md)

## Reporting a vulnerability

Please do not report security issues in public issues. Use **Security → Report a vulnerability** on this repository to send a private report with the affected version, steps to reproduce and impact. We'll reply as soon as we can.

Only the latest release receives security fixes.

## Plugin trust model

YesPlayMusic comes with no online music service. Separately installed plugins provide online music sources. **Installing a plugin runs someone else's code in your NAS container**, so only install plugins you trust.

The app limits what plugins can do:

| Capability | Restrictions |
| --- | --- |
| Runtime | Each plugin runs in its own thread in the built-in QuickJS engine. There is no Node.js or QuickJS `std` / `os` module, and plugins can't access files or start processes directly. Memory is limited to 128 MB, calls time out, and infinite loops are stopped. |
| Code | A plugin can only load modules inside its own directory. It can't `import` files outside it, even through symlinks. |
| Network | A plugin can only access hosts listed in `permissions.network` in `plugin.json`; redirects outside the list are blocked. Requests use the proxy configured for the container. |
| Storage | A plugin can access its own `storage.json` through `host.storage`, read its own settings through `host.setting`, and read or write its own data directory's `files/` through `host.files`. |
| Playback URLs | Only HTTP(S) URLs and files in the plugin's own directory or data directory are allowed. |
| Local programs | A plugin can start only programs listed in `permissions.process`, and a NAS administrator must grant this capability (off by default). Programs run as the container user. Non-root execution reduces risk but does not remove access to mounted volumes. |
| IPC channels | `host.ipc` can connect only to container-local sockets or pipes listed in `permissions.ipc`; it does not connect to applications on the user's computer or automatically reach host IPC. |
| QR sign-in | `host.signInPrompt` can show QR codes and status updates in the browser dialog during an administrator-started sign-in flow. Plugin accounts are shared across the NAS. |
| Web sign-in | `host.webSignIn` is unavailable in the browser edition because cross-origin HttpOnly cookies cannot be handed to the server-side plugin. Plugins should use `host.signInPrompt`, manual cookies or token sign-in. |

Keep in mind:

- A plugin with `*` in `permissions.network` can access any website, including services reachable on the container network.
- A plugin's login state (cookies and tokens) and passwords entered in its settings are stored in plain text in the NAS data directory's `storage.json` and `settings.json`. Restrict host-side permissions on `data/` and include it in protected backups.
- Being installable does not mean a plugin passed a security review. Automatic updates are off by default and can be enabled per plugin. New versions that ask for more permissions still require confirmation. See [Updating plugins](docs/plugins.md#updating-plugins).

## Browser / NAS deployment

- `host.openURL` and `host.webSignIn` are not available to the headless NAS service. `host.openURL` is a synchronous plugin API, so forwarding it as a browser popup would be blocked in many cases; plugins should render a clickable link in their own UI. `host.webSignIn` cannot bridge cross-origin HttpOnly cookies.
- Plugin installation, shared settings, removal, local-program grants and shared-account sign-in/sign-out are controlled by NAS administrators. Regular users can use installed plugins and the account configured by an administrator.
- Run the container as a non-root user, mount the music library read-only, and do not mount the Docker Socket or unrelated host directories.
