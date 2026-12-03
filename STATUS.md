# webMusic — project status

Last updated: 2026-12-03

## Scope
- Browser / NAS application based on YesPlayMusic 3.1.1.
- Preserve upstream player, page layout, plugin protocol and interaction patterns wherever possible.
- Supported browser targets: Firefox and Chromium-based browsers.
- No mobile UI or mobile-specific client is included in this phase.

## Architecture
- Flutter Web client and Dart Shelf server share one origin.
- SQLite stores users, sessions, per-user state, favourites and revocable API credentials.
- Browser login uses secure session cookies; non-browser API access can use revocable Bearer tokens.
- Plugin code is installed server-wide; runtime, storage, settings and UI sessions are isolated per authenticated user.
- QuickJS executes plugins on the NAS. The authenticated browser bridge handles player state and browser-only capabilities.
- MCP is a NAS-hosted Streamable HTTP gateway with per-user Bearer tokens, SSE replay and session cleanup.
- Library, favourites and cache operations are separated into services behind thin Shelf route adapters.

## Completed
- YesPlayMusic 3.1.1 parity and Web-only platform adaptation.
- NAS authentication, user isolation, API tokens and persistent user state.
- Local music scanning, path validation, media Range streaming, cover/lyrics access and favourites.
- QuickJS plugin runtime, plugin lifecycle, per-user data, permission handling, UI dialogs/toasts and cache invalidation.
- MCP Streamable HTTP, SSE replay/reconnect, cancellation, origin validation and stdio bridge.
- Browser mini-player / Document PiP with non-Chromium fallback.
- Firefox and Chromium browser smoke coverage for app boot, login, PiP rendering, Web Audio, WAV decode and Media Session.
- Static asset gzip, ETag and cache validation.
- Non-root Docker image and Compose deployment.

## Server boundary and cleanup (2026-12-03)
- Removed the retired localhost MCP listener port and desktop auto-launch fallback.
- MCP config no longer stores a local port or a user-disableable authentication flag.
- stdio bridge requires an explicit NAS endpoint via `--url` or `YPM_MCP_URL`.
- Extracted health, version and client-log endpoints into `SystemRoutes`.
- Synced service extraction for library, favourites and cache operations from main.
- Retained MCP security/SSE behavior while integrating revocable API token support.
- Removed unused deferred desktop MCP server and image-cache duplicates.
- Replaced stale progress reports with this current implementation ledger.

## Verification
Final verification on branch head `c5c88c20836e642fd119f5e3db41def6d7be3daa` passed in [GitHub Actions run 47079702285](https://github.com/strange-dragon/webMusic/actions/runs/47079702285): Flutter analysis/tests and Web build; Dart server/shared-package analysis/tests; QuickJS native build; Docker build/start/health check; compressed asset/cache checks; Firefox and Chromium browser smoke tests; Docker image export and artifact upload.

## Environment-specific checks
- Verify the PiP window on the target NAS browser and screen sizes.
- Verify reverse-proxy headers and `YPM_PUBLIC_URL` in the actual NAS deployment.
