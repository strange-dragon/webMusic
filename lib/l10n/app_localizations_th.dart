// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Thai (`th`).
class AppLocalizationsTh extends AppLocalizations {
  AppLocalizationsTh([String locale = 'th']) : super(locale);

  @override
  String get navHome => 'หน้าหลัก';

  @override
  String get navDiscover => 'สำรวจ';

  @override
  String get navLibrary => 'คลังเพลง';

  @override
  String get navSearch => 'ค้นหา';

  @override
  String get navSearchPage => 'ค้นหา';

  @override
  String get navSettings => 'การตั้งค่า';

  @override
  String get navProfile => 'โปรไฟล์';

  @override
  String get actionPlay => 'เล่น';

  @override
  String get actionPause => 'หยุดชั่วคราว';

  @override
  String get actionPlayAll => 'เล่นทั้งหมด';

  @override
  String get actionShuffle => 'สุ่มเล่น';

  @override
  String get actionNext => 'ถัดไป';

  @override
  String get actionPrev => 'ก่อนหน้า';

  @override
  String get actionLike => 'ถูกใจ';

  @override
  String get actionUnlike => 'เลิกถูกใจ';

  @override
  String get actionSaveAlbum => 'บันทึกอัลบั้ม';

  @override
  String get actionSavePlaylist => 'บันทึกเพลย์ลิสต์';

  @override
  String get actionUnsave => 'ลบออกจากคลังเพลง';

  @override
  String get actionFollow => 'ติดตาม';

  @override
  String get actionFollowing => 'กำลังติดตาม';

  @override
  String get actionMore => 'เพิ่มเติม';

  @override
  String get actionBack => 'ย้อนกลับ';

  @override
  String get actionClose => 'ปิด';

  @override
  String get windowMinimize => 'ย่อหน้าต่าง';

  @override
  String get windowMaximize => 'ขยายเต็มจอ';

  @override
  String get windowRestore => 'คืนขนาดหน้าต่าง';

  @override
  String get actionCancel => 'ยกเลิก';

  @override
  String get actionConfirm => 'ตกลง';

  @override
  String get actionClear => 'ล้าง';

  @override
  String get actionClearShort => 'ล้าง';

  @override
  String get actionRetry => 'ลองใหม่';

  @override
  String get actionOpen => 'เปิด';

  @override
  String get actionSave => 'บันทึก';

  @override
  String get actionSaving => 'กำลังบันทึก…';

  @override
  String get actionDone => 'เสร็จสิ้น';

  @override
  String get actionApply => 'นำไปใช้';

  @override
  String get actionCopy => 'คัดลอก';

  @override
  String get actionReset => 'รีเซ็ต';

  @override
  String get actionAdd => 'เพิ่ม';

  @override
  String get actionSelect => 'เลือก';

  @override
  String get actionAll => 'ทั้งหมด';

  @override
  String get actionCollapse => 'ยุบ';

  @override
  String get actionExpandAllCategories => 'หมวดหมู่ทั้งหมด';

  @override
  String get actionPrevPage => 'หน้าก่อนหน้า';

  @override
  String get actionNextPage => 'หน้าถัดไป';

  @override
  String get actionViewFullText => 'อ่านเพิ่มเติม';

  @override
  String get actionShow => 'แสดง';

  @override
  String get actionHide => 'ซ่อน';

  @override
  String get actionReload => 'โหลดใหม่';

  @override
  String get actionInstall => 'ติดตั้ง';

  @override
  String get actionUpdate => 'อัปเดต';

  @override
  String get actionUninstall => 'ถอนการติดตั้ง';

  @override
  String get actionEnable => 'เปิดใช้งาน';

  @override
  String get actionSignIn => 'เข้าสู่ระบบ';

  @override
  String get actionSignOut => 'ออกจากระบบ';

  @override
  String get actionManageSources => 'จัดการแหล่งเพลง';

  @override
  String get actionManagePlugins => 'จัดการปลั๊กอิน';

  @override
  String get actionGoSearch => 'ไปที่ค้นหา';

  @override
  String get actionLoadMore => 'โหลดเพิ่มเติม';

  @override
  String get stateLoading => 'กำลังโหลด…';

  @override
  String get stateLoadingShort => 'กำลังโหลด…';

  @override
  String get stateLoadFailed => 'โหลดไม่สำเร็จ';

  @override
  String get stateCouldNotLoad => 'ไม่สามารถโหลดได้';

  @override
  String get stateSigningIn => 'กำลังเข้าสู่ระบบ…';

  @override
  String get stateSigningInShort => 'เข้าสู่ระบบ…';

  @override
  String get stateSignedIn => 'เข้าสู่ระบบแล้ว';

  @override
  String get stateNotSignedIn => 'ยังไม่ได้เข้าสู่ระบบ';

  @override
  String get stateNone => 'ไม่มี';

  @override
  String get statePleaseSelect => 'เลือก';

  @override
  String get stateCopied => 'คัดลอกแล้ว';

  @override
  String get stateSaved => 'บันทึกแล้ว';

  @override
  String stateSaveFailed(Object error) {
    return 'บันทึกไม่สำเร็จ: $error';
  }

  @override
  String get miniShuffleOn => 'สุ่มเล่น: เปิด';

  @override
  String get miniRepeatOn => 'เล่นซ้ำทั้งหมด';

  @override
  String get miniRepeatOne => 'เล่นซ้ำเพลงเดียว';

  @override
  String get miniRepeatOff => 'ไม่เล่นซ้ำ';

  @override
  String get miniPip => 'Mini player window';

  @override
  String get miniPipClose => 'Close the mini player window';

  @override
  String get miniQueue => 'คิวเพลง';

  @override
  String get miniOpenNowPlaying => 'เปิดกำลังเล่น';

  @override
  String get miniMute => 'ปิดเสียง';

  @override
  String get npTitle => 'กำลังเล่น';

  @override
  String get npComments => 'ความคิดเห็น';

  @override
  String get npSimilar => 'เพลงที่คล้ายกัน';

  @override
  String npSimilarTo(Object title) {
    return 'คล้ายกับ $title';
  }

  @override
  String get npNoSimilar => 'ไม่พบเพลงที่คล้ายกัน';

  @override
  String get npUpNext => 'ถัดไป';

  @override
  String get npQueueEmpty => 'ไม่มีเพลงในคิวแล้ว';

  @override
  String get npFromPrefix => 'จาก ';

  @override
  String get npViewAlbum => 'ดูอัลบั้ม';

  @override
  String get npViewArtist => 'ดูศิลปิน';

  @override
  String get menuPlayNext => 'เล่นเป็นเพลงถัดไป';

  @override
  String get menuAddedNext => 'จะเล่นเป็นเพลงถัดไป';

  @override
  String get menuAddToQueue => 'เพิ่มเข้าคิวเพลง';

  @override
  String get menuAddedToQueue => 'เพิ่มเข้าคิวแล้ว';

  @override
  String get menuAddToPlaylist => 'เพิ่มลงเพลย์ลิสต์';

  @override
  String get menuCreatePlaylist => 'สร้างเพลย์ลิสต์ใหม่';

  @override
  String get menuPlaylistNamePlaceholder => 'ชื่อเพลย์ลิสต์';

  @override
  String get menuCreateAndAdd => 'สร้างและเพิ่ม';

  @override
  String get menuPlaySimilar => 'เล่นเพลงที่คล้ายกัน';

  @override
  String get menuDislike => 'ไม่ชอบ';

