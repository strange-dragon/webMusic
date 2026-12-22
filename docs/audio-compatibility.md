# Audio compatibility and quality / 音频格式与音质

The default path delivers the original media bytes selected by the source.
Compatibility conversion is an on-demand fallback, not a default streaming
quality setting. A plugin's explicit quality preference remains respected;
where no preference is defined, the player requests lossless and the plugin
can return the closest available quality.

默认优先原音源直出；仅浏览器确定无法解码时，才按需使用兼容路径。
尊重插件明确设置的音质，未指定时优先请求无损；插件返回的实际音质以
可用音源为准。有损原始音源并不会因为转为 PCM/FLAC 而恢复已丢失的信息。

- Native stream or safe codec-preserving remux first.
- A compatibility conversion keeps decoded sample precision, sampling rate
  and channels. 16/24-bit integer PCM can be encoded losslessly as FLAC;
  higher precision or floating-point data requires a matching PCM WAV
  profile supported by the browser. A format that cannot be preserved is
  reported as unsupported instead of being silently downsampled/downmixed.
- FFmpeg/ffprobe are audio-only helpers invoked on demand by the existing
  server, not an extra service. A bounded cache and limited concurrency
  protect the NAS from repeated work. The source file is not modified.
  The service admits one compatibility job at a time, with up to 256 MiB input,
  512 MiB output, a 90-second job deadline and a 1 GiB/128-item cache budget;
  expired cached results are eligible for cleanup. When a source exceeds a
  bound, the app reports the limitation rather than reducing its quality.
  These are application quotas, not a disk-space guarantee against other programs.
- The local compatibility backend currently runs on Linux x86_64/arm64 (the
  normal Docker host); other server platforms retain native passthrough.
  Browser clients can be on any supported desktop operating system.
  The official Docker image includes the audio-only helpers. For a manual
  Linux server installation, set `YPM_FFMPEG_PATH` and `YPM_FFPROBE_PATH` to
  trusted absolute executable paths if the bundled defaults are unavailable.
  Without both tools the server continues native playback without conversion.
  Remote plugin media requires the existing account grant, an explicitly
  permitted target and a finite complete response with a stable strong ETag;
  live, partial, unverifiable or unbounded responses remain direct-only.

浏览器、系统混音器、声卡和用户选择的音量、EQ 等可能会对最终输出做处理；
服务端保持原音源/解码精度，并不代表所有设备的物理输出都能保证 bit-perfect。


Remote control cannot override a browser's site autoplay permission. In Firefox,
if playback is blocked, click Play locally or allow autoplay just for the
webMusic site ([Mozilla help](https://support.mozilla.org/en-US/kb/block-autoplay)).
This is not a codec failure and does not trigger format conversion.

远程控制不绕过浏览器自动播放权限。Firefox 若阻止声音，请先在网页中
点击播放，或仅对 webMusic 站点允许自动播放；这不是编码不兼容，不会因此
启动转码。
