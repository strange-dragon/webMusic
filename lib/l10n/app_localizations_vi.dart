// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get navHome => 'Trang chủ';

  @override
  String get navDiscover => 'Khám phá';

  @override
  String get navLibrary => 'Thư viện';

  @override
  String get navSearch => 'Tìm kiếm';

  @override
  String get navSearchPage => 'Tìm kiếm';

  @override
  String get navSettings => 'Cài đặt';

  @override
  String get navProfile => 'Hồ sơ';

  @override
  String get actionPlay => 'Phát';

  @override
  String get actionPause => 'Tạm dừng';

  @override
  String get actionPlayAll => 'Phát tất cả';

  @override
  String get actionShuffle => 'Phát ngẫu nhiên';

  @override
  String get actionNext => 'Bài tiếp';

  @override
  String get actionPrev => 'Bài trước';

  @override
  String get actionLike => 'Thích';

  @override
  String get actionUnlike => 'Bỏ thích';

  @override
  String get actionSaveAlbum => 'Lưu album';

  @override
  String get actionSavePlaylist => 'Lưu danh sách phát';

  @override
  String get actionUnsave => 'Xóa khỏi thư viện';

  @override
  String get actionFollow => 'Theo dõi';

  @override
  String get actionFollowing => 'Đang theo dõi';

  @override
  String get actionMore => 'Thêm';

  @override
  String get actionBack => 'Quay lại';

  @override
  String get actionClose => 'Đóng';

  @override
  String get windowMinimize => 'Thu nhỏ';

  @override
  String get windowMaximize => 'Phóng to';

  @override
  String get windowRestore => 'Khôi phục kích thước';

  @override
  String get actionCancel => 'Hủy';

  @override
  String get actionConfirm => 'OK';

  @override
  String get actionClear => 'Xóa';

  @override
  String get actionClearShort => 'Xóa';

  @override
  String get actionRetry => 'Thử lại';

  @override
  String get actionOpen => 'Mở';

  @override
  String get actionSave => 'Lưu';

  @override
  String get actionSaving => 'Đang lưu…';

  @override
  String get actionDone => 'Xong';

  @override
  String get actionApply => 'Áp dụng';

  @override
  String get actionCopy => 'Sao chép';

  @override
  String get actionReset => 'Đặt lại';

  @override
  String get actionAdd => 'Thêm';

  @override
  String get actionSelect => 'Chọn';

  @override
  String get actionAll => 'Tất cả';

  @override
  String get actionCollapse => 'Thu gọn';

  @override
  String get actionExpandAllCategories => 'Tất cả danh mục';

  @override
  String get actionPrevPage => 'Trang trước';

  @override
  String get actionNextPage => 'Trang sau';

  @override
  String get actionViewFullText => 'Xem thêm';

  @override
  String get actionShow => 'Hiện';

  @override
  String get actionHide => 'Ẩn';

  @override
  String get actionReload => 'Tải lại';

  @override
  String get actionInstall => 'Cài đặt';

  @override
  String get actionUpdate => 'Cập nhật';

  @override
  String get actionUninstall => 'Gỡ cài đặt';

  @override
  String get actionEnable => 'Bật';

  @override
  String get actionSignIn => 'Đăng nhập';

  @override
  String get actionSignOut => 'Đăng xuất';

  @override
  String get actionManageSources => 'Quản lý nguồn nhạc';

  @override
  String get actionManagePlugins => 'Quản lý plugin';

  @override
  String get actionGoSearch => 'Đi tới Tìm kiếm';

  @override
  String get actionLoadMore => 'Tải thêm';

  @override
  String get stateLoading => 'Đang tải…';

  @override
  String get stateLoadingShort => 'Đang tải…';

  @override
  String get stateLoadFailed => 'Tải thất bại';

  @override
  String get stateCouldNotLoad => 'Không thể tải';

  @override
  String get stateSigningIn => 'Đang đăng nhập…';

  @override
  String get stateSigningInShort => 'Đăng nhập…';

  @override
  String get stateSignedIn => 'Đã đăng nhập';

  @override
  String get stateNotSignedIn => 'Chưa đăng nhập';

  @override
  String get stateNone => 'Không có';

  @override
  String get statePleaseSelect => 'Chọn';

  @override
  String get stateCopied => 'Đã sao chép';

  @override
  String get stateSaved => 'Đã lưu';

  @override
  String stateSaveFailed(Object error) {
    return 'Lưu thất bại: $error';
  }

  @override
  String get miniShuffleOn => 'Phát ngẫu nhiên: Bật';

  @override
  String get miniRepeatOn => 'Lặp lại tất cả';

  @override
  String get miniRepeatOne => 'Lặp lại một bài';

  @override
  String get miniRepeatOff => 'Không lặp lại';

  @override
  String get miniPip => 'Mini player window';

  @override
  String get miniPipClose => 'Close the mini player window';

  @override
  String get miniQueue => 'Danh sách chờ';

  @override
  String get miniOpenNowPlaying => 'Mở Đang phát';

  @override
  String get miniMute => 'Tắt tiếng';

  @override
  String get npTitle => 'Đang phát';

  @override
  String get npComments => 'Bình luận';

  @override
  String get npSimilar => 'Tương tự';

  @override
  String npSimilarTo(Object title) {
    return 'Tương tự $title';
  }

  @override
  String get npNoSimilar => 'Không tìm thấy bài hát tương tự';

  @override
  String get npUpNext => 'Tiếp theo';

  @override
  String get npQueueEmpty => 'Không còn bài hát nào trong hàng đợi';

  @override
  String get npFromPrefix => 'Từ ';

  @override
  String get npViewAlbum => 'Xem album';

  @override
  String get npViewArtist => 'Xem nghệ sĩ';

  @override
  String get menuPlayNext => 'Phát tiếp theo';

  @override
  String get menuAddedNext => 'Sẽ phát tiếp theo';

  @override
  String get menuAddToQueue => 'Thêm vào danh sách chờ';

  @override
  String get menuAddedToQueue => 'Đã thêm vào danh sách chờ';

  @override
  String get menuAddToPlaylist => 'Thêm vào danh sách phát';

  @override
  String get menuCreatePlaylist => 'Danh sách phát mới';

  @override
  String get menuPlaylistNamePlaceholder => 'Tên danh sách phát';

  @override
  String get menuCreateAndAdd => 'Tạo và thêm';

  @override
  String get menuPlaySimilar => 'Phát nhạc tương tự';

  @override
  String get menuDislike => 'Không thích';

  @override
  String get menuRemoveFromPlaylist => 'Xóa khỏi danh sách phát';

  @override
  String get shortcutGroupPlayback => 'Phát nhạc';

  @override
  String get shortcutGroupUi => 'Giao diện';

  @override
  String get shortcutGroupMediaKeys => 'Phím đa phương tiện';

  @override
  String get shortcutPlayPause => 'Phát / Tạm dừng';

  @override
  String get shortcutSpaceKey => 'Phím cách';

  @override
  String get shortcutSeekForward => 'Tua tới 5 giây';

  @override
  String get shortcutSeekBackward => 'Tua lùi 5 giây';

  @override
  String get shortcutVolumeUp => 'Tăng âm lượng';

  @override
  String get shortcutVolumeDown => 'Giảm âm lượng';

  @override
  String get shortcutMute => 'Tắt tiếng';

  @override
  String get shortcutRepeat => 'Chế độ lặp lại';

  @override
  String get shortcutLikeCurrent => 'Thích / Bỏ thích bài hiện tại';

  @override
  String get shortcutDismissOverlay => 'Đóng Đang phát / Hộp thoại';

  @override
  String get shortcutBack => 'Quay lại';

  @override
  String get shortcutForward => 'Tiến tới';

  @override
  String get shortcutSwitchTab => 'Chuyển tab thanh bên';

  @override
  String get shortcutKeyRangeTo => 'đến';

  @override
  String get shortcutMediaKeysLabel =>
      'Phím đa phương tiện bàn phím và nút tai nghe';

  @override
  String get shortcutTypingHintMac =>
      'Khi đang nhập văn bản, chỉ ⌘F và Esc có hiệu lực';

  @override
  String get shortcutTypingHintOther =>
      'Khi đang nhập văn bản, chỉ Ctrl+F và Esc có hiệu lực';

  @override
  String get menuBarSettings => 'Cài đặt…';

  @override
  String get menuBarView => 'Hiển thị';

  @override
  String get menuBarWindow => 'Cửa sổ';

  @override
  String get swatchLilac => 'Tử đinh hương';

  @override
  String get swatchSky => 'Xanh trời';

  @override
  String get swatchMint => 'Bạc hà';

  @override
  String get swatchSun => 'Ánh nắng';

  @override
  String get swatchRose => 'Hoa hồng';

  @override
  String get swatchFlame => 'Ngọn lửa';

  @override
  String get settingsGeneral => 'Chung';

  @override
  String get settingsShortcuts => 'Phím tắt';

  @override
  String get settingsPlugins => 'Plugin';

  @override
  String get settingsAbout => 'Giới thiệu';

  @override
  String get settingsAccount => '账号';

  @override
  String get settingsAppearance => 'Giao diện';

  @override
  String get accountCurrentUser => '当前用户';

  @override
  String accountUserId(Object id) {
    return '用户 ID：$id';
  }

  @override
  String get accountChangePassword => '修改密码';

  @override
  String get accountNewPasswordHint => '新密码（至少 12 位）';

  @override
  String get accountConfirmPasswordHint => '确认新密码';

  @override
  String get accountPasswordTooShort => '密码至少 12 位';

  @override
  String get accountPasswordMismatch => '两次输入的密码不一致';

  @override
  String get accountPasswordChanged => '密码已修改';

  @override
  String get accountAdminRequired => '需要管理员账号';

  @override
  String get accountAdminRequiredHint => '只有管理员可以修改密码。';

  @override
  String get settingsLyrics => 'Lời bài hát';

  @override
  String get settingsPlayback => 'Phát nhạc';

  @override
  String get settingsStorage => 'Lưu trữ';

  @override
  String get settingsAccentColor => 'Màu chủ đạo';

  @override
  String get settingsLanguage => 'Ngôn ngữ';

  @override
  String get settingsLibraryDefaultPage => 'Trang mặc định của Thư viện';

  @override
  String get langSystem => 'Theo hệ thống';

  @override
  String get settingsMiniLyric =>
      'Luôn hiện lời bài hát trên trình phát thu gọn';

  @override
  String get settingsKeepRunning => 'Tiếp tục chạy nền khi đóng cửa sổ';

  @override
  String get settingsTrackChangeNotification => 'Thông báo khi chuyển bài';

  @override
  String get trayShowWindow => 'Hiện cửa sổ';

  @override
  String get trayQuit => 'Thoát';

  @override
  String get settingsDynamicIsland => 'Dynamic Island';

  @override
  String get settingsDynamicIslandHint =>
      'Hiển thị bài đang phát quanh phần tai thỏ trên cùng; di chuột vào để mở điều khiển';

  @override
  String aboutDownloadVersion(Object version) {
    return 'Tải $version';
  }

  @override
  String get aboutChecking => 'Đang kiểm tra…';

  @override
  String get aboutCheckUpdate => 'Kiểm tra cập nhật';

  @override
  String aboutVersionPort(Object version) {
    return 'Version $version (web/NAS port)';
  }

  @override
  String get aboutSourcePort =>
      'Source code (web port) · based on upstream YesPlayMusic';

  @override
  String get aboutAutoCheck => 'Tự động kiểm tra cập nhật';

  @override
  String get aboutAnalytics => 'Gửi thống kê sử dụng ẩn danh';

  @override
  String get aboutSourceAndFeedback => 'Mã nguồn & Phản hồi';

  @override
  String aboutVersion(Object version) {
    return 'Phiên bản $version';
  }

  @override
  String get aboutLogs => 'Tệp nhật ký';

  @override
  String get aboutLogsHint => 'Đính kèm khi báo lỗi';

  @override
  String get aboutOpenFolder => 'Mở thư mục';

  @override
  String get aboutOpen => 'Mở';

  @override
  String updaterNewVersion(Object version) {
    return 'Đã có phiên bản mới $version';
  }

  @override
  String get updaterUpToDate => 'Bạn đang dùng phiên bản mới nhất';

  @override
  String get updaterCheckFailed => 'Kiểm tra cập nhật thất bại';

  @override
  String storageClearTitle(Object size) {
    return 'Xóa $size bộ nhớ đệm?';
  }

  @override
  String get storageClearMessage =>
      'Bộ nhớ đệm API, âm thanh và hình ảnh sẽ bị xóa\nvà được tải lại khi cần.';

  @override
  String storageCleared(Object size) {
    return 'Đã xóa $size bộ nhớ đệm';
  }

  @override
  String storageDiskTotal(Object total) {
    return '/ $total total';
  }

  @override
  String storageFree(Object free) {
    return 'Free $free';
  }

  @override
  String storageOther(Object size) {
    return 'Other $size';
  }

  @override
  String storageLibrary(Object count, Object size) {
    return 'Library $count tracks · $size';
  }

  @override
  String storageAudio(Object size) {
    return 'Âm thanh $size';
  }

  @override
  String storageImage(Object size) {
    return 'Hình ảnh $size';
  }

  @override
  String get storageClearing => 'Đang xóa…';

  @override
  String get storageClearCache => 'Xóa bộ nhớ đệm';

  @override
  String get sourceMusicSource => 'Nguồn nhạc';

  @override
  String get sourceLocal => 'Nhạc trên máy';

  @override
  String get sourceLocalDesc => 'Phát tệp âm thanh lưu trên máy tính của bạn';

  @override
  String get sourceBuiltIn => 'Tích hợp sẵn';

  @override
  String get sourceInUse => 'Đang dùng';

  @override
  String get sourceScanning => 'Đang quét…';

  @override
  String get sourceNoFolders => 'Chưa thêm thư mục nào';

  @override
  String sourceFolderAlbums(Object folders, Object albums) {
    return '$folders thư mục, $albums album';
  }

  @override
  String get sourceAddFolderEllipsis => 'Thêm thư mục nhạc…';

  @override
  String get sourceAddFolder => 'Thêm thư mục';

  @override
  String get sourceAddMusicFolder => 'Thêm thư mục nhạc';

  @override
  String get sourceRescan => 'Quét lại';

  @override
  String get sourceMusicFolders => 'Thư mục nhạc';

  @override
  String get sourceNoFoldersAdded => 'Chưa thêm thư mục nhạc nào';

  @override
  String get sourceOpenInFileManager => 'Mở trong trình quản lý tệp';

  @override
  String get sourceShowInFileManager => 'Hiện trong trình quản lý tệp';

  @override
  String get sourceStopScanningFolder => 'Ngừng quét thư mục này';

  @override
  String sourceSwitchedTo(Object name) {
    return 'Đã chuyển sang \"$name\"';
  }

  @override
  String get sourceFolderAlreadyScanned =>
      'Thư mục này đã nằm trong danh sách quét';

  @override
  String get sourceNoMusicFound => 'Không tìm thấy nhạc';

  @override
  String sourceScanningCount(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Đang quét… Đã đọc $countString bài';
  }

  @override
  String sourceFoldersUnreadable(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Không thể đọc $countString thư mục, đã bỏ qua';
  }

  @override
  String get sourceFolderUnreadable => 'Không thể đọc, đã bỏ qua';

  @override
  String get sourceCancelScan => 'Hủy quét';

  @override
  String get sourceNotFound => 'Không tìm thấy nguồn nhạc này';

  @override
  String pluginsLoadedToast(Object count) {
    return 'Đã tải $count plugin';
  }

  @override
  String get pluginFind => 'Tìm plugin';

  @override
  String get pluginInstallTitle => 'Cài đặt plugin';

  @override
  String get pluginTabInstalled => 'Đã cài';

  @override
  String get pluginTabOfficial => 'Chính thức';

  @override
  String get pluginOpenDir => 'Mở thư mục plugin';

  @override
  String get pluginThirdPartyHint =>
      'Plugin bên thứ ba do tác giả tương ứng duy trì';

  @override
  String get pluginDevDocs => 'Tài liệu phát triển plugin ›';

  @override
  String get pluginComingSoon => 'Sắp ra mắt';

  @override
  String get pluginInstallFromLink => 'Cài đặt từ liên kết';

  @override
  String get pluginInstallFromLinkHint =>
      'Kho lưu trữ GitHub, Release hoặc .zip';

  @override
  String pluginUninstallTitle(Object name) {
    return 'Gỡ cài đặt \"$name\"?';
  }

  @override
  String get pluginUninstallMessage =>
      'Cài đặt và trạng thái đăng nhập của plugin cũng sẽ bị xóa';

  @override
  String pluginUninstalled(Object name) {
    return 'Đã gỡ cài đặt \"$name\"';
  }

  @override
  String pluginUpdateAvailable(Object version) {
    return 'Có bản cập nhật: $version';
  }

  @override
  String pluginNeedSetting(Object field) {
    return 'Cần nhập $field';
  }

  @override
  String pluginSignedInAs(Object name) {
    return 'Đã đăng nhập với tên $name';
  }

  @override
  String pluginDisabledToast(Object name) {
    return 'Đã tắt \"$name\"';
  }

  @override
  String pluginEnabledToast(Object name) {
    return 'Đã bật \"$name\"';
  }

  @override
  String get pluginHasUpdate => 'Có bản cập nhật';

  @override
  String get pluginSignInAccount => 'Đăng nhập';

  @override
  String get pluginSettingsEllipsis => 'Cài đặt plugin…';

  @override
  String get pluginDisable => 'Tắt plugin';

  @override
  String get pluginReload => 'Tải lại plugin';

  @override
  String get pluginUninstallEllipsis => 'Gỡ cài đặt plugin…';

  @override
  String get pluginDeleteEllipsis => 'Xóa plugin…';

  @override
  String get pluginDisabledBadge => 'Đã tắt';

  @override
  String get pluginNotLoadedBadge => 'Chưa tải';

  @override
  String get pluginNotLoadedStatus => 'Không tải được plugin';

  @override
  String get pluginEmptyTitle => 'Chưa cài plugin nào';

  @override
  String get pluginEmptyHint => 'Hỗ trợ liên kết GitHub';

  @override
  String get pluginSettingsTitle => 'Cài đặt plugin';

  @override
  String get pluginTestConnection => 'Kiểm tra kết nối';

  @override
  String get pluginTesting => 'Đang kiểm tra…';

  @override
  String get pluginTestOk => 'Đã kết nối';

  @override
  String get pluginSectionAccount => 'Tài khoản';

  @override
  String get pluginSectionCapabilities => 'Tính năng';

  @override
  String get pluginSectionPermissions => 'Quyền hạn';

  @override
  String get pluginDisabledHint => 'Plugin đang tắt. Hãy bật để sử dụng';

  @override
  String get pluginUninstallBtn => 'Gỡ cài đặt plugin';

  @override
  String get pluginSignInSyncHint =>
      'Đăng nhập để đồng bộ yêu thích và danh sách phát';

  @override
  String get pluginGetIt => 'Nhận ›';

  @override
  String pluginUpdatedToast(Object name) {
    return 'Đã cập nhật \"$name\"';
  }

  @override
  String pluginInstalledToast(Object name) {
    return 'Đã cài đặt \"$name\"';
  }

  @override
  String pluginInstallFailed(Object error) {
    return 'Cài đặt thất bại: $error';
  }

  @override
  String get pluginInstallPrompt =>
      'Dán địa chỉ kho lưu trữ GitHub\nhoặc liên kết tải plugin';

  @override
  String get pluginInstallPlaceholder => 'github.com/tac-gia/kho-luu-tru';

  @override
  String get pluginInstallSupportHint =>
      'Hỗ trợ kho GitHub, Release, plugin.json và liên kết .zip';

  @override
  String get pluginReading => 'Đang đọc…';

  @override
  String get pluginNextStep => 'Tiếp theo';

  @override
  String get pluginInstallFromLocal => 'Cài từ thư mục cục bộ…';

  @override
  String pluginPublishedAgo(Object ago) {
    return ', phát hành $ago';
  }

  @override
  String get pluginLocalFolder => 'Thư mục cục bộ';

  @override
  String get pluginLatestCode => 'Mã nguồn mới nhất';

  @override
  String pluginInstalledVersion(Object version) {
    return 'Đã cài $version';
  }

  @override
  String get pluginPermissionsNeeded => 'Quyền cần thiết';

  @override
  String get pluginPermNoNetwork => 'Không truy cập mạng';

  @override
  String get pluginPermNoNetworkDetail =>
      'Không kết nối tới bất kỳ trang web nào';

  @override
  String get pluginPermAnyWebsite => 'Bất kỳ trang web nào';

  @override
  String get pluginPermAnyWebsiteDetail =>
      'Có thể kết nối tới bất kỳ trang web nào';

  @override
  String get pluginPermAnyWebsiteFull => 'Có thể truy cập bất kỳ trang web nào';

  @override
  String get pluginPermNetwork => 'Truy cập mạng';

  @override
  String get pluginPermSignInDetail =>
      'Mở trang đăng nhập và đọc cookie sau khi đăng nhập';

  @override
  String get pluginPermProcess => 'Chạy chương trình cục bộ';

  @override
  String get pluginPermProcessBadge => 'Cần cấp phép riêng';

  @override
  String pluginPermProcessDetail(Object programs) {
    return '$programs. Mặc định tắt; có thể bật trong cài đặt plugin';
  }

  @override
  String get pluginPermIpc => 'Kết nối ứng dụng cục bộ';

  @override
  String pluginPermIpcDetail(Object names) {
    return 'Giao tiếp với ứng dụng khác trên máy này: $names';
  }

  @override
  String get pluginPermStorage => 'Lưu trữ cục bộ';

  @override
  String get pluginPermStorageDetail =>
      'Lưu cài đặt, trạng thái đăng nhập và bộ nhớ đệm';

  @override
  String get pluginCapabilitiesProvided => 'Tính năng cung cấp';

  @override
  String get pluginNavIconHint =>
      'Mục có biểu tượng sẽ được thêm vào thanh bên';

  @override
  String get pluginTrustHint => 'Chỉ cài đặt plugin từ nguồn bạn tin cậy';

  @override
  String get pluginInstalling => 'Đang cài đặt…';

  @override
  String get pluginYourServer => 'máy chủ bạn đã cấu hình';

  @override
  String pluginCanAccessHosts(Object hosts) {
    return 'Truy cập $hosts';
  }

  @override
  String pluginCanAccessHostsMore(Object hosts, Object count) {
    return 'Truy cập $hosts và tổng cộng $count địa chỉ';
  }

  @override
  String get pluginOnlyYourServer =>
      'Chỉ truy cập máy chủ đã cấu hình trong cài đặt';

  @override
  String pluginAndYourServer(Object hosts) {
    return '$hosts và máy chủ đã cấu hình trong cài đặt';
  }

  @override
  String get pluginAnyProgram => 'Bất kỳ chương trình cục bộ nào';

  @override
  String get officialJellyfinDesc => 'Kết nối tới máy chủ Jellyfin';

  @override
  String get officialPlexDesc => 'Kết nối tới Plex Media Server';

  @override
  String get officialSubsonicDesc =>
      'Kết nối tới Navidrome và các máy chủ Subsonic khác';

  @override
  String get officialEmbyDesc => 'Kết nối tới máy chủ Emby';

  @override
  String get officialLastfmDesc => 'Ghi nhận lịch sử nghe nhạc lên Last.fm';

  @override
  String get officialListenbrainzDesc =>
      'Scrobble lên ListenBrainz hoặc máy chủ tự lưu trữ';

  @override
  String get officialDiscordDesc => 'Hiển thị bài bạn đang nghe trên Discord';

  @override
  String get officialWebdavDesc =>
      'Phát nhạc từ máy chủ WebDAV như NAS, Nextcloud hoặc OpenList';

  @override
  String get capSuggest => 'Gợi ý tìm kiếm';

  @override
  String get capLyrics => 'Lời bài hát';

  @override
  String get capPlaylist => 'Danh sách phát';

  @override
  String get capEditPlaylist => 'Sửa danh sách phát';

  @override
  String get capFavorites => 'Yêu thích';

  @override
  String get capAlbum => 'Album';

  @override
  String get capArtist => 'Nghệ sĩ';

  @override
  String get capRadio => 'Radio';

  @override
  String get capSimilar => 'Tương tự';

  @override
  String get capHistory => 'Lịch sử';

  @override
  String get capScrobble => 'Scrobbling';

  @override
  String get capPlaybackStatus => 'Trạng thái phát';

  @override
  String get capDislike => 'Không thích';

  @override
  String get capTrackMenu => 'Menu bài hát';

  @override
  String get mcpPortRangeError =>
      'Số cổng phải nằm trong khoảng 1024 đến 65535';

  @override
  String mcpPortUpdated(Object port) {
    return 'Đã cập nhật cổng thành $port';
  }

  @override
  String mcpCopiedLabel(Object label) {
    return 'Đã sao chép $label';
  }

  @override
  String mcpRunning(Object url) {
    return 'Đang chạy · $url';
  }

  @override
  String get mcpStopped => 'Đã dừng';

  @override
  String get mcpEnableLocal => 'Bật máy chủ MCP cục bộ';

  @override
  String get mcpEnableHint =>
      'Chỉ lắng nghe trên 127.0.0.1 để các ứng dụng AI bên ngoài điều khiển phát nhạc và tìm kiếm';

  @override
  String mcpSessions(Object count) {
    return '$count phiên';
  }

  @override
  String get mcpListenPort => 'Cổng lắng nghe';

  @override
  String get mcpPortHint => 'Mặc định 18888 (Streamable HTTP)';

  @override
  String get mcpLazyMode => 'Chế độ tải lười MCP';

  @override
  String mcpLazyHintOn(Object core, Object lazy) {
    return 'Ban đầu chỉ hiển thị $core công cụ cốt lõi + $lazy công cụ mở rộng theo nhu cầu';
  }

  @override
  String mcpLazyHintOff(Object total) {
    return 'Hiển thị toàn bộ $total công cụ mà nguồn nhạc hiện tại hỗ trợ';
  }

  @override
  String get mcpReadOnly => 'Chế độ an toàn chỉ đọc';

  @override
  String get mcpReadOnlyHint =>
      'Chặn các thao tác ghi như sửa danh sách phát, bình luận và thích';

  @override
  String get mcpAuthSection => 'Xác thực';

  @override
  String get mcpRequireToken => 'Yêu cầu Bearer Token';

  @override
  String get mcpRequireTokenHint =>
      'Máy khách phải gửi tiêu đề Authorization: Bearer <token>';

  @override
  String get mcpHttpConfigTitle => 'Cấu hình máy khách (Streamable HTTP)';

  @override
  String get mcpHttpConfigDesc =>
      'Dành cho các ứng dụng HTTP MCP như Antigravity, Cursor và Claude:';

  @override
  String get mcpCopyHttpConfig => 'Sao chép cấu hình HTTP';

  @override
  String get mcpHttpConfigLabel => 'Cấu hình Streamable HTTP';

  @override
  String get mcpStdioConfigTitle =>
      'Cấu hình cầu nối Stdio (Tự động đánh thức)';

  @override
  String get mcpStdioConfigDesc =>
      'Dành cho máy khách chỉ hỗ trợ stdio; tự động khởi chạy nền nếu ứng dụng chưa mở:';

  @override
  String get mcpCopyStdioConfig => 'Sao chép cấu hình Stdio';

  @override
  String get mcpStdioConfigLabel => 'Cấu hình cầu nối Stdio';

  @override
  String mcpPortStartFailed(Object port, Object error) {
    return 'Không thể khởi động trên cổng $port: $error';
  }

  @override
  String get tabSongs => 'Bài hát';

  @override
  String get tabAlbums => 'Album';

  @override
  String get tabPlaylists => 'Danh sách phát';

  @override
  String get tabArtists => 'Nghệ sĩ';

  @override
  String get tabArtistSearch => 'Nghệ sĩ';

  @override
  String get sortTitleAZ => 'Tiêu đề A-Z';

  @override
  String get sortReleaseDate => 'Ngày phát hành';

  @override
  String get sortDefault => 'Mặc định';

  @override
  String get sortAlbumAZ => 'Album A-Z';

  @override
  String get libraryEmptyTitle => 'Thư viện của bạn đang trống';

  @override
  String get libraryAddSource => 'Thêm nguồn nhạc';

  @override
  String get libraryNoAlbums => 'Chưa có album nào';

  @override
  String get libraryNoSongs => 'Chưa có bài hát nào';

  @override
  String get libraryLiked => 'Liked Songs';

  @override
  String get libraryNoPlaylists => 'Chưa có danh sách phát nào';

  @override
  String get libraryNoArtists => 'Chưa có nghệ sĩ nào';

  @override
  String get libraryEarlier => 'Trước đó';

  @override
  String get libraryCreatedByMe => 'Do tôi tạo';

  @override
  String get libraryCollected => 'Đã lưu';

  @override
  String countTracks(Object count) {
    return '$count bài';
  }

  @override
  String countSongs(Object count) {
    return '$count bài hát';
  }

  @override
  String countAlbums(Object count) {
    return '$count album';
  }

  @override
  String countPlays(Object count) {
    return '$count lượt nghe';
  }

  @override
  String countComments(Object count) {
    return '$count bình luận';
  }

  @override
  String durationHours(Object count) {
    return '$count giờ';
  }

  @override
  String durationMinutes(Object count) {
    return '$count phút';
  }

  @override
  String albumTracksDuration(Object tracks, Object minutes) {
    return '$tracks bài · $minutes phút';
  }

  @override
  String get albumNotFound => 'Không tìm thấy album này';

  @override
  String get albumKindAlbum => 'Album';

  @override
  String get albumKindSingle => 'Đĩa đơn';

  @override
  String get albumKindCompilation => 'Tuyển tập';

  @override
  String get albumTracksTitle => 'Danh sách bài';

  @override
  String albumReleasedIn(Object year) {
    return 'Phát hành năm $year';
  }

  @override
  String albumReleasedOn(Object date) {
    return 'Phát hành ngày $date';
  }

  @override
  String artistFollowed(Object name) {
    return 'Đã theo dõi $name';
  }

  @override
  String get artistUnfollowed => 'Đã bỏ theo dõi';

  @override
  String get artistFollowFailed => 'Không thể theo dõi, hãy thử lại sau';

  @override
  String get artistUnfollowFailed => 'Không thể bỏ theo dõi, hãy thử lại sau';

  @override
  String get artistSimilar => 'Nghệ sĩ tương tự';

  @override
  String artistHotTracksOf(Object name) {
    return 'Bài hát nổi bật của $name';
  }

  @override
  String get artistLatestRelease => 'Phát hành mới nhất';

  @override
  String get artistHotTracks => 'Bài hát nổi bật';

  @override
  String get artistSinglesAndEps => 'Đĩa đơn & EP';

  @override
  String get playlistSearchPlaceholder => 'Tìm trong danh sách phát';

  @override
  String get playlistColTitle => 'Tiêu đề';

  @override
  String get playlistColAlbum => 'Album';

  @override
  String get playlistColAdded => 'Ngày thêm';

  @override
  String get playlistEmpty => 'Chưa có bài hát nào trong danh sách phát này';

  @override
  String playlistNoMatch(Object query) {
    return 'Không tìm thấy \"$query\"';
  }

  @override
  String playlistTagCount(Object tag, Object count) {
    return '\"$tag\" có $count bài';
  }

  @override
  String get searchPlaceholder =>
      'Tìm bài hát, album, nghệ sĩ và danh sách phát';

  @override
  String get searchUnsupported => 'Plugin này không hỗ trợ tìm kiếm.';

  @override
  String get searchRecent => 'Tìm kiếm gần đây';

  @override
  String get searchRecentResults => 'Kết quả gần đây';

  @override
  String get searchHot => 'Thịnh hành';

  @override
  String get searchRemoveHistory => 'Xóa khỏi lịch sử';

  @override
  String get searchNoSongs => 'Không tìm thấy bài hát';

  @override
  String get searchNoAlbums => 'Không tìm thấy album';

  @override
  String get searchNoArtists => 'Không tìm thấy nghệ sĩ';

  @override
  String get searchNoPlaylists => 'Không tìm thấy danh sách phát';

  @override
  String searchNoResults(Object query) {
    return 'Không có kết quả cho \"$query\"';
  }

  @override
  String searchViewAllSongs(Object count) {
    return 'Xem tất cả $count bài hát';
  }

  @override
  String searchViewAllAlbums(Object count) {
    return 'Xem tất cả $count album';
  }

  @override
  String searchAllCount(Object count) {
    return 'Tất cả ($count)';
  }

  @override
  String searchQueueName(Object query) {
    return 'Tìm \"$query\"';
  }

  @override
  String searchMcpQueueName(Object query) {
    return 'Tìm kiếm: $query';
  }

  @override
  String get commentSortHot => 'Nổi bật';

  @override
  String get commentSortLatest => 'Mới nhất';

  @override
  String get commentWrite => 'Viết bình luận';

  @override
  String get commentEmpty => 'Chưa có bình luận nào';

  @override
  String get commentLoadFailed => 'Tải bình luận thất bại';

  @override
  String get commentLikeFailed => 'Thích thất bại';

  @override
  String get commentAnonymous => 'Ẩn danh';

  @override
  String get commentReply => 'Trả lời';

  @override
  String get commentPosted => 'Đã đăng bình luận';

  @override
  String get commentReplyPosted => 'Đã đăng phản hồi';

  @override
  String get commentPostFailed => 'Đăng thất bại';

  @override
  String get commentWriteTo => 'Bình luận về';

  @override
  String get commentPosting => 'Đang đăng…';

  @override
  String get commentPost => 'Đăng';

  @override
  String get commentPlaceholder => 'Viết bình luận…';

  @override
  String commentReplyPlaceholder(Object name) {
    return 'Trả lời $name…';
  }

  @override
  String get profileLocalUnsupported => 'Nhạc trên máy không có trang hồ sơ.';

  @override
  String profileSourceUnsupported(Object name) {
    return '\"$name\" không có trang hồ sơ.';
  }

  @override
  String profileSignInHint(Object name) {
    return 'Đăng nhập \"$name\" để xem hồ sơ của bạn.';
  }

  @override
  String get profileTopArtists => 'Nghệ sĩ nghe nhiều nhất';

  @override
  String get profileMostPlayed => 'Nghe nhiều nhất';

  @override
  String get profileMyPlaylists => 'Danh sách phát của tôi';

  @override
  String signOutConfirmTitle(Object name) {
    return 'Đăng xuất khỏi \"$name\"?';
  }

  @override
  String get signOutConfirmMessage =>
      'Thư viện, danh sách phát và gợi ý từ nguồn này sẽ bị ẩn\ncho đến khi bạn đăng nhập lại.';

  @override
  String signInDialogTitle(Object name) {
    return 'Đăng nhập $name';
  }

  @override
  String get signInQrFailed => 'Tạo mã QR thất bại';

  @override
  String get remoteNeedSignIn => 'Cần đăng nhập';

  @override
  String remoteErrorKind(Object kind) {
    return 'Đã xảy ra lỗi ($kind)';
  }

  @override
  String remotePluginMissing(Object id) {
    return 'Plugin $id chưa được tải. Bạn có thể tải lại plugin trong Cài đặt.';
  }

  @override
  String get remoteSwitchToLocalHint =>
      'Bạn có thể chuyển lại về Nhạc trên máy trong Cài đặt';

  @override
  String get remoteNoDiscover =>
      'Plugin này không có trang Khám phá. Hãy thử Tìm kiếm.';

  @override
  String get remoteNoHome => 'Plugin này không có Trang chủ. Hãy thử Tìm kiếm.';

  @override
  String get remoteNoContent => 'Chưa có nội dung nào ở đây.';

  @override
  String get remotePlayAlbumFailed =>
      'Không thể phát album này, hãy thử lại sau';

  @override
  String get greetingLateNight => 'Đêm muộn rồi';

  @override
  String get greetingMorning => 'Chào buổi sáng';

  @override
  String get greetingNoon => 'Chào buổi trưa';

  @override
  String get greetingAfternoon => 'Chào buổi chiều';

  @override
  String get greetingEvening => 'Chào buổi tối';

  @override
  String get localRecentlyAdded => 'Mới thêm gần đây';

  @override
  String get localEmptyHint =>
      'Chưa có bài hát nào. Hãy thêm thư mục nhạc trong Cài đặt';

  @override
  String get localArtistNotFound => 'Không tìm thấy nghệ sĩ này';

  @override
  String get localFileMovedOrDeleted => 'Tệp đã bị di chuyển hoặc xóa';

  @override
  String get timeJustNow => 'Vừa xong';

  @override
  String timeMinutesAgo(Object count) {
    return '$count phút trước';
  }

  @override
  String timeHoursAgo(Object count) {
    return '$count giờ trước';
  }

  @override
  String timeDaysAgo(Object count) {
    return '$count ngày trước';
  }

  @override
  String timeMonthsAgo(Object count) {
    return '$count tháng trước';
  }

  @override
  String timeYearsAgo(Object count) {
    return '$count năm trước';
  }

  @override
  String get timeToday => 'Hôm nay';

  @override
  String get timeYesterday => 'Hôm qua';

  @override
  String dateYear(Object year) {
    return 'Năm $year';
  }

  @override
  String dateYearMonth(Object year, Object month) {
    return '$month/$year';
  }

  @override
  String dateMonthDay(Object month, Object day) {
    return '$day/$month';
  }

  @override
  String dateYearMonthDay(Object year, Object month, Object day) {
    return '$day/$month/$year';
  }

  @override
  String toastSignedInAs(Object name) {
    return 'Đã đăng nhập: $name';
  }

  @override
  String get toastPipBlocked =>
      'Could not open the mini window — allow pop-ups for this site and try again';

  @override
  String get toastNotSignedIn => 'Chưa đăng nhập';

  @override
  String get toastSignOutFailed => 'Đăng xuất thất bại';

  @override
  String get toastPlayAlbumFailed => 'Không thể phát album này';

  @override
  String get toastPlayPlaylistFailed => 'Không thể phát danh sách phát này';

  @override
  String toastPlaybackError(Object error) {
    return 'Lỗi phát nhạc: $error';
  }

  @override
  String toastCannotPlayTrack(Object title) {
    return 'Không thể phát \"$title\"';
  }

  @override
  String toastStationEmpty(Object name) {
    return '$name chưa có bài hát nào';
  }

  @override
  String toastStationOpenFailed(Object name) {
    return 'Không thể mở $name';
  }

  @override
  String toastAddedToPlaylist(Object name) {
    return 'Đã thêm vào \"$name\"';
  }

  @override
  String toastAddToPlaylistFailed(Object name) {
    return 'Không thể thêm vào \"$name\"';
  }

  @override
  String toastPlaylistCreated(Object name) {
    return 'Đã tạo danh sách phát \"$name\"';
  }

  @override
  String get toastCreatePlaylistFailed => 'Không thể tạo danh sách phát';

  @override
  String get toastRemovedFromPlaylist => 'Đã xóa khỏi danh sách phát';

  @override
  String get toastRemoveFromPlaylistFailed =>
      'Không thể xóa khỏi danh sách phát';

  @override
  String get toastNoSimilarFound => 'Không tìm thấy bài hát tương tự';

  @override
  String toastSimilarQueueName(Object title) {
    return 'Tương tự \"$title\"';
  }

  @override
  String get toastFindSimilarFailed => 'Không thể tìm bài hát tương tự';

  @override
  String toastActionFailed(Object title) {
    return '\"$title\" thất bại';
  }

  @override
  String get toastDisliked => 'Sẽ giảm gợi ý những bài hát tương tự';

  @override
  String toastDislikeFailed(Object name) {
    return 'Không thể thông báo cho $name';
  }

  @override
  String get toastLikeFailed => 'Không thể thích bài hát này';

  @override
  String get toastUnlikeFailed => 'Không thể bỏ thích';

  @override
  String get toastSaveAlbumFailed => 'Không thể lưu album này';

  @override
  String get toastUnsaveAlbumFailed => 'Không thể xóa album này';

  @override
  String toastAlbumSaved(Object title) {
    return 'Đã lưu \"$title\"';
  }

  @override
  String get toastAlbumUnsaved => 'Đã xóa khỏi thư viện';

  @override
  String get toastCoverFetched => '封面已更新';

  @override
  String get toastCoverNotFound => '未找到匹配封面';

  @override
  String get toastCoverPickNeeded => '请在服务端文件系统选择图片，然后通过 API 调用设置';

  @override
  String get toastSavePlaylistFailed => 'Không thể lưu danh sách phát này';

  @override
  String get toastUnsavePlaylistFailed => 'Không thể xóa danh sách phát này';

  @override
  String toastPlaylistSaved(Object title) {
    return 'Đã lưu \"$title\"';
  }

  @override
  String get toastPlaylistUnsaved => 'Đã xóa khỏi thư viện';

  @override
  String get actionScrapeTrack => '刮削歌曲';

  @override
  String get actionScrapeAlbum => '刮削专辑';

  @override
  String get scrapeFieldArtist => '歌手';

  @override
  String get scrapeFieldTitle => '曲目 / 专辑';

  @override
  String get scrapeHintArtist => '输入歌手名';

  @override
  String get scrapeHintTitle => '输入曲目或专辑标题';

  @override
  String get scrapeSearch => '搜索';

  @override
  String get scrapeSearching => '搜索中…';

  @override
  String get scrapeNoResults => '未找到结果';

  @override
  String scrapeSearchFailed(Object error) {
    return '搜索失败：$error';
  }

  @override
  String get scrapeApply => '应用';

  @override
  String get toastScrapeApplied => '元数据已更新';

  @override
  String get toastScrapeFailed => '应用元数据失败';

  @override
  String pluginErrIdTaken(Object id) {
    return 'id $id đã được sử dụng';
  }

  @override
  String pluginErrMinAppVersion(Object required, Object current) {
    return 'Yêu cầu YesPlayMusic $required trở lên (hiện tại: $current)';
  }

  @override
  String get pluginErrEmptyLink => 'Vui lòng nhập liên kết';

  @override
  String get pluginErrInvalidLink => 'Không nhận diện được liên kết này';

  @override
  String pluginErrDownloadNetwork(Object error) {
    return 'Tải xuống thất bại, hãy kiểm tra mạng: $error';
  }

  @override
  String pluginErrRepoNotFound(Object slug) {
    return 'Không tìm thấy kho lưu trữ GitHub $slug';
  }

  @override
  String pluginErrNoManifestInPath(Object path) {
    return 'Không tìm thấy plugin.json trong $path';
  }

  @override
  String get pluginErrNoManifestInLink =>
      'Không tìm thấy plugin.json ở liên kết này';

  @override
  String pluginErrMissingEntry(Object file) {
    return 'Plugin thiếu tệp khởi chạy $file';
  }

  @override
  String pluginErrNotFoundUrl(Object url) {
    return 'Không tìm thấy: $url';
  }

  @override
  String get pluginErrGithubRateLimit =>
      'GitHub tạm thời từ chối yêu cầu (giới hạn tần suất). Vui lòng thử lại sau';

  @override
  String pluginErrDownloadHttp(Object code) {
    return 'Tải xuống thất bại: HTTP $code';
  }

  @override
  String get pluginErrNonPublicUrl =>
      'Link must not point to localhost, private networks or reserved addresses';

  @override
  String get pluginErrTooLarge => 'Plugin quá lớn (vượt quá 50 MB)';

  @override
  String get pluginErrInvalidZip => 'Tệp đã tải không phải tệp .zip hợp lệ';

  @override
  String pluginErrManifestJson(Object error) {
    return 'plugin.json không phải JSON hợp lệ: $error';
  }

  @override
  String get pluginErrManifestObject =>
      'plugin.json phải là một đối tượng JSON';

  @override
  String pluginErrManifestIdChars(Object id) {
    return 'id \"$id\" chỉ được chứa chữ thường, chữ số và . _ -';
  }

  @override
  String get pluginErrManifestIdLocal => 'id \"local\" được dành riêng';

  @override
  String get pluginErrManifestNoName => 'Thiếu trường name';

  @override
  String pluginErrManifestMain(Object file) {
    return 'main \"$file\" phải là tệp .js nằm trong thư mục plugin';
  }

  @override
  String pluginErrManifestIcon(Object file) {
    return 'icon \"$file\" phải là tệp png, jpg hoặc webp nằm trong thư mục plugin';
  }

  @override
  String pluginErrStopped(Object name) {
    return '$name đã dừng';
  }

  @override
  String pluginErrNoManifestDir(Object dir) {
    return '$dir: thiếu plugin.json';
  }

  @override
  String pluginErrMinVersionSimple(Object name, Object version) {
    return '$name yêu cầu YesPlayMusic $version trở lên';
  }

  @override
  String pluginErrProcessExited(Object name) {
    return '$name: tiến trình plugin đã thoát bất ngờ';
  }

  @override
  String pluginErrNotObject(Object name, Object op) {
    return '$name.$op không trả về một đối tượng';
  }

  @override
  String pluginErrNotArray(Object name, Object op) {
    return '$name.$op không trả về một mảng';
  }

  @override
  String pluginErrInvalidStreamUrl(Object name) {
    return '$name trả về địa chỉ phát không hợp lệ';
  }

  @override
  String pluginErrDuplicateId(Object id) {
    return 'Trùng id với plugin khác: $id';
  }

  @override
  String pluginErrTimeoutDisabled(Object seconds) {
    return 'Plugin không phản hồi sau $seconds giây và đã bị tắt';
  }

  @override
  String get pluginErrOomDisabled => 'Plugin hết bộ nhớ và đã bị tắt';

  @override
  String get pluginErrLoadTimeout => 'Hết thời gian tải';

  @override
  String pluginErrOpTimeout(Object op, Object seconds) {
    return '$op quá thời gian chờ ($seconds giây)';
  }

  @override
  String get pluginErrClosed => 'Plugin đã đóng';

  @override
  String sourceErrUnsupported(Object name, Object op) {
    return '$name không hỗ trợ $op';
  }

  @override
  String sourceErrNotFound(Object source) {
    return 'Không tìm thấy nguồn: $source';
  }

  @override
  String get actionReplace => 'Thay thế';

  @override
  String pluginIdConflict(Object name, Object source) {
    return '\"$name\" đã được cài từ $source, một nguồn khác có cùng id. Thay thế sẽ xóa cài đặt, trạng thái đăng nhập và các quyền đã cấp.';
  }

  @override
  String pluginIdConflictUnknown(Object name) {
    return '\"$name\" đã được cài với cùng id nhưng không thể xác nhận cùng nguồn. Thay thế sẽ xóa cài đặt, trạng thái đăng nhập và các quyền đã cấp.';
  }

  @override
  String get pluginCheckUpdate => 'Kiểm tra cập nhật';

  @override
  String pluginUpToDate(Object name) {
    return '\"$name\" đã là phiên bản mới nhất';
  }

  @override
  String pluginUpdateFoundToast(Object name, Object version) {
    return '\"$name\" có thể cập nhật lên $version';
  }

  @override
  String pluginUpdateCheckFailed(Object error) {
    return 'Không thể kiểm tra cập nhật: $error';
  }

  @override
  String get pluginSectionUpdates => 'Cập nhật';

  @override
  String get pluginAutoUpdate => 'Tự động cập nhật';

  @override
  String get pluginAutoUpdateDetail =>
      'Cài đặt phiên bản mới ở chế độ nền. Phiên bản yêu cầu quyền mới vẫn cần bạn xác nhận.';

  @override
  String get pluginAutoUpdateUnsupported =>
      'Chỉ hỗ trợ plugin cài từ GitHub hoặc khai báo kho GitHub trong plugin.json.';

  @override
  String pluginAutoUpdatedToast(Object name, Object version) {
    return 'Đã cập nhật \"$name\" lên $version';
  }

  @override
  String get settingsReplayGain => 'Cân bằng âm lượng';

  @override
  String get settingsReplayGainHint => 'Giữ âm lượng đồng đều giữa các bài hát';

  @override
  String get gainModeOff => 'Tắt';

  @override
  String get gainModeTrack => 'Theo bài hát';

  @override
  String get gainModeAlbum => 'Theo album';

  @override
  String get gainModeSmart => 'Thông minh';

  @override
  String get gainModeOffInfo =>
      'Phát bài hát theo âm lượng gốc, không điều chỉnh.';

  @override
  String get gainModeTrackInfo =>
      'Mỗi bài hát được điều chỉnh về mức âm lượng tương đương. Phù hợp khi phát ngẫu nhiên hoặc nghe danh sách phát từ nhiều album.';

  @override
  String get gainModeAlbumInfo =>
      'Điều chỉnh cả album cùng nhau để giữ nguyên sắc thái to nhỏ giữa các bài. Phù hợp khi nghe trọn album.';

  @override
  String get gainModeSmartInfo =>
      'Dùng Theo album khi phát album theo thứ tự, và Theo bài hát trong các trường hợp khác (ngẫu nhiên, danh sách phát, radio).';

  @override
  String get gainModeNote =>
      'Cần thẻ ReplayGain trong tệp nhạc hoặc thông tin âm lượng từ plugin. Bài hát không có cả hai sẽ không được điều chỉnh.';

  @override
  String get settingsEqualizer => 'Bộ cân bằng âm thanh';

  @override
  String get eqPresetFlat => 'Phẳng';

  @override
  String get eqPresetPop => 'Pop';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetVocal => 'Giọng hát';

  @override
  String get eqPresetBassBoost => 'Tăng âm trầm';

  @override
  String get eqPresetTrebleBoost => 'Tăng âm bổng';

  @override
  String get eqPresetClassical => 'Cổ điển';

  @override
  String get eqPresetJazz => 'Jazz';

  @override
  String get eqPresetElectronic => 'Điện tử';

  @override
  String get eqPresetCustom => 'Tùy chỉnh';

  @override
  String get sleepTimer => 'Hẹn giờ tắt';

  @override
  String sleepMinutes(Object n) {
    return '$n phút';
  }

  @override
  String get sleepCustom => 'Tùy chỉnh…';

  @override
  String get sleepAfterTrack => 'Hết bài này';

  @override
  String get sleepOff => 'Tắt hẹn giờ';

  @override
  String sleepLeft(Object time) {
    return 'Còn $time';
  }

  @override
  String get sleepCustomTitle => 'Dừng phát nhạc sau';

  @override
  String get sleepCustomPlaceholder => 'Số phút';

  @override
  String get sleepCustomAction => 'Bắt đầu';

  @override
  String toastSleepIn(Object n) {
    return 'Sẽ dừng phát nhạc sau $n phút';
  }

  @override
  String get toastSleepAfterTrack => 'Sẽ dừng phát nhạc sau khi hết bài này';

  @override
  String get toastSleepOff => 'Đã tắt hẹn giờ';

  @override
  String get shortcutEnableGlobal => 'Bật phím tắt toàn cục';

  @override
  String get shortcutResetDefaults => 'Khôi phục mặc định';

  @override
  String get shortcutColumnAction => 'Thao tác';

  @override
  String get shortcutScopeApp => 'Trong ứng dụng';

  @override
  String get shortcutScopeGlobal => 'Toàn cục';

  @override
  String get shortcutUnset => 'Chưa đặt';

  @override
  String get shortcutOpenSearch => 'Mở tìm kiếm';

  @override
  String get shortcutModifiers => 'Phím bổ trợ';

  @override
  String get shortcutMainKey => 'Phím chính';

  @override
  String get shortcutMoreKeys => 'Thêm phím';

  @override
  String get shortcutCommonKeys => 'Phím phổ biến';

  @override
  String get shortcutClear => 'Xóa';

  @override
  String get shortcutReplace => 'Thay thế';

  @override
  String shortcutConflictUsedBy(Object action) {
    return 'Đang dùng cho \"$action\"';
  }

  @override
  String storageCover(Object size) {
    return 'Artwork $size';
  }

  @override
  String get pluginAccountAdminOnly =>
      'Plugin accounts are managed by the NAS administrator.';

  @override
  String get syncConflictTitle => 'Xung đột đồng bộ';

  @override
  String get syncConflictNotice =>
      'Thiết bị khác đã sửa tài liệu này. Bản nháp trên trình duyệt được giữ lại. Xem trong Cài đặt → Chung.';

  @override
  String get syncKeepLocal => 'Giữ bản trên trình duyệt';

  @override
  String get pluginPermLocalLibrary => 'Đọc thư viện nhạc trên NAS';

  @override
  String get pluginPermLocalLibraryInstall =>
      'Mặc định tắt. Sau khi cài đặt, hãy cấp quyền trong cài đặt plugin.';

  @override
  String get pluginPermLocalLibraryDetail =>
      'Cho phép liệt kê và phát các bài đã lập chỉ mục mà không cấp quyền truy cập tệp hay thiết bị đầu cuối.';
}