  @override
  String get menuRemoveFromPlaylist => 'ลบออกจากเพลย์ลิสต์';

  @override
  String get shortcutGroupPlayback => 'การเล่น';

  @override
  String get shortcutGroupUi => 'อินเทอร์เฟซ';

  @override
  String get shortcutGroupMediaKeys => 'ปุ่มควบคุมสื่อ';

  @override
  String get shortcutPlayPause => 'เล่น / หยุดชั่วคราว';

  @override
  String get shortcutSpaceKey => 'Space';

  @override
  String get shortcutSeekForward => 'กรอไปข้างหน้า 5 วิ';

  @override
  String get shortcutSeekBackward => 'กรอย้อนกลับ 5 วิ';

  @override
  String get shortcutVolumeUp => 'เพิ่มเสียง';

  @override
  String get shortcutVolumeDown => 'ลดเสียง';

  @override
  String get shortcutMute => 'ปิดเสียง';

  @override
  String get shortcutRepeat => 'โหมดเล่นซ้ำ';

  @override
  String get shortcutLikeCurrent => 'ถูกใจ / เลิกถูกใจเพลงนี้';

  @override
  String get shortcutDismissOverlay => 'ปิดหน้ากำลังเล่น / หน้าต่างย่อย';

  @override
  String get shortcutBack => 'ย้อนกลับ';

  @override
  String get shortcutForward => 'ไปข้างหน้า';

  @override
  String get shortcutSwitchTab => 'สลับแท็บแถบด้านข้าง';

  @override
  String get shortcutKeyRangeTo => 'ถึง';

  @override
  String get shortcutMediaKeysLabel => 'ปุ่มสื่อบนแป้นพิมพ์และปุ่มหูฟัง';

  @override
  String get shortcutTypingHintMac =>
      'ขณะพิมพ์ข้อความ จะใช้ได้เฉพาะ ⌘F และ Esc';

  @override
  String get shortcutTypingHintOther =>
      'ขณะพิมพ์ข้อความ จะใช้ได้เฉพาะ Ctrl+F และ Esc';

  @override
  String get menuBarSettings => 'การตั้งค่า…';

  @override
  String get menuBarView => 'มุมมอง';

  @override
  String get menuBarWindow => 'หน้าต่าง';

  @override
  String get swatchLilac => 'ม่วงไลแลค';

  @override
  String get swatchSky => 'ฟ้าสกาย';

  @override
  String get swatchMint => 'เขียวมินต์';

  @override
  String get swatchSun => 'เหลืองตะวัน';

  @override
  String get swatchRose => 'ชมพูกุหลาบ';

  @override
  String get swatchFlame => 'ส้มเปลวไฟ';

  @override
  String get settingsGeneral => 'ทั่วไป';

  @override
  String get settingsShortcuts => 'คีย์ลัด';

  @override
  String get settingsPlugins => 'ปลั๊กอิน';

  @override
  String get settingsAbout => 'เกี่ยวกับ';

  @override
  String get settingsAccount => '账号';

  @override
  String get settingsAppearance => 'หน้าตาแอป';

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
  String get settingsLyrics => 'เนื้อเพลง';

  @override
  String get settingsPlayback => 'การเล่น';

  @override
  String get settingsStorage => 'พื้นที่เก็บข้อมูล';

  @override
  String get settingsAccentColor => 'สีหลัก';

  @override
  String get settingsLanguage => 'ภาษา';

  @override
  String get settingsLibraryDefaultPage => 'หน้าเริ่มต้นของคลังเพลง';

  @override
  String get langSystem => 'ตามระบบ';

  @override
  String get settingsMiniLyric => 'แสดงเนื้อเพลงบนมินิเพลเยอร์ตลอดเวลา';

  @override
  String get settingsKeepRunning => 'ทำงานต่อในพื้นหลังเมื่อปิดหน้าต่าง';

  @override
  String get settingsTrackChangeNotification => 'แจ้งเตือนเมื่อเปลี่ยนเพลง';

  @override
  String get trayShowWindow => 'แสดงหน้าต่าง';

  @override
  String get trayQuit => 'ออก';

  @override
  String get settingsDynamicIsland => 'Dynamic Island';

  @override
  String get settingsDynamicIslandHint =>
      'แสดงเพลงที่กำลังเล่นรอบรอยบากด้านบนหน้าจอ ชี้เมาส์เพื่อขยายปุ่มควบคุม';

  @override
  String aboutDownloadVersion(Object version) {
    return 'ดาวน์โหลด $version';
  }

  @override
  String get aboutChecking => 'กำลังตรวจสอบ…';

  @override
  String get aboutCheckUpdate => 'ตรวจหาอัปเดต';

  @override
  String aboutVersionPort(Object version) {
    return 'Version $version (web/NAS port)';
  }

  @override
  String get aboutSourcePort =>
      'Source code (web port) · based on upstream YesPlayMusic';

  @override
  String get aboutAutoCheck => 'ตรวจหาอัปเดตอัตโนมัติ';

  @override
  String get aboutAnalytics => 'ส่งสถิติการใช้งานแบบไม่ระบุตัวตน';

  @override
  String get aboutSourceAndFeedback => 'ซอร์สโค้ดและแจ้งปัญหา';

  @override
  String aboutVersion(Object version) {
    return 'เวอร์ชัน $version';
  }

  @override
  String get aboutLogs => 'ไฟล์บันทึก (Log)';

  @override
  String get aboutLogsHint => 'แนบไฟล์นี้เมื่อแจ้งปัญหา';

  @override
  String get aboutOpenFolder => 'เปิดโฟลเดอร์';

  @override
  String get aboutOpen => 'เปิด';

  @override
  String updaterNewVersion(Object version) {
    return 'พบเวอร์ชันใหม่ $version';
  }

  @override
  String get updaterUpToDate => 'คุณใช้เวอร์ชันล่าสุดแล้ว';

  @override
  String get updaterCheckFailed => 'ตรวจหาอัปเดตไม่สำเร็จ';

  @override
  String storageClearTitle(Object size) {
    return 'ล้างแคช $size หรือไม่?';
  }

  @override
  String get storageClearMessage =>
      'แคช API เสียง และรูปภาพจะถูกล้างออก\nและโหลดใหม่เมื่อจำเป็น';

  @override
  String storageCleared(Object size) {
    return 'ล้างแคชแล้ว $size';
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
    return 'เสียง $size';
  }

  @override
  String storageImage(Object size) {
    return 'รูปภาพ $size';
  }

  @override
  String get storageClearing => 'กำลังล้าง…';

  @override
  String get storageClearCache => 'ล้างแคช';

  @override
  String get sourceMusicSource => 'แหล่งเพลง';

  @override
  String get sourceLocal => 'เพลงในเครื่อง';

  @override
  String get sourceLocalDesc => 'เล่นไฟล์เสียงที่เก็บอยู่ในคอมพิวเตอร์ของคุณ';

  @override
  String get sourceBuiltIn => 'ในตัว';

  @override
  String get sourceInUse => 'กำลังใช้งาน';

  @override
  String get sourceScanning => 'กำลังสแกน…';

  @override
  String get sourceNoFolders => 'ยังไม่ได้เพิ่มโฟลเดอร์';

  @override
  String sourceFolderAlbums(Object folders, Object albums) {
    return '$folders โฟลเดอร์, $albums อัลบั้ม';
  }

  @override
  String get sourceAddFolderEllipsis => 'เพิ่มโฟลเดอร์เพลง…';

  @override
  String get sourceAddFolder => 'เพิ่มโฟลเดอร์';

