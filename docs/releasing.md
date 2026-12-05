# Releasing

English | [简体中文](releasing.zh-CN.md)

## Publish a new version

`scripts/release/prepare.py` can help with the first two steps: `notes` drafts a changelog from commits since the last tag, `bump <version>` updates both version fields and moves `[Unreleased]` to the new version, and `check` verifies the versions, changelog and tag before tagging. It only changes local files.

1. Update `version` in `pubspec.yaml` and `appVersion` in `lib/version.dart` (`flutter test` checks that they match).
2. Move the contents of `[Unreleased]` in `CHANGELOG.md` under the new version.
3. Commit, tag and push:

   ```sh
   git tag v3.1.2
   git push origin main v3.1.2
   ```

4. The GitHub Actions CI workflow (`.github/workflows/ci.yml`) builds the Flutter Web client, runs all tests, builds the Docker image, and pushes it to GHCR as `ghcr.io/strange-dragon/webmusic:<sha>` (and `:latest` on `main`, `:vX.Y.Z` on tags). No desktop packages are built.

## Required secrets and variables

Add these under the repository's Settings → Secrets and variables → Actions.

### Docker registry (GHCR)

| Name | Type | Value |
| --- | --- | --- |
| `GITHUB_TOKEN` | Secret | Provided automatically by GitHub Actions; no manual setup needed. |

The workflow logs in to `ghcr.io` via the built-in `GITHUB_TOKEN` and pushes the image. No additional secrets required.

### Optional: Custom registry

If you want to push to a different registry, add the corresponding credentials as secrets and update `.github/workflows/ci.yml` accordingly.

## Build Docker image locally

```sh
# Requires Flutter 3.50+ and Docker
flutter pub get
flutter build web --release
docker build --tag webmusic:local .
docker run --detach --name webmusic \
  --publish 8080:8080 \
  --env YPM_DATA_DIR=/data \
  --env YPM_MUSIC_DIR=/music \
  webmusic:local
```

The Dockerfile is multi-stage: the build stage compiles the server AOT executable and the QuickJS native library; the runtime stage copies only the minimal scratch image with the web bundle, executable, and QuickJS `.so`.