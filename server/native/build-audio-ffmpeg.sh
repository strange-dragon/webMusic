#!/bin/sh
# Build the small audio-only decoder/encoder frontend from the signed release.
# No networking, device capture, arbitrary playlists, video encoders or external libraries.
set -eu

version=7.1.6
sha256=d1406dea139dba8b99409d78222272fe25fe30cc5dad7e11c70874f45e4ed17f
out_dir="${1:-/out/bin}"
script_path="$(realpath "$0")"
source_tar="${2:-}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
if [ -z "$source_tar" ]; then
  curl -fsSL --retry 2 "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" -o "$work/ffmpeg.tar.xz"
else
  cp "$source_tar" "$work/ffmpeg.tar.xz"
fi
printf '%s  %s\n' "$sha256" "$work/ffmpeg.tar.xz" | sha256sum -c -
tar -xJf "$work/ffmpeg.tar.xz" -C "$work"
cd "$work/ffmpeg-$version"

asm_flag=""
if [ "$(uname -m)" = x86_64 ] && ! command -v nasm >/dev/null; then
  asm_flag="--disable-x86asm"
fi
./configure \
  --disable-autodetect --disable-network --disable-doc --disable-debug \
  --disable-shared --enable-static --disable-everything \
  --disable-avdevice --disable-swscale --disable-postproc \
  --disable-ffplay --enable-ffmpeg --enable-ffprobe \
  --enable-protocol=file,pipe \
  --enable-demuxer=aac,aiff,ape,asf,caf,flac,matroska,mov,mp3,ogg,tta,wav,wv,tak,mpc,mpc8,ac3,eac3,dts,amr \
  --enable-decoder=alac,ape,flac,wavpack,tta,wmalossless,wmapro,wmav1,wmav2,pcm_s8,pcm_u8,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be,pcm_alaw,pcm_mulaw,adpcm_ima_wav,adpcm_ima_qt,speex,mp3,mp3float,mp2,mp2float,aac,aac_fixed,aac_latm,vorbis,opus,tak,shorten,mpc7,mpc8,ac3,eac3,dca,amrnb,amrwb \
  --enable-parser=aac,aac_latm,ac3,dca,flac,mpegaudio,opus,vorbis \
  --enable-encoder=flac,pcm_s16le,pcm_s24le,pcm_s32le,pcm_f32le,pcm_f64le \
  --enable-muxer=flac,wav,ogg,mp4,mov,adts,mp3,webm,matroska_audio,hash \
  --enable-bsf=aac_adtstoasc \
  --enable-filter=abuffer,abuffersink,aformat,anull,aresample \
  $asm_flag
# The compile is restricted to a small native audio subset.
make -j"${FFMPEG_BUILD_JOBS:-4}" ffmpeg ffprobe
mkdir -p "$out_dir"
strip ffmpeg ffprobe
cp ffmpeg ffprobe "$out_dir/"
chmod 755 "$out_dir/ffmpeg" "$out_dir/ffprobe"
# Ship the corresponding source archive and LGPL license inside the image
# along with the build script used by downstream image distributors.
mkdir -p "$out_dir/ffmpeg-licenses"
cp "$work/ffmpeg.tar.xz" "$out_dir/ffmpeg-licenses/ffmpeg-$version.tar.xz"
cp COPYING.LGPLv2.1 COPYING.LGPLv3 "$out_dir/ffmpeg-licenses/"
cp "$script_path" "$out_dir/ffmpeg-licenses/"
"$out_dir/ffmpeg" -hide_banner -version
"$out_dir/ffprobe" -hide_banner -version