  @override
  String get sourceAddMusicFolder => 'เพิ่มโฟลเดอร์เพลง';

  @override
  String get sourceRescan => 'สแกนใหม่';

  @override
  String get sourceMusicFolders => 'โฟลเดอร์เพลง';

  @override
  String get sourceNoFoldersAdded => 'ยังไม่ได้เพิ่มโฟลเดอร์เพลง';

  @override
  String get sourceOpenInFileManager => 'เปิดในตัวจัดการไฟล์';

  @override
  String get sourceShowInFileManager => 'แสดงในตัวจัดการไฟล์';

  @override
  String get sourceStopScanningFolder => 'หยุดสแกนโฟลเดอร์นี้';

  @override
  String sourceSwitchedTo(Object name) {
    return 'สลับไปยัง \"$name\" แล้ว';
  }

  @override
  String get sourceFolderAlreadyScanned => 'โฟลเดอร์นี้อยู่ในรายการสแกนแล้ว';

  @override
  String get sourceNoMusicFound => 'ไม่พบไฟล์เพลง';

  @override
  String sourceScanningCount(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'กำลังสแกน… อ่านแล้ว $countString เพลง';
  }

  @override
  String sourceFoldersUnreadable(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ไม่สามารถอ่านได้ $countString โฟลเดอร์ ข้ามไปแล้ว';
  }

  @override
  String get sourceFolderUnreadable => 'ไม่สามารถอ่านได้ ข้ามไปแล้ว';

  @override
  String get sourceCancelScan => 'ยกเลิกการสแกน';

  @override
  String get sourceNotFound => 'ไม่พบแหล่งเพลงนี้';

  @override
  String pluginsLoadedToast(Object count) {
    return 'โหลดปลั๊กอินแล้ว $count รายการ';
  }

  @override
  String get pluginFind => 'ค้นหาปลั๊กอิน';

  @override
  String get pluginInstallTitle => 'ติดตั้งปลั๊กอิน';

  @override
  String get pluginTabInstalled => 'ติดตั้งแล้ว';

  @override
  String get pluginTabOfficial => 'ทางการ';

  @override
  String get pluginOpenDir => 'เปิดโฟลเดอร์ปลั๊กอิน';

  @override
  String get pluginThirdPartyHint =>
      'ปลั๊กอินภายนอกดูแลโดยผู้พัฒนาของแต่ละรายการ';

  @override
  String get pluginDevDocs => 'คู่มือพัฒนาปลั๊กอิน ›';

  @override
  String get pluginComingSoon => 'เร็วๆ นี้';

  @override
  String get pluginInstallFromLink => 'ติดตั้งจากลิงก์';

  @override
  String get pluginInstallFromLinkHint => 'คลัง GitHub, Release หรือไฟล์ .zip';

  @override
  String pluginUninstallTitle(Object name) {
    return 'ถอนการติดตั้ง \"$name\" หรือไม่?';
  }

  @override
  String get pluginUninstallMessage =>
      'การตั้งค่าและข้อมูลการเข้าสู่ระบบของปลั๊กอินจะถูกลบไปด้วย';

  @override
  String pluginUninstalled(Object name) {
    return 'ถอนการติดตั้ง \"$name\" แล้ว';
  }

  @override
  String pluginUpdateAvailable(Object version) {
    return 'มีอัปเดตเป็น $version';
  }

  @override
  String pluginNeedSetting(Object field) {
    return 'ต้องระบุ $field';
  }

  @override
  String pluginSignedInAs(Object name) {
    return 'เข้าสู่ระบบในชื่อ $name';
  }

  @override
  String pluginDisabledToast(Object name) {
    return 'ปิดใช้งาน \"$name\" แล้ว';
  }

  @override
  String pluginEnabledToast(Object name) {
    return 'เปิดใช้งาน \"$name\" แล้ว';
  }

  @override
  String get pluginHasUpdate => 'มีอัปเดต';

  @override
  String get pluginSignInAccount => 'เข้าสู่ระบบ';

  @override
  String get pluginSettingsEllipsis => 'ตั้งค่าปลั๊กอิน…';

  @override
  String get pluginDisable => 'ปิดใช้งานปลั๊กอิน';

  @override
  String get pluginReload => 'โหลดปลั๊กอินใหม่';

  @override
  String get pluginUninstallEllipsis => 'ถอนการติดตั้งปลั๊กอิน…';

  @override
  String get pluginDeleteEllipsis => 'ลบปลั๊กอิน…';

  @override
  String get pluginDisabledBadge => 'ปิดใช้งาน';

  @override
  String get pluginNotLoadedBadge => 'ไม่ได้โหลด';

  @override
  String get pluginNotLoadedStatus => 'โหลดปลั๊กอินไม่สำเร็จ';

  @override
  String get pluginEmptyTitle => 'ยังไม่ได้ติดตั้งปลั๊กอิน';

  @override
  String get pluginEmptyHint => 'รองรับลิงก์ GitHub';

  @override
  String get pluginSettingsTitle => 'ตั้งค่าปลั๊กอิน';

  @override
  String get pluginTestConnection => 'ทดสอบการเชื่อมต่อ';

  @override
  String get pluginTesting => 'กำลังทดสอบ…';

  @override
  String get pluginTestOk => 'เชื่อมต่อสำเร็จ';

  @override
  String get pluginSectionAccount => 'บัญชี';

  @override
  String get pluginSectionCapabilities => 'ความสามารถ';

  @override
  String get pluginSectionPermissions => 'สิทธิ์การเข้าถึง';

  @override
  String get pluginDisabledHint => 'ปลั๊กอินถูกปิดใช้งาน เปิดใช้เพื่อให้มีผล';

  @override
  String get pluginUninstallBtn => 'ถอนการติดตั้งปลั๊กอิน';

  @override
  String get pluginSignInSyncHint =>
      'เข้าสู่ระบบเพื่อซิงก์รายการโปรดและเพลย์ลิสต์';

  @override
  String get pluginGetIt => 'รับเลย ›';

  @override
  String pluginUpdatedToast(Object name) {
    return 'อัปเดต \"$name\" แล้ว';
  }

  @override
  String pluginInstalledToast(Object name) {
    return 'ติดตั้ง \"$name\" แล้ว';
  }

  @override
  String pluginInstallFailed(Object error) {
    return 'ติดตั้งไม่สำเร็จ: $error';
  }

  @override
  String get pluginInstallPrompt =>
      'วางลิงก์คลัง GitHub\nหรือลิงก์ดาวน์โหลดปลั๊กอิน';

  @override
  String get pluginInstallPlaceholder => 'github.com/owner/repo';

  @override
  String get pluginInstallSupportHint =>
      'รองรับคลัง GitHub, Release, plugin.json และลิงก์ .zip';

  @override
  String get pluginReading => 'กำลังอ่าน…';

  @override
  String get pluginNextStep => 'ถัดไป';

  @override
  String get pluginInstallFromLocal => 'ติดตั้งจากโฟลเดอร์ในเครื่อง…';

  @override
  String pluginPublishedAgo(Object ago) {
    return ', เผยแพร่เมื่อ $ago';
  }

  @override
  String get pluginLocalFolder => 'โฟลเดอร์ในเครื่อง';

  @override
  String get pluginLatestCode => 'โค้ดล่าสุด';

  @override
  String pluginInstalledVersion(Object version) {
    return 'ติดตั้งแล้ว $version';
  }

  @override
  String get pluginPermissionsNeeded => 'สิทธิ์ที่จำเป็น';

