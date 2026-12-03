<div align="center">

# webMusic

**A browser / NAS music player adapted from YesPlayMusic, with music sources provided by plugins**

Web · NAS · Docker

[![Release](https://img.shields.io/github/v/release/strange-dragon/webMusic?style=flat-square&color=D6B0FA)](https://github.com/strange-dragon/webMusic/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/strange-dragon/webMusic/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/strange-dragon/webMusic/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-GPL--3.0-8FE3C0?style=flat-square)](./LICENSE)

English | [简体中文](README.zh-CN.md)

[Deploy](#deploy) · [Features](#features) · [Screenshots](#screenshots) · [Installing plugins](#installing-plugins) · [Writing plugins](#writing-plugins) · [Current limitations](#current-limitations) · [Building from source](#building-from-source)

</div>

## What is this

webMusic is a browser / NAS adaptation modified from the upstream YesPlayMusic 3.1.1 Flutter desktop app. It keeps the original Flutter pages, player state, song models and `plugin.json` plugin protocol as closely as possible, while replacing desktop-only capabilities with browser APIs or NAS-side services.

The original desktop project is maintained in the [YesPlayMusic upstream repository](https://github.com/qier222/YesPlayMusic).

This branch ships with no online music service: the NAS scans and serves local music, while plugins provide online catalogs, playlists, lyrics and comments. Plugins run in a QuickJS sandbox on the NAS server.

## Deploy

This branch does not provide macOS, Windows or Linux desktop installers. Build the Flutter Web client first, then start the NAS server with Docker Compose. See the [NAS / Web deployment guide](DEPLOY.zh-CN.md) for full instructions.

For the original desktop player, use the [upstream Releases](https://github.com/qier222/YesPlayMusic/releases/latest).

## Features

- **A record-shelf library**: albums stand on a shelf like book spines, sorted by title or release date; songs are grouped by the month they were added, and artists are shown as bubbles.
- **3D Coverflow**: flip through albums, playlists, songs and artists by dragging, scrolling or using the arrow keys, and click to play.
- **Colors from cover art**: the album and Now Playing pages take their background from the cover's dominant color; choose from 6 accent colors (Lilac, Sky, Mint, Sun, Rose, Flame).
- **Now Playing**: lyrics with translations, the play queue, similar songs and song comments, all on one page.
- **NAS music library**: scans music folders mounted on the server and reads tags, embedded cover art and `.lrc` lyrics; supports FLAC, MP3, M4A, WAV, AIFF, OGG, OPUS, APE and more.
- **Multiple music sources**: local music and plugins that provide search or a library are separate music sources; click or right-click the avatar in the bottom-left corner to switch. Home, Explore, Search, albums, artists and playlists all come from the current source.
- **Browser media integration**: supported browsers publish track metadata and playback state through the Media Session API and can receive media-key actions; support depends on the browser and OS.
- **Keyboard control**: common actions have shortcuts, which won't fire while you're typing.

The mini player uses the [Document Picture-in-Picture API](https://developer.mozilla.org/en-US/docs/Web/API/Document_Picture-in-Picture_API) when the browser exposes it (full support in Chromium 116+; Firefox 151 currently lists preview support, depending on browser channel and configuration). Safari does not support Document PiP; its video-only PiP API cannot host this custom lyrics interface. Browsers without Document PiP use a regular popup/window fallback; popup policies may block it, and it is not guaranteed to stay above other windows. This fallback is not native OS-level picture-in-picture. NAS library scans show progress and can be canceled.

### Screenshots

<table>
  <tr>
    <td colspan="2" align="center"><img src="docs/screenshots/en/library_bcb62.webp" alt="Library" width="100%" /><br /><sub>Library: albums on a record shelf, with a release-date timeline below</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/en/coverflow_1d44c.webp" alt="Coverflow" width="100%" /><br /><sub>3D Coverflow</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/en/album_e416f.webp" alt="Album" width="100%" /><br /><sub>Album: background follows the cover's dominant color</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/en/now-playing_5f60c.webp" alt="Now Playing" width="100%" /><br /><sub>Now Playing: lyrics and translations</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/en/comments_d4007.webp" alt="Comments" width="100%" /><br /><sub>Now Playing: song comments</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/en/home_1ae93.webp" alt="Home" width="100%" /><br /><sub>Home: provided by the current music source</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/en/search_85da5.webp" alt="Search" width="100%" /><br /><sub>Search</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/en/playlist_9b24c.webp" alt="Playlist" width="100%" /><br /><sub>Playlist</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/en/artist_b34af.webp" alt="Artist" width="100%" /><br /><sub>Artist</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/screenshots/en/settings-general_93a1e.webp" alt="Settings" width="100%" /><br /><sub>Settings: 6 accent colors</sub></td>
    <td width="50%" align="center"><img src="docs/screenshots/en/settings-plugins_db41c.webp" alt="Plugins" width="100%" /><br /><sub>Settings: plugins</sub></td>
  </tr>
</table>

## Installing plugins

**Official plugins**

| Plugin   | For                                                                  |
| -------- | -------------------------------------------------------------------- |
| Emby     | Emby servers                                                         |
| Jellyfin | Jellyfin servers                                                     |
| Plex     | Plex servers                                                         |
| Subsonic | Navidrome, Gonic, Airsonic, Ampache and other Subsonic-compatible servers |
| WebDAV   | WebDAV servers: a NAS, Nextcloud, OpenList / AList and more (unreleased) |
| Last.fm | Scrobbling to Last.fm with your own API key (unreleased) |
| ListenBrainz | Scrobbling to ListenBrainz and compatible servers (unreleased) |
| Discord | Show what you're listening to on your Discord profile (unreleased) |

**Third-party plugins**: search GitHub for the [`yesplaymusic-plugin`](https://github.com/topics/yesplaymusic-plugin) topic. Please add this topic to your repository when you publish a plugin.

**How to install**: Settings → Plugins → Install Plugin. Official plugins install with one click; for third-party plugins, paste a GitHub repository, Release or .zip link, or provide a plugin folder path visible inside the NAS container. A browser cannot read arbitrary local folders on the client computer. If the plugin provides a music source, click or right-click the avatar in the bottom-left corner to switch to it.

**Security**: installing a plugin means running someone else's code in your NAS container, so only install plugins you trust. The restrictions the app places on plugins are described in [SECURITY.md](SECURITY.md); the main ones are:

- each plugin runs in its own QuickJS sandbox, cannot read or write files or start processes directly, and has memory and time limits;
- it can only access the websites declared in `permissions.network`;
- it can only connect to container-local IPC channels declared in `permissions.ipc`;
- launching a program inside the container (such as `yt-dlp`) must be declared in the manifest and separately granted by a NAS administrator.

## Writing plugins

A plugin is a `plugin.json` plus a JavaScript module; the app shows whatever features the exported functions provide.

Plugins lay out their own Home and Explore pages: the app has several built-in components (special-mode cards, horizontal card shelves, paged song grids, charts, card grids) that plugins can combine freely. If you need a different kind of component, please [open an issue](https://github.com/strange-dragon/webMusic/issues/new/choose).

See the [plugin development guide](docs/plugins.md) for the full API.

## Current limitations

The NAS edition includes an authenticated MCP Streamable HTTP endpoint. See [MCP setup and limitations](docs/mcp.zh-CN.md) for connection details; the signed-in browser must remain online to execute playback and music-source tools.


## Building and deploying

Install the Flutter SDK required by this project and prepare a NAS with Docker Compose:

```sh
flutter pub get
flutter build web --release
docker compose up -d --build
```

The Dockerfile copies `build/web`, so rebuild the Web client before each server image update. Mount the music library read-only, persist and back up `data/`. See [DEPLOY.zh-CN.md](DEPLOY.zh-CN.md) for details.

## Feedback

- Report problems and suggestions in [Issues](https://github.com/strange-dragon/webMusic/issues/new/choose).
- Report security issues privately; see [SECURITY.md](SECURITY.md).

## License

[GPL-3.0](LICENSE). Third-party components and their licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md); see [CHANGELOG.md](CHANGELOG.md) for version history (in Chinese).
