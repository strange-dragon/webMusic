# 第一阶段：浏览器播放与客户端适配

日期：2026-12-02

## 目标与原则

以原版 YesPlayMusic 的播放状态、队列、歌单、歌词、音质和 UI 为基准；不重写播放器业务层，只适配浏览器的音频输出、页面快捷键和系统媒体控制。

## 本阶段修改

### 1. 浏览器音频启动

- 在 Flutter 启动时安装 `pointerdown` / `keydown` 捕获监听器，在用户手势仍有效时创建并恢复共享 `AudioContext`，降低插件取流等异步等待后浏览器拒绝恢复音频上下文的概率。
- 播放图使用同一个共享 `AudioContext`，避免预热与实际 EQ / ReplayGain / 音量处理使用不同上下文。
- 切歌时先清零旧曲时长并通知 UI，避免新音源加载期间沿用上一首的时长。
- 从保存位置恢复时，等音频元数据就绪后再设置 `currentTime`；若浏览器尚未允许 seek，则保留待定位值，在 `loadedmetadata` 后重试。
- 监听当前音频元素的 `playing` / `pause` / `error`，把浏览器实际播放状态同步回应用；播放拒绝或解码失败时，停止显示为播放中并向用户提示。
- 队列下一首的播放 Promise 失败时不再静默丢失错误。

### 2. 页面快捷键

- Web 默认组合键从 `Alt+方向键` 改成 `Alt+Shift+方向键`，避免触发浏览器常见的 Alt+左 / Alt+右页面导航。
- 播放、上一首、下一首、音量、静音、喜欢等默认快捷键统一到 Web 配置；系统级全局快捷键在浏览器中关闭。
- 配置版本升至 2。旧桌面默认键位或上一版 Web 默认键位会迁移到新 Web 默认值；与旧默认值不同的用户自定义组合键保留。
- 增加快捷键配置测试，覆盖 Web 默认配置、旧配置迁移和用户自定义键位保留。

### 3. 系统媒体控制（Media Session）

- 只在浏览器具备 Media Session 且当前页面处于安全上下文时报告支持；普通 HTTP 局域网访问仍可播放音频，但不显示系统媒体控制支持项。
- 曲名、歌手、专辑、封面变化时更新系统媒体元数据，不再只根据歌曲 key 判断是否需要刷新。
- 保留播放 / 暂停 / 停止 / 上一首 / 下一首 / 快退 / 快进 / 指定位置等动作，并对无效 seek 参数做校验。
- 媒体会话定期与应用播放状态、时长和进度对齐。

## 文件变更

- `lib/music/player.dart`
- `lib/main.dart`
- `lib/state.dart`
- `lib/media_session.dart`
- `lib/shortcuts.dart`
- `lib/shortcut_config.dart`
- `test/shortcut_config_test.dart`（新增）

## 验证状态

- `git diff --check`：通过，无空白错误。
- 新增快捷键配置测试：已写入，但当前执行环境没有 `dart` / `flutter` 命令，未能运行。
- Dart format / `dart analyze` / `flutter test` / `flutter build web --release`：当前环境缺少 Flutter / Dart SDK，未执行。
- 真浏览器播放、媒体键和多浏览器兼容测试：未在本轮执行，需在有 Flutter SDK 和浏览器的环境完成。

因此本阶段属于**代码修改完成、运行时验收待做**，不能标记为构建或播放实测通过。

## 验收建议

1. 使用 HTTPS 或 localhost 打开 NAS 页面；纯 HTTP 局域网地址不作为 Media Session 的验收环境。
2. 使用 Firefox 和 Chromium 各测试：本地音乐 / 在线插件音乐、播放暂停、切歌、拖动进度、恢复上次进度、连续播放下一首、音量和 EQ。
3. 播放中检查操作系统媒体控制面板与键盘媒体键：曲名、歌手、封面、播放状态、上一首 / 下一首 / seek 是否同步。
4. 检查页面获得焦点时的快捷键；检查输入框中不会误触发播放控制；确认 Alt+方向键仍由浏览器正常执行页面导航。
5. 在 NAS 上重新构建前端：`flutter pub get`、`flutter test test/shortcut_config_test.dart`、`dart analyze`、`flutter build web --release`，再构建 Docker 镜像。