  @override
  String get pluginPermNoNetwork => 'ไม่เข้าถึงเครือข่าย';

  @override
  String get pluginPermNoNetworkDetail => 'ไม่เชื่อมต่อกับเว็บไซต์ใดๆ';

  @override
  String get pluginPermAnyWebsite => 'เว็บไซต์ใดก็ได้';

  @override
  String get pluginPermAnyWebsiteDetail => 'สามารถเชื่อมต่อกับเว็บไซต์ใดก็ได้';

  @override
  String get pluginPermAnyWebsiteFull => 'สามารถเข้าถึงเว็บไซต์ใดก็ได้';

  @override
  String get pluginPermNetwork => 'การเข้าถึงเครือข่าย';

  @override
  String get pluginPermSignInDetail =>
      'เปิดหน้าเข้าสู่ระบบและอ่านคุกกี้หลังเข้าสู่ระบบ';

  @override
  String get pluginPermProcess => 'เรียกใช้โปรแกรมในเครื่อง';

  @override
  String get pluginPermProcessBadge => 'ต้องอนุญาตแยกต่างหาก';

  @override
  String pluginPermProcessDetail(Object programs) {
    return '$programs ปิดไว้โดยค่าเริ่มต้น สามารถเปิดได้ในการตั้งค่าปลั๊กอิน';
  }

  @override
  String get pluginPermIpc => 'เชื่อมต่อกับแอปในเครื่อง';

  @override
  String pluginPermIpcDetail(Object names) {
    return 'สื่อสารกับแอปอื่นบนเครื่องนี้: $names';
  }

  @override
  String get pluginPermStorage => 'พื้นที่จัดเก็บในเครื่อง';

  @override
  String get pluginPermStorageDetail =>
      'บันทึกการตั้งค่า สถานะเข้าสู่ระบบ และแคช';

  @override
  String get pluginCapabilitiesProvided => 'ความสามารถที่มีให้';

  @override
  String get pluginNavIconHint => 'รายการที่มีไอคอนจะถูกเพิ่มในแถบด้านข้าง';

  @override
  String get pluginTrustHint =>
      'โปรดติดตั้งปลั๊กอินจากแหล่งที่เชื่อถือได้เท่านั้น';

  @override
  String get pluginInstalling => 'กำลังติดตั้ง…';

  @override
  String get pluginYourServer => 'เซิร์ฟเวอร์ที่คุณตั้งค่าไว้';

  @override
  String pluginCanAccessHosts(Object hosts) {
    return 'เข้าถึง $hosts';
  }

  @override
  String pluginCanAccessHostsMore(Object hosts, Object count) {
    return 'เข้าถึง $hosts รวมทั้งหมด $count รายการ';
  }

  @override
  String get pluginOnlyYourServer =>
      'เข้าถึงเฉพาะเซิร์ฟเวอร์ที่ตั้งค่าไว้เท่านั้น';

  @override
  String pluginAndYourServer(Object hosts) {
    return '$hosts และเซิร์ฟเวอร์ที่ตั้งค่าไว้';
  }

  @override
  String get pluginAnyProgram => 'โปรแกรมใดก็ได้ในเครื่อง';

  @override
  String get officialJellyfinDesc => 'เชื่อมต่อกับเซิร์ฟเวอร์ Jellyfin';

  @override
  String get officialPlexDesc => 'เชื่อมต่อกับ Plex Media Server';

  @override
  String get officialSubsonicDesc =>
      'เชื่อมต่อกับ Navidrome และเซิร์ฟเวอร์ Subsonic อื่นๆ';

  @override
  String get officialEmbyDesc => 'เชื่อมต่อกับเซิร์ฟเวอร์ Emby';

  @override
  String get officialLastfmDesc => 'บันทึกเพลงที่ฟังไปยัง Last.fm';

  @override
  String get officialListenbrainzDesc =>
      'ส่งข้อมูลการฟังไปยัง ListenBrainz หรือเซิร์ฟเวอร์ที่โฮสต์เอง';

  @override
  String get officialDiscordDesc => 'แสดงเพลงที่กำลังฟังบน Discord';

  @override
  String get officialWebdavDesc =>
      'เล่นเพลงจากเซิร์ฟเวอร์ WebDAV เช่น NAS, Nextcloud หรือ OpenList';

  @override
  String get capSuggest => 'คำแนะนำการค้นหา';

  @override
  String get capLyrics => 'เนื้อเพลง';

  @override
  String get capPlaylist => 'เพลย์ลิสต์';

  @override
  String get capEditPlaylist => 'แก้ไขเพลย์ลิสต์';

  @override
  String get capFavorites => 'รายการโปรด';

  @override
  String get capAlbum => 'อัลบั้ม';

  @override
  String get capArtist => 'ศิลปิน';

  @override
  String get capRadio => 'วิทยุ';

  @override
  String get capSimilar => 'เพลงคล้ายกัน';

  @override
  String get capHistory => 'ประวัติการฟัง';

  @override
  String get capScrobble => 'Scrobbling';

  @override
  String get capPlaybackStatus => 'สถานะการเล่น';

  @override
  String get capDislike => 'ไม่สนใจ';

  @override
  String get capTrackMenu => 'เมนูเพลง';

  @override
  String get mcpPortRangeError => 'หมายเลขพอร์ตต้องอยู่ระหว่าง 1024 ถึง 65535';

  @override
  String mcpPortUpdated(Object port) {
    return 'อัปเดตพอร์ตเป็น $port แล้ว';
  }

  @override
  String mcpCopiedLabel(Object label) {
    return 'คัดลอก $label แล้ว';
  }

  @override
  String mcpRunning(Object url) {
    return 'กำลังทำงาน · $url';
  }

  @override
  String get mcpStopped => 'หยุดทำงาน';

  @override
  String get mcpEnableLocal => 'เปิดใช้เซิร์ฟเวอร์ MCP ในเครื่อง';

  @override
  String get mcpEnableHint =>
      'รับการเชื่อมต่อเฉพาะ 127.0.0.1 เพื่อให้ไคลเอนต์ AI ภายนอกควบคุมการเล่นและค้นหา';

  @override
  String mcpSessions(Object count) {
    return '$count เซสชัน';
  }

  @override
  String get mcpListenPort => 'พอร์ต';

  @override
  String get mcpPortHint => 'ค่าเริ่มต้น 18888 (Streamable HTTP)';

  @override
  String get mcpLazyMode => 'โหมดโหลดตามต้องการของ MCP';

  @override
  String mcpLazyHintOn(Object core, Object lazy) {
    return 'เปิดเผยเริ่มต้น $core เครื่องมือหลัก + $lazy เครื่องมือเสริมเมื่อเรียกใช้';
  }

  @override
  String mcpLazyHintOff(Object total) {
    return 'เปิดเผยทั้งหมด $total เครื่องมือที่แหล่งเพลงปัจจุบันรองรับ';
  }

  @override
  String get mcpReadOnly => 'โหมดปลอดภัยแบบอ่านอย่างเดียว';

  @override
  String get mcpReadOnlyHint =>
      'บล็อกการแก้ไข เช่น แก้เพลย์ลิสต์ แสดงความคิดเห็น และกดถูกใจ';

  @override
  String get mcpAuthSection => 'การยืนยันตัวตน';

  @override
  String get mcpRequireToken => 'ต้องใช้ Bearer Token';

  @override
  String get mcpRequireTokenHint =>
      'ไคลเอนต์ต้องส่งส่วนหัว Authorization: Bearer <token>';

