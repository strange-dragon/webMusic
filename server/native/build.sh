#!/bin/sh
# Builds libypm_qjs (QuickJS + the C shim Dart talks to).
#
# The plugin host loads it at runtime with DynamicLibrary.open(), so it is not a
# Flutter native asset: `dart compile exe` and `dart test` both just need the
# file next to the executable or under native/out/.
#
#   ./native/build.sh            # native/out/libypm_qjs.{so,dylib}
#   CC=clang ./native/build.sh   # pick a compiler
#
# Linux needs the usual toolchain (gcc/clang + libc headers); the Dockerfile
# runs exactly this script in the build stage.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
out=${OUT:-$here/out}
mkdir -p "$out"

case "$(uname -s)" in
  Darwin) ext=dylib ;;
  *) ext=so ;;
esac

cc=${CC:-cc}
# -fPIC/-shared for the library, -lm for QuickJS's maths, -lpthread for its
# atomics. Visibility is default because the shim exports with QJS_API.
"$cc" -O2 -fPIC -shared -std=gnu11 \
  -I "$here" \
  "$here/quickjs/quickjs-amalgam.c" \
  "$here/qjs_shim.c" \
  -o "$out/libypm_qjs.$ext" \
  -lm -lpthread

echo "built $out/libypm_qjs.$ext"
