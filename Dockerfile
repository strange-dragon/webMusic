# webMusic — server + browser client in one image.
#
# The web bundle is built by CI (`flutter build web --release`) and copied in;
# the image only needs the Dart SDK for the server AOT build and QuickJS shim.
#
#   docker compose up -d --build
#
# Keep the QuickJS shim and Dart executable on the same glibc as the runtime.
# The official Dart image prepares a minimal AOT runtime under /runtime/.

# syntax=docker/dockerfile:1

FROM dart:stable AS build
WORKDIR /src

# The server depends on the shared models through a path dependency, so keep the
# repository layout.
COPY packages/ypm_core packages/ypm_core
COPY server server
COPY build/web /src/web

WORKDIR /src/server
RUN dart pub get

# libc headers + a C compiler for QuickJS; sqlite is copied into the minimal
# runtime because the server opens it through sqlite3's FFI.
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential libsqlite3-0 curl ca-certificates xz-utils nasm \
    && rm -rf /var/lib/apt/lists/* \
    && ./native/build.sh \
    && multiarch="$(gcc -print-multiarch)" \
    && mkdir -p "/runtime/usr/lib/${multiarch}" /runtime/etc \
    && cp -a /usr/lib/"${multiarch}"/libsqlite3.so.0* "/runtime/usr/lib/${multiarch}/" \
    && ln -s libsqlite3.so.0 "/runtime/usr/lib/${multiarch}/libsqlite3.so" \
    && printf '%s\n' 'ypm:x:1000:1000:webMusic:/data:/usr/sbin/nologin' > /runtime/etc/passwd \
    && printf '%s\n' 'ypm:x:1000:' > /runtime/etc/group

# Chromaprint's fpcalc computes the audio fingerprint used for the optional
# AcoustID lookup (YPM_ACOUSTID_KEY). Upstream publishes a static build for
# x86_64 only; elsewhere the file is simply absent and the feature stays off.
RUN mkdir -p /out/bin \
    && if [ "$(uname -m)" = "x86_64" ]; then \
         curl -fsSL -o /tmp/fpcalc.tgz https://github.com/acoustid/chromaprint/releases/download/v1.5.1/chromaprint-fpcalc-1.5.1-linux-x86_64.tar.gz \
         && echo "4d7433a7f778e5946d7225230681cbcd634e153316ecac87c538c33ac32387a5  /tmp/fpcalc.tgz" | sha256sum -c - \
         && tar -xzf /tmp/fpcalc.tgz -C /tmp \
         && cp /tmp/chromaprint-fpcalc-1.5.1-linux-x86_64/fpcalc /out/bin/fpcalc \
         && chmod 755 /out/bin/fpcalc; \
       fi

# On-demand lossless audio compatibility, built from the pinned signed FFmpeg
# source release. No network protocols or device/video encoders are included.
RUN ./native/build-audio-ffmpeg.sh /out/bin

RUN test -s /src/web/main.dart.js \
    && mkdir -p /out \
    && dart compile exe bin/ypm_server.dart -o /out/ypm_server \
    && mkdir -p /out/data /out/music /out/tmp /out/var/tmp \
    && chown -R 1000:1000 /out/data /out/music \
    && chmod 1777 /out/tmp /out/var/tmp

# The official Dart runtime is designed to be copied into scratch. Using a
# Debian base here makes /runtime/lib collide with Debian's merged-/usr /lib
# symlink, so keep this stage minimal and copy only the runtime dependencies.
FROM scratch
LABEL org.opencontainers.image.source="https://github.com/strange-dragon/webMusic"
COPY --from=build /runtime/ /
COPY --from=build --chown=1000:1000 /out/ypm_server /app/ypm_server
COPY --from=build --chown=1000:1000 /src/server/native/out/libypm_qjs.so /app/libypm_qjs.so
COPY --from=build --chown=1000:1000 /src/web /app/web
COPY --from=build /out/bin /app/bin
COPY --from=build --chown=1000:1000 /out/data /data
COPY --from=build --chown=1000:1000 /out/music /music
COPY --from=build /out/tmp /tmp
COPY --from=build /out/var/tmp /var/tmp

WORKDIR /app
ENV HOME=/data \
    YPM_WEB_DIR=/app/web \
    YPM_MUSIC_DIR=/music \
    YPM_DATA_DIR=/data \
    YPM_PORT=7654 \
    YPM_HOST=0.0.0.0

# /music: the share to index (can be mounted read-only).
# /data: database, plugins, caches, logs — the only thing that has to
#        survive a restart.
VOLUME ["/music", "/data"]
EXPOSE 7654

# Numeric UID/GID works in scratch; the minimal passwd/group entries are copied
# from the build stage for libraries that resolve the current account.
USER 1000:1000
ENTRYPOINT ["/app/ypm_server"]