  @override
  String get mcpHttpConfigTitle => 'การตั้งค่าไคลเอนต์ (Streamable HTTP)';

  @override
  String get mcpHttpConfigDesc =>
      'สำหรับไคลเอนต์ HTTP MCP เช่น Antigravity, Cursor และ Claude:';

  @override
  String get mcpCopyHttpConfig => 'คัดลอกการตั้งค่า HTTP';

  @override
  String get mcpHttpConfigLabel => 'การตั้งค่า Streamable HTTP';

  @override
  String get mcpStdioConfigTitle => 'การตั้งค่าสะพาน Stdio (ปลุกอัตโนมัติ)';

  @override
  String get mcpStdioConfigDesc =>
      'สำหรับไคลเอนต์ที่รองรับเฉพาะ stdio จะเปิดแอปในพื้นหลังอัตโนมัติหากยังไม่ได้เปิด:';

  @override
  String get mcpCopyStdioConfig => 'คัดลอกการตั้งค่า Stdio';

  @override
  String get mcpStdioConfigLabel => 'การตั้งค่าสะพาน Stdio';

  @override
  String mcpPortStartFailed(Object port, Object error) {
    return 'เริ่มทำงานบนพอร์ต $port ไม่สำเร็จ: $error';
  }

  @override
  String get tabSongs => 'เพลง';

  @override
  String get tabAlbums => 'อัลบั้ม';

  @override
  String get tabPlaylists => 'เพลย์ลิสต์';

  @override
  String get tabArtists => 'ศิลปิน';

  @override
  String get tabArtistSearch => 'ศิลปิน';

  @override
  String get sortTitleAZ => 'ชื่อเพลง ก-ฮ / A-Z';

  @override
  String get sortReleaseDate => 'วันที่วางจำหน่าย';

  @override
  String get sortDefault => 'ค่าเริ่มต้น';

  @override
  String get sortAlbumAZ => 'อัลบั้ม A-Z';

  @override
  String get libraryEmptyTitle => 'คลังเพลงของคุณยังว่างอยู่';

  @override
  String get libraryAddSource => 'เพิ่มแหล่งเพลง';

  @override
  String get libraryNoAlbums => 'ยังไม่มีอัลบั้ม';

  @override
  String get libraryNoSongs => 'ยังไม่มีเพลง';

  @override
  String get libraryLiked => 'Liked Songs';

  @override
  String get libraryNoPlaylists => 'ยังไม่มีเพลย์ลิสต์';

  @override
  String get libraryNoArtists => 'ยังไม่มีศิลปิน';

  @override
  String get libraryEarlier => 'ก่อนหน้านี้';

  @override
  String get libraryCreatedByMe => 'สร้างโดยฉัน';

  @override
  String get libraryCollected => 'ที่บันทึกไว้';

  @override
  String countTracks(Object count) {
    return '$count เพลง';
  }

  @override
  String countSongs(Object count) {
    return '$count เพลง';
  }

  @override
  String countAlbums(Object count) {
    return '$count อัลบั้ม';
  }

  @override
  String countPlays(Object count) {
    return '$count ครั้ง';
  }

  @override
  String countComments(Object count) {
    return '$count ความคิดเห็น';
  }

  @override
  String durationHours(Object count) {
    return '$count ชม.';
  }

  @override
  String durationMinutes(Object count) {
    return '$count นาที';
  }

  @override
  String albumTracksDuration(Object tracks, Object minutes) {
    return '$tracks เพลง · $minutes นาที';
  }

  @override
  String get albumNotFound => 'ไม่พบอัลบั้มนี้';

  @override
  String get albumKindAlbum => 'อัลบั้ม';

  @override
  String get albumKindSingle => 'ซิงเกิล';

  @override
  String get albumKindCompilation => 'อัลบั้มรวมเพลง';

  @override
  String get albumTracksTitle => 'รายชื่อเพลง';

  @override
  String albumReleasedIn(Object year) {
    return 'วางจำหน่ายปี $year';
  }

  @override
  String albumReleasedOn(Object date) {
    return 'วางจำหน่าย $date';
  }

  @override
  String artistFollowed(Object name) {
    return 'ติดตาม $name แล้ว';
  }

  @override
  String get artistUnfollowed => 'เลิกติดตามแล้ว';

  @override
  String get artistFollowFailed => 'ติดตามไม่สำเร็จ โปรดลองใหม่ภายหลัง';

  @override
  String get artistUnfollowFailed => 'เลิกติดตามไม่สำเร็จ โปรดลองใหม่ภายหลัง';

  @override
  String get artistSimilar => 'ศิลปินที่คล้ายกัน';

  @override
  String artistHotTracksOf(Object name) {
    return 'เพลงยอดนิยมของ $name';
  }

  @override
  String get artistLatestRelease => 'ผลงานล่าสุด';

  @override
  String get artistHotTracks => 'เพลงยอดนิยม';

  @override
  String get artistSinglesAndEps => 'ซิงเกิลและ EP';

  @override
  String get playlistSearchPlaceholder => 'ค้นหาในเพลย์ลิสต์';

  @override
  String get playlistColTitle => 'ชื่อเพลง';

  @override
  String get playlistColAlbum => 'อัลบั้ม';

  @override
  String get playlistColAdded => 'วันที่เพิ่ม';

  @override
  String get playlistEmpty => 'ยังไม่มีเพลงในเพลย์ลิสต์นี้';

  @override
  String playlistNoMatch(Object query) {
    return 'ไม่พบ \"$query\"';
  }

  @override
  String playlistTagCount(Object tag, Object count) {
    return '\"$tag\" มี $count เพลง';
  }

  @override
  String get searchPlaceholder => 'ค้นหาเพลง อัลบั้ม ศิลปิน และเพลย์ลิสต์';

  @override
  String get searchUnsupported => 'ปลั๊กอินนี้ไม่รองรับการค้นหา';

  @override
  String get searchRecent => 'ค้นหาล่าสุด';

  @override
  String get searchRecentResults => 'ผลลัพธ์ล่าสุด';

  @override
  String get searchHot => 'ยอดนิยม';

  @override
  String get searchRemoveHistory => 'ลบออกจากประวัติ';

  @override
  String get searchNoSongs => 'ไม่พบเพลง';

  @override
  String get searchNoAlbums => 'ไม่พบอัลบั้ม';

  @override
  String get searchNoArtists => 'ไม่พบศิลปิน';

  @override
  String get searchNoPlaylists => 'ไม่พบเพลย์ลิสต์';

  @override
  String searchNoResults(Object query) {
    return 'ไม่พบผลลัพธ์สำหรับ \"$query\"';
  }

  @override
  String searchViewAllSongs(Object count) {
    return 'ดูเพลงทั้งหมด $count เพลง';
  }

  @override
  String searchViewAllAlbums(Object count) {
    return 'ดูอัลบั้มทั้งหมด $count อัลบั้ม';
  }

  @override
  String searchAllCount(Object count) {
    return 'ทั้งหมด $count';
  }

  @override
  String searchQueueName(Object query) {
    return 'ค้นหา \"$query\"';
  }

  @override
  String searchMcpQueueName(Object query) {
    return 'ค้นหา: $query';
  }

  @override
  String get commentSortHot => 'ยอดนิยม';

  @override
  String get commentSortLatest => 'ล่าสุด';

  @override
  String get commentWrite => 'เขียนความคิดเห็น';

  @override
  String get commentEmpty => 'ยังไม่มีความคิดเห็น';

  @override
  String get commentLoadFailed => 'โหลดความคิดเห็นไม่สำเร็จ';

