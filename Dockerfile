# webMusic — server + browser client in one image.
#
# The web bundle is built on the host (`flutter build web --release`) and copied
# in: pulling a Flutter SDK image just to compile Dart-to-JS would add ~2 GB to
# every build and needs a different SDK from the server's.
#
#   docker compose up -d --build
#
# The QuickJS shim is compiled here because it has to match the runtime image's
# libc; it is loaded at startup with DynamicLibrary.open().

# syntax=docker/dockerfile:1

FROM dart:stable AS build
WORKDIR /src

# The server depends on the shared models through a path dependency, so keep the
# repository layout.
COPY packages/ypm_core packages/ypm_core
COPY server server

WORKDIR /src/server
RUN dart pub get

# libc headers + a C compiler for QuickJS.
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential \
    && rm -rf /var/lib/apt/lists/* \
    && ./native/build.sh

RUN mkdir -p /out && dart compile exe bin/ypm_server.dart -o /out/ypm_server

# The runtime has to match the SDK image's Debian release: an AOT-compiled Dart
# binary links against the glibc it was built with, and dart:stable tracks
# debian:trixie. /runtime/ from the SDK image brings the loader and libc along,
# which is the documented way to run `dart compile exe` output on a slim base.
FROM debian:trixie-slim
COPY --from=dart:stable /runtime/ /

# ca-certificates: plugin downloads and update checks; libsqlite3-0: the
# database the server opens directly.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libsqlite3-0 \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 ypm \
    && useradd --uid 10001 --gid 10001 --home-dir /data --no-create-home --shell /usr/sbin/nologin ypm

WORKDIR /app
COPY --from=build /out/ypm_server /app/ypm_server
COPY --from=build /src/server/native/out/libypm_qjs.so /app/libypm_qjs.so
COPY build/web /app/web
RUN test -s /app/web/main.dart.js

ENV YPM_WEB_DIR=/app/web \
    YPM_MUSIC_DIR=/music \
    YPM_DATA_DIR=/data \
    YPM_PORT=8080 \
    YPM_HOST=0.0.0.0

# /music: the share to index (can be mounted read-only).
# /data: database, plugin directory, caches, logs — the only thing that has to
#        survive a restart.
VOLUME ["/music", "/data"]
EXPOSE 8080

# Compose may override this with the owner of the NAS bind-mounted data dir.
USER 10001:10001
ENTRYPOINT ["/app/ypm_server"]