  @override
  String get commentLikeFailed => 'กดถูกใจไม่สำเร็จ';

  @override
  String get commentAnonymous => 'ไม่ระบุชื่อ';

  @override
  String get commentReply => 'ตอบกลับ';

  @override
  String get commentPosted => 'โพสต์ความคิดเห็นแล้ว';

  @override
  String get commentReplyPosted => 'โพสต์การตอบกลับแล้ว';

  @override
  String get commentPostFailed => 'โพสต์ไม่สำเร็จ';

  @override
  String get commentWriteTo => 'แสดงความคิดเห็นถึง';

  @override
  String get commentPosting => 'กำลังโพสต์…';

  @override
  String get commentPost => 'โพสต์';

  @override
  String get commentPlaceholder => 'เขียนความคิดเห็น…';

  @override
  String commentReplyPlaceholder(Object name) {
    return 'ตอบกลับ $name…';
  }

  @override
  String get profileLocalUnsupported => 'เพลงในเครื่องไม่มีหน้าโปรไฟล์';

  @override
  String profileSourceUnsupported(Object name) {
    return '\"$name\" ไม่มีหน้าโปรไฟล์';
  }

  @override
  String profileSignInHint(Object name) {
    return 'เข้าสู่ระบบ \"$name\" เพื่อดูโปรไฟล์ของคุณ';
  }

  @override
  String get profileTopArtists => 'ศิลปินที่ฟังบ่อยที่สุด';

  @override
  String get profileMostPlayed => 'ฟังบ่อยที่สุด';

  @override
  String get profileMyPlaylists => 'เพลย์ลิสต์ของฉัน';

  @override
  String signOutConfirmTitle(Object name) {
    return 'ออกจากระบบ \"$name\" หรือไม่?';
  }

  @override
  String get signOutConfirmMessage =>
      'คลังเพลง เพลย์ลิสต์ และคำแนะนำจากแหล่งนี้จะถูกซ่อนไว้\nจนกว่าคุณจะเข้าสู่ระบบอีกครั้ง';

  @override
  String signInDialogTitle(Object name) {
    return 'เข้าสู่ระบบ $name';
  }

  @override
  String get signInQrFailed => 'สร้างคิวอาร์โค้ดไม่สำเร็จ';

  @override
  String get remoteNeedSignIn => 'ต้องเข้าสู่ระบบก่อน';

  @override
  String remoteErrorKind(Object kind) {
    return 'เกิดข้อผิดพลาด ($kind)';
  }

  @override
  String remotePluginMissing(Object id) {
    return 'ไม่ได้โหลดปลั๊กอิน $id คุณสามารถโหลดปลั๊กอินใหม่ได้ในการตั้งค่า';
  }

  @override
  String get remoteSwitchToLocalHint =>
      'คุณสามารถสลับกลับไปใช้เพลงในเครื่องได้ในการตั้งค่า';

  @override
  String get remoteNoDiscover => 'ปลั๊กอินนี้ไม่มีหน้าสำรวจ ลองใช้การค้นหาแทน';

  @override
  String get remoteNoHome => 'ปลั๊กอินนี้ไม่มีหน้าหลัก ลองใช้การค้นหาแทน';

  @override
  String get remoteNoContent => 'ยังไม่มีเนื้อหาที่นี่';

  @override
  String get remotePlayAlbumFailed =>
      'ไม่สามารถเล่นอัลบั้มนี้ได้ โปรดลองใหม่ภายหลัง';

  @override
  String get greetingLateNight => 'ดึกแล้ว';

  @override
  String get greetingMorning => 'สวัสดีตอนเช้า';

  @override
  String get greetingNoon => 'สวัสดีตอนเที่ยง';

  @override
  String get greetingAfternoon => 'สวัสดีตอนบ่าย';

  @override
  String get greetingEvening => 'สวัสดีตอนเย็น';

  @override
  String get localRecentlyAdded => 'เพิ่มล่าสุด';

  @override
  String get localEmptyHint => 'ยังไม่มีเพลง เพิ่มโฟลเดอร์เพลงได้ในการตั้งค่า';

  @override
  String get localArtistNotFound => 'ไม่พบศิลปินนี้';

  @override
  String get localFileMovedOrDeleted => 'ไฟล์ถูกย้ายหรือลบไปแล้ว';

  @override
  String get timeJustNow => 'เมื่อสักครู่';

  @override
  String timeMinutesAgo(Object count) {
    return '$count นาทีที่แล้ว';
  }

  @override
  String timeHoursAgo(Object count) {
    return '$count ชม. ที่แล้ว';
  }

  @override
  String timeDaysAgo(Object count) {
    return '$count วันที่แล้ว';
  }

  @override
  String timeMonthsAgo(Object count) {
    return '$count เดือนที่แล้ว';
  }

  @override
  String timeYearsAgo(Object count) {
    return '$count ปีที่แล้ว';
  }

  @override
  String get timeToday => 'วันนี้';

  @override
  String get timeYesterday => 'เมื่อวาน';

  @override
  String dateYear(Object year) {
    return '$year';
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
    return 'เข้าสู่ระบบแล้ว: $name';
  }

  @override
  String get toastPipBlocked =>
      'Could not open the mini window — allow pop-ups for this site and try again';

  @override
  String get toastNotSignedIn => 'ยังไม่ได้เข้าสู่ระบบ';

  @override
  String get toastSignOutFailed => 'ออกจากระบบไม่สำเร็จ';

  @override
  String get toastPlayAlbumFailed => 'ไม่สามารถเล่นอัลบั้มนี้ได้';

  @override
  String get toastPlayPlaylistFailed => 'ไม่สามารถเล่นเพลย์ลิสต์นี้ได้';

  @override
  String toastPlaybackError(Object error) {
    return 'ข้อผิดพลาดในการเล่น: $error';
  }

  @override
  String toastCannotPlayTrack(Object title) {
    return 'ไม่สามารถเล่น \"$title\" ได้';
  }

  @override
  String toastStationEmpty(Object name) {
    return 'ยังไม่มีเพลงใน $name';
  }

  @override
  String toastStationOpenFailed(Object name) {
    return 'ไม่สามารถเปิด $name ได้';
  }

  @override
  String toastAddedToPlaylist(Object name) {
    return 'เพิ่มไปยัง \"$name\" แล้ว';
  }

  @override
  String toastAddToPlaylistFailed(Object name) {
    return 'เพิ่มไปยัง \"$name\" ไม่สำเร็จ';
  }

  @override
  String toastPlaylistCreated(Object name) {
    return 'สร้างเพลย์ลิสต์ \"$name\" แล้ว';
  }

  @override
  String get toastCreatePlaylistFailed => 'สร้างเพลย์ลิสต์ไม่สำเร็จ';

  @override
  String get toastRemovedFromPlaylist => 'ลบออกจากเพลย์ลิสต์แล้ว';

  @override
  String get toastRemoveFromPlaylistFailed => 'ลบออกจากเพลย์ลิสต์ไม่สำเร็จ';

  @override
  String get toastNoSimilarFound => 'ไม่พบเพลงที่คล้ายกัน';

  @override
  String toastSimilarQueueName(Object title) {
    return 'เพลงคล้ายกับ \"$title\"';
  }

  @override
  String get toastFindSimilarFailed => 'ค้นหาเพลงที่คล้ายกันไม่สำเร็จ';

  @override
  String toastActionFailed(Object title) {
    return '\"$title\" ไม่สำเร็จ';
  }

  @override
  String get toastDisliked => 'เราจะแนะนำเพลงแนวนี้น้อยลง';

  @override
  String toastDislikeFailed(Object name) {
    return 'ไม่สามารถแจ้งไปยัง $name ได้';
  }

  @override
  String get toastLikeFailed => 'กดถูกใจเพลงนี้ไม่สำเร็จ';

  @override
  String get toastUnlikeFailed => 'เลิกถูกใจไม่สำเร็จ';

  @override
  String get toastSaveAlbumFailed => 'บันทึกอัลบั้มนี้ไม่สำเร็จ';

  @override
  String get toastUnsaveAlbumFailed => 'ลบอัลบั้มนี้ไม่สำเร็จ';

  @override
  String toastAlbumSaved(Object title) {
    return 'บันทึก \"$title\" แล้ว';
  }

  @override
  String get toastAlbumUnsaved => 'ลบออกจากคลังเพลงแล้ว';

  @override
  String get toastCoverFetched => '封面已更新';

  @override
  String get toastCoverNotFound => '未找到匹配封面';

  @override
  String get toastCoverPickNeeded => '请在服务端文件系统选择图片，然后通过 API 调用设置';

  @override
  String get toastSavePlaylistFailed => 'บันทึกเพลย์ลิสต์นี้ไม่สำเร็จ';

  @override
  String get toastUnsavePlaylistFailed => 'ลบเพลย์ลิสต์นี้ไม่สำเร็จ';

  @override
  String toastPlaylistSaved(Object title) {
    return 'บันทึก \"$title\" แล้ว';
  }

  @override
  String get toastPlaylistUnsaved => 'ลบออกจากคลังเพลงแล้ว';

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
    return 'id $id ถูกใช้งานแล้ว';
  }

  @override
  String pluginErrMinAppVersion(Object required, Object current) {
    return 'ต้องใช้ YesPlayMusic $required ขึ้นไป (ปัจจุบัน: $current)';
  }

  @override
  String get pluginErrEmptyLink => 'โปรดกรอกลิงก์';

  @override
  String get pluginErrInvalidLink => 'ไม่รู้จักลิงก์นี้';

  @override
  String pluginErrDownloadNetwork(Object error) {
    return 'ดาวน์โหลดไม่สำเร็จ โปรดตรวจสอบเครือข่าย: $error';
  }

  @override
  String pluginErrRepoNotFound(Object slug) {
    return 'ไม่พบคลัง GitHub $slug';
  }

  @override
  String pluginErrNoManifestInPath(Object path) {
    return 'ไม่พบ plugin.json ใน $path';
  }

  @override
  String get pluginErrNoManifestInLink => 'ไม่พบ plugin.json ในลิงก์นี้';

  @override
  String pluginErrMissingEntry(Object file) {
    return 'ปลั๊กอินขาดไฟล์เริ่มต้น $file';
  }

  @override
  String pluginErrNotFoundUrl(Object url) {
    return 'ไม่พบ: $url';
  }

  @override
  String get pluginErrGithubRateLimit =>
      'GitHub ปฏิเสธคำขอชั่วคราว (เกินขีดจำกัดคำขอ) โปรดลองใหม่ภายหลัง';

  @override
  String pluginErrDownloadHttp(Object code) {
    return 'ดาวน์โหลดไม่สำเร็จ: HTTP $code';
  }

  @override
  String get pluginErrNonPublicUrl =>
      'Link must not point to localhost, private networks or reserved addresses';

  @override
  String get pluginErrTooLarge => 'ปลั๊กอินมีขนาดใหญ่เกินไป (เกิน 50 MB)';

  @override
  String get pluginErrInvalidZip =>
      'ไฟล์ที่ดาวน์โหลดไม่ใช่ไฟล์ .zip ที่ถูกต้อง';

  @override
  String pluginErrManifestJson(Object error) {
    return 'plugin.json ไม่ใช่ JSON ที่ถูกต้อง: $error';
  }

  @override
  String get pluginErrManifestObject => 'plugin.json ต้องเป็นอ็อบเจกต์ JSON';

  @override
  String pluginErrManifestIdChars(Object id) {
    return 'id \"$id\" ใช้ได้เฉพาะตัวพิมพ์เล็ก ตัวเลข และ . _ - เท่านั้น';
  }

  @override
  String get pluginErrManifestIdLocal => 'id \"local\" ถูกสงวนไว้';

  @override
  String get pluginErrManifestNoName => 'ไม่มีฟิลด์ name';

  @override
  String pluginErrManifestMain(Object file) {
    return 'main \"$file\" ต้องเป็นไฟล์ .js ในโฟลเดอร์ปลั๊กอิน';
  }

  @override
  String pluginErrManifestIcon(Object file) {
    return 'icon \"$file\" ต้องเป็นไฟล์ png, jpg หรือ webp ในโฟลเดอร์ปลั๊กอิน';
  }

  @override
  String pluginErrStopped(Object name) {
    return '$name หยุดทำงานแล้ว';
  }

  @override
  String pluginErrNoManifestDir(Object dir) {
    return '$dir: ไม่พบ plugin.json';
  }

  @override
  String pluginErrMinVersionSimple(Object name, Object version) {
    return '$name ต้องใช้ YesPlayMusic $version ขึ้นไป';
  }

  @override
  String pluginErrProcessExited(Object name) {
    return '$name: โปรเซสของปลั๊กอินปิดตัวลงโดยไม่คาดคิด';
  }

  @override
  String pluginErrNotObject(Object name, Object op) {
    return '$name.$op ไม่ได้ส่งคืนอ็อบเจกต์';
  }

  @override
  String pluginErrNotArray(Object name, Object op) {
    return '$name.$op ไม่ได้ส่งคืนอาร์เรย์';
  }

  @override
  String pluginErrInvalidStreamUrl(Object name) {
    return '$name ส่งคืนลิงก์สตรีมที่ไม่ถูกต้อง';
  }

  @override
  String pluginErrDuplicateId(Object id) {
    return 'id ซ้ำกับปลั๊กอินอื่น: $id';
  }

  @override
  String pluginErrTimeoutDisabled(Object seconds) {
    return 'ปลั๊กอินไม่ตอบสนองภายใน $seconds วินาที จึงถูกปิดใช้งาน';
  }

  @override
  String get pluginErrOomDisabled =>
      'ปลั๊กอินใช้หน่วยความจำหมด จึงถูกปิดใช้งาน';

  @override
  String get pluginErrLoadTimeout => 'หมดเวลาการโหลด';

  @override
  String pluginErrOpTimeout(Object op, Object seconds) {
    return '$op หมดเวลา ($seconds วินาที)';
  }

  @override
  String get pluginErrClosed => 'ปลั๊กอินปิดอยู่';

  @override
  String sourceErrUnsupported(Object name, Object op) {
    return '$name ไม่รองรับ $op';
  }

  @override
  String sourceErrNotFound(Object source) {
    return 'ไม่พบแหล่งเพลง: $source';
  }

  @override
  String get actionReplace => 'แทนที่';

  @override
  String pluginIdConflict(Object name, Object source) {
    return 'ติดตั้ง \"$name\" จาก $source ไว้แล้ว ซึ่งเป็นคนละแหล่งแต่มี id เดียวกัน การแทนที่จะล้างการตั้งค่า การเข้าสู่ระบบ และสิทธิ์ที่เคยอนุญาตไว้';
  }

  @override
  String pluginIdConflictUnknown(Object name) {
    return 'ติดตั้ง \"$name\" ที่มี id เดียวกันไว้แล้ว แต่ไม่สามารถยืนยันได้ว่ามาจากแหล่งเดียวกัน การแทนที่จะล้างการตั้งค่า การเข้าสู่ระบบ และสิทธิ์ที่เคยอนุญาตไว้';
  }

  @override
  String get pluginCheckUpdate => 'ตรวจหาอัปเดต';

  @override
  String pluginUpToDate(Object name) {
    return '\"$name\" เป็นเวอร์ชันล่าสุดแล้ว';
  }

  @override
  String pluginUpdateFoundToast(Object name, Object version) {
    return 'อัปเดต \"$name\" เป็น $version ได้แล้ว';
  }

  @override
  String pluginUpdateCheckFailed(Object error) {
    return 'ตรวจหาอัปเดตไม่สำเร็จ: $error';
  }

  @override
  String get pluginSectionUpdates => 'การอัปเดต';

  @override
  String get pluginAutoUpdate => 'อัปเดตอัตโนมัติ';

  @override
  String get pluginAutoUpdateDetail =>
      'ติดตั้งเวอร์ชันใหม่ในพื้นหลัง เวอร์ชันที่ขอสิทธิ์เพิ่มจะยังคงต้องให้คุณยืนยัน';

  @override
  String get pluginAutoUpdateUnsupported =>
      'ใช้ได้เฉพาะปลั๊กอินที่ติดตั้งจาก GitHub หรือระบุคลัง GitHub ใน plugin.json';

  @override
  String pluginAutoUpdatedToast(Object name, Object version) {
    return 'อัปเดต \"$name\" เป็น $version แล้ว';
  }

  @override
  String get settingsReplayGain => 'ปรับระดับเสียงให้เท่ากัน';

  @override
  String get settingsReplayGainHint => 'ทำให้ทุกเพลงมีระดับความดังใกล้เคียงกัน';

  @override
  String get gainModeOff => 'ปิด';

  @override
  String get gainModeTrack => 'ตามเพลง';

  @override
  String get gainModeAlbum => 'ตามอัลบั้ม';

  @override
  String get gainModeSmart => 'อัจฉริยะ';

  @override
  String get gainModeOffInfo => 'เล่นเพลงตามระดับเสียงเดิมโดยไม่ปรับแต่ง';

  @override
  String get gainModeTrackInfo =>
      'ปรับความดังแต่ละเพลงให้ใกล้เคียงกัน เหมาะกับการสุ่มเล่นหรือเพลย์ลิสต์ที่รวมหลายอัลบั้ม';

  @override
  String get gainModeAlbumInfo =>
      'ปรับทั้งอัลบั้มพร้อมกันเพื่อคงความต่างของเสียงดัง-เบาระหว่างเพลง เหมาะกับการฟังเต็มอัลบั้ม';

  @override
  String get gainModeSmartInfo =>
      'ใช้โหมดตามอัลบั้มเมื่อเล่นอัลบั้มตามลำดับ และใช้ตามเพลงในกรณีอื่น (สุ่มเล่น เพลย์ลิสต์ วิทยุ)';

  @override
  String get gainModeNote =>
      'ต้องมีแท็ก ReplayGain ในไฟล์เพลงหรือข้อมูลความดังจากปลั๊กอิน เพลงที่ไม่มีจะไม่ถูกปรับ';

  @override
  String get settingsEqualizer => 'อีควอไลเซอร์';

  @override
  String get eqPresetFlat => 'ปกติ';

  @override
  String get eqPresetPop => 'ป็อป';

  @override
  String get eqPresetRock => 'ร็อก';

  @override
  String get eqPresetVocal => 'เสียงร้อง';

  @override
  String get eqPresetBassBoost => 'เพิ่มเบส';

  @override
  String get eqPresetTrebleBoost => 'เพิ่มเสียงแหลม';

  @override
  String get eqPresetClassical => 'คลาสสิก';

  @override
  String get eqPresetJazz => 'แจ๊ส';

  @override
  String get eqPresetElectronic => 'อิเล็กทรอนิกส์';

  @override
  String get eqPresetCustom => 'กำหนดเอง';

  @override
  String get sleepTimer => 'ตั้งเวลาปิดเพลง';

  @override
  String sleepMinutes(Object n) {
    return '$n นาที';
  }

  @override
  String get sleepCustom => 'กำหนดเอง…';

  @override
  String get sleepAfterTrack => 'จบเพลงนี้';

  @override
  String get sleepOff => 'ปิดตัวตั้งเวลา';

  @override
  String sleepLeft(Object time) {
    return 'เหลือ $time';
  }

  @override
  String get sleepCustomTitle => 'หยุดเล่นเพลงหลังจาก';

  @override
  String get sleepCustomPlaceholder => 'จำนวนนาที';

  @override
  String get sleepCustomAction => 'เริ่ม';

  @override
  String toastSleepIn(Object n) {
    return 'จะหยุดเล่นเพลงในอีก $n นาที';
  }

  @override
  String get toastSleepAfterTrack => 'จะหยุดเล่นเพลงหลังจบเพลงนี้';

  @override
  String get toastSleepOff => 'ปิดตัวตั้งเวลาปิดเพลงแล้ว';

  @override
  String get shortcutEnableGlobal => 'เปิดใช้คีย์ลัดส่วนกลาง';

  @override
  String get shortcutResetDefaults => 'คืนค่าเริ่มต้น';

  @override
  String get shortcutColumnAction => 'การทำงาน';

  @override
  String get shortcutScopeApp => 'ในแอป';

  @override
  String get shortcutScopeGlobal => 'ส่วนกลาง';

  @override
  String get shortcutUnset => 'ยังไม่ตั้งค่า';

  @override
  String get shortcutOpenSearch => 'เปิดการค้นหา';

  @override
  String get shortcutModifiers => 'ปุ่มร่วม';

  @override
  String get shortcutMainKey => 'ปุ่มหลัก';

  @override
  String get shortcutMoreKeys => 'ปุ่มเพิ่มเติม';

  @override
  String get shortcutCommonKeys => 'ปุ่มทั่วไป';

  @override
  String get shortcutClear => 'ล้าง';

  @override
  String get shortcutReplace => 'แทนที่';

  @override
  String shortcutConflictUsedBy(Object action) {
    return 'ถูกใช้โดย \"$action\"';
  }

  @override
  String storageCover(Object size) {
    return 'Artwork $size';
  }

  @override
  String get pluginAccountAdminOnly =>
      'Plugin accounts are managed by the NAS administrator.';

  @override
  String get syncConflictTitle => 'การซิงค์ขัดแย้งกัน';

  @override
  String get syncConflictNotice =>
      'อุปกรณ์อื่นแก้ไขเอกสารนี้แล้ว ฉบับร่างในเบราว์เซอร์ยังอยู่ ตรวจสอบได้ที่การตั้งค่า → ทั่วไป';

  @override
  String get syncKeepLocal => 'ใช้เวอร์ชันจากเบราว์เซอร์';

  @override
  String get pluginPermLocalLibrary => 'อ่านคลังเพลงบน NAS';

  @override
  String get pluginPermLocalLibraryInstall =>
      'ปิดไว้ตามค่าเริ่มต้น หลังติดตั้งให้อนุญาตในการตั้งค่าปลั๊กอิน';

  @override
  String get pluginPermLocalLibraryDetail =>
      'ให้ปลั๊กอินแสดงและเล่นเพลงที่ทำดัชนีไว้ โดยไม่อนุญาตให้เข้าถึงไฟล์หรือเทอร์มินัล';
}
