// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get navHome => 'Startseite';

  @override
  String get navDiscover => 'Entdecken';

  @override
  String get navLibrary => 'Mediathek';

  @override
  String get navSearch => 'Suche';

  @override
  String get navSearchPage => 'Suche';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get navProfile => 'Profil';

  @override
  String get actionPlay => 'Wiedergabe';

  @override
  String get actionPause => 'Pause';

  @override
  String get actionPlayAll => 'Alle wiedergeben';

  @override
  String get actionShuffle => 'Zufallswiedergabe';

  @override
  String get actionNext => 'Nächster Titel';

  @override
  String get actionPrev => 'Vorheriger Titel';

  @override
  String get actionLike => 'Gefällt mir';

  @override
  String get actionUnlike => 'Gefällt mir entfernen';

  @override
  String get actionSaveAlbum => 'Album speichern';

  @override
  String get actionSavePlaylist => 'Playlist speichern';

  @override
  String get actionUnsave => 'Aus Mediathek entfernen';

  @override
  String get actionFollow => 'Folgen';

  @override
  String get actionFollowing => 'Folge ich';

  @override
  String get actionMore => 'Mehr';

  @override
  String get actionBack => 'Zurück';

  @override
  String get actionClose => 'Schließen';

  @override
  String get windowMinimize => 'Minimieren';

  @override
  String get windowMaximize => 'Maximieren';

  @override
  String get windowRestore => 'Verkleinern';

  @override
  String get actionCancel => 'Abbrechen';

  @override
  String get actionConfirm => 'OK';

  @override
  String get actionClear => 'Leeren';

  @override
  String get actionClearShort => 'Leeren';

  @override
  String get actionRetry => 'Erneut versuchen';

  @override
  String get actionOpen => 'Öffnen';

  @override
  String get actionSave => 'Speichern';

  @override
  String get actionSaving => 'Speichern…';

  @override
  String get actionDone => 'Fertig';

  @override
  String get actionApply => 'Anwenden';

  @override
  String get actionCopy => 'Kopieren';

  @override
  String get actionReset => 'Zurücksetzen';

  @override
  String get actionAdd => 'Hinzufügen';

  @override
  String get actionSelect => 'Auswählen';

  @override
  String get actionAll => 'Alle';

  @override
  String get actionCollapse => 'Einklappen';

  @override
  String get actionExpandAllCategories => 'Alle Kategorien';

  @override
  String get actionPrevPage => 'Vorherige Seite';

  @override
  String get actionNextPage => 'Nächste Seite';

  @override
  String get actionViewFullText => 'Mehr anzeigen';

  @override
  String get actionShow => 'Anzeigen';

  @override
  String get actionHide => 'Ausblenden';

  @override
  String get actionReload => 'Neu laden';

  @override
  String get actionInstall => 'Installieren';

  @override
  String get actionUpdate => 'Aktualisieren';

  @override
  String get actionUninstall => 'Deinstallieren';

  @override
  String get actionEnable => 'Aktivieren';

  @override
  String get actionSignIn => 'Anmelden';

  @override
  String get actionSignOut => 'Abmelden';

  @override
  String get actionManageSources => 'Quellen verwalten';

  @override
  String get actionManagePlugins => 'Plugins verwalten';

  @override
  String get actionGoSearch => 'Zur Suche';

  @override
  String get actionLoadMore => 'Mehr laden';

  @override
  String get stateLoading => 'Wird geladen…';

  @override
  String get stateLoadingShort => 'Laden…';

  @override
  String get stateLoadFailed => 'Laden fehlgeschlagen';

  @override
  String get stateCouldNotLoad => 'Konnte nicht geladen werden';

  @override
  String get stateSigningIn => 'Anmeldung…';

  @override
  String get stateSigningInShort => 'Anmelden…';

  @override
  String get stateSignedIn => 'Angemeldet';

  @override
  String get stateNotSignedIn => 'Nicht angemeldet';

  @override
  String get stateNone => 'Keine';

  @override
  String get statePleaseSelect => 'Auswählen';

  @override
  String get stateCopied => 'Kopiert';

  @override
  String get stateSaved => 'Gespeichert';

  @override
  String stateSaveFailed(Object error) {
    return 'Speichern fehlgeschlagen: $error';
  }

  @override
  String get miniShuffleOn => 'Zufallswiedergabe: Ein';

  @override
  String get miniRepeatOn => 'Alle wiederholen';

  @override
  String get miniRepeatOne => 'Einzeln wiederholen';

  @override
  String get miniRepeatOff => 'Wiederholen aus';

  @override
  String get miniPip => 'Mini-Player-Fenster';

  @override
  String get miniPipClose => 'Mini-Player-Fenster schließen';

  @override
  String get miniQueue => 'Warteschlange';

  @override
  String get miniOpenNowPlaying => 'Aktuelle Wiedergabe öffnen';

  @override
  String get miniMute => 'Stummschalten';

  @override
  String get npTitle => 'Aktuelle Wiedergabe';

  @override
  String get npComments => 'Kommentare';

  @override
  String get npSimilar => 'Ähnliche Titel';

  @override
  String npSimilarTo(Object title) {
    return 'Ähnlich wie $title';
  }

  @override
  String get npNoSimilar => 'Keine ähnlichen Titel gefunden';

  @override
  String get npUpNext => 'Als Nächstes';

  @override
  String get npQueueEmpty => 'Keine weiteren Titel in der Warteschlange';

  @override
  String get npFromPrefix => 'Aus ';

  @override
  String get npViewAlbum => 'Zum Album';

  @override
  String get npViewArtist => 'Zum Künstler';

  @override
  String get menuPlayNext => 'Als Nächstes wiedergeben';

  @override
  String get menuAddedNext => 'Wird als Nächstes gespielt';

  @override
  String get menuAddToQueue => 'Zur Warteschlange hinzufügen';

  @override
  String get menuAddedToQueue => 'Zur Warteschlange hinzugefügt';

  @override
  String get menuAddToPlaylist => 'Zur Playlist hinzufügen';

  @override
  String get menuCreatePlaylist => 'Neue Playlist';

  @override
  String get menuPlaylistNamePlaceholder => 'Name der Playlist';

  @override
  String get menuCreateAndAdd => 'Erstellen & hinzufügen';

  @override
  String get menuPlaySimilar => 'Ähnliche Titel abspielen';

  @override
  String get menuDislike => 'Gefällt mir nicht';

  @override
  String get menuRemoveFromPlaylist => 'Aus Playlist entfernen';

  @override
  String get shortcutGroupPlayback => 'Wiedergabe';

  @override
  String get shortcutGroupUi => 'Oberfläche';

  @override
  String get shortcutGroupMediaKeys => 'Medientasten';

  @override
  String get shortcutPlayPause => 'Wiedergabe / Pause';

  @override
  String get shortcutSpaceKey => 'Leertaste';

  @override
  String get shortcutSeekForward => '5 Sek. vorwärts';

  @override
  String get shortcutSeekBackward => '5 Sek. rückwärts';

  @override
  String get shortcutVolumeUp => 'Lauter';

  @override
  String get shortcutVolumeDown => 'Leiser';

  @override
  String get shortcutMute => 'Stumm';

  @override
  String get shortcutRepeat => 'Wiederholungsmodus';

  @override
  String get shortcutLikeCurrent => 'Aktuellen Titel liken';

  @override
  String get shortcutDismissOverlay => 'Wiedergabe / Dialog schließen';

  @override
  String get shortcutBack => 'Zurück';

  @override
  String get shortcutForward => 'Vorwärts';

  @override
  String get shortcutSwitchTab => 'Seitenleiste wechseln';

  @override
  String get shortcutKeyRangeTo => 'bis';

  @override
  String get shortcutMediaKeysLabel =>
      'Tastatur-Medientasten & Kopfhörertasten';

  @override
  String get shortcutTypingHintMac => 'Beim Tippen sind nur ⌘F und Esc aktiv';

  @override
  String get shortcutTypingHintOther =>
      'Beim Tippen sind nur Ctrl+F und Esc aktiv';

  @override
  String get menuBarSettings => 'Einstellungen…';

  @override
  String get menuBarView => 'Darstellung';

  @override
  String get menuBarWindow => 'Fenster';

  @override
  String get swatchLilac => 'Flieder';

  @override
  String get swatchSky => 'Himmel';

  @override
  String get swatchMint => 'Minze';

  @override
  String get swatchSun => 'Sonne';

  @override
  String get swatchRose => 'Rose';

  @override
  String get swatchFlame => 'Flamme';

  @override
  String get settingsGeneral => 'Allgemein';

  @override
  String get settingsShortcuts => 'Kurzbefehle';

  @override
  String get settingsPlugins => 'Plugins';

  @override
  String get settingsAbout => 'Über';

  @override
  String get settingsAccount => '账号';

  @override
  String get settingsAppearance => 'Erscheinungsbild';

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
  String get settingsLyrics => 'Songtexte';

  @override
  String get settingsPlayback => 'Wiedergabe';

  @override
  String get settingsStorage => 'Speicher';

  @override
  String get settingsAccentColor => 'Akzentfarbe';

  @override
  String get settingsLanguage => 'Sprache';

  @override
  String get settingsLibraryDefaultPage => 'Standard-Mediathekseite';

  @override
  String get langSystem => 'Systemsprache';

  @override
  String get settingsMiniLyric => 'Songtext im Mini-Player immer anzeigen';

  @override
  String get settingsKeepRunning =>
      'Nach dem Schließen im Hintergrund weiterlaufen';

  @override
  String get settingsTrackChangeNotification =>
      'Bei Titelwechsel benachrichtigen';

  @override
  String get trayShowWindow => 'Fenster anzeigen';

  @override
  String get trayQuit => 'Beenden';

  @override
  String get settingsDynamicIsland => 'Dynamic Island';

  @override
  String get settingsDynamicIslandHint =>
      'Zeigt die aktuelle Wiedergabe an der Notch oben am Bildschirm; zum Aufklappen mit der Maus darüberfahren';

  @override
  String aboutDownloadVersion(Object version) {
    return '$version herunterladen';
  }

  @override
  String get aboutChecking => 'Wird geprüft…';

  @override
  String get aboutCheckUpdate => 'Nach Updates suchen';

  @override
  String aboutVersionPort(Object version) {
    return 'Version $version (Web-/NAS-Port)';
  }

  @override
  String get aboutSourcePort =>
      'Quellcode (Web-Port) · basiert auf YesPlayMusic';

  @override
  String get aboutAutoCheck => 'Automatisch nach Updates suchen';

  @override
  String get aboutAnalytics => 'Anonyme Nutzungsstatistik senden';

  @override
  String get aboutSourceAndFeedback => 'Quellcode & Feedback';

  @override
  String aboutVersion(Object version) {
    return 'Version $version';
  }

  @override
  String get aboutLogs => 'Protokolldateien';

  @override
  String get aboutLogsHint => 'Bei Fehlerberichten anhängen';

  @override
  String get aboutOpenFolder => 'Ordner öffnen';

  @override
  String get aboutOpen => 'Öffnen';

  @override
  String updaterNewVersion(Object version) {
    return 'Neue Version $version verfügbar';
  }

  @override
  String get updaterUpToDate => 'Auf dem neuesten Stand';

  @override
  String get updaterCheckFailed => 'Update-Prüfung fehlgeschlagen';

  @override
  String storageClearTitle(Object size) {
    return '$size Cache leeren?';
  }

  @override
  String get storageClearMessage =>
      'Alle Caches werden geleert\nund bei Bedarf neu geladen.';

  @override
  String storageCleared(Object size) {
    return '$size Cache geleert';
  }

  @override
  String storageDiskTotal(Object total) {
    return '/ $total gesamt';
  }

  @override
  String storageFree(Object free) {
    return '$free frei';
  }

  @override
  String storageOther(Object size) {
    return 'Andere $size';
  }

  @override
  String storageLibrary(Object count, Object size) {
    return 'Bibliothek $count Titel · $size';
  }

  @override
  String storageAudio(Object size) {
    return 'Audio $size';
  }

  @override
  String storageImage(Object size) {
    return 'Bilder $size';
  }

  @override
  String get storageClearing => 'Wird geleert…';

  @override
  String get storageClearCache => 'Cache leeren';

  @override
  String get sourceMusicSource => 'Musikquelle';

  @override
  String get sourceLocal => 'Lokale Musik';

  @override
  String get sourceLocalDesc => 'Audiodateien auf diesem Computer abspielen';

  @override
  String get sourceBuiltIn => 'Integriert';

  @override
  String get sourceInUse => 'Aktiv';

  @override
  String get sourceScanning => 'Wird gescannt…';

  @override
  String get sourceNoFolders => 'Keine Ordner hinzugefügt';

  @override
  String sourceFolderAlbums(Object folders, Object albums) {
    return '$folders Ordner, $albums Alben';
  }

  @override
  String get sourceAddFolderEllipsis => 'Musikordner hinzufügen…';

  @override
  String get sourceAddFolder => 'Ordner hinzufügen';

  @override
  String get sourceAddMusicFolder => 'Musikordner hinzufügen';

  @override
  String get sourceRescan => 'Neu scannen';

  @override
  String get sourceMusicFolders => 'Musikordner';

  @override
  String get sourceNoFoldersAdded => 'Noch keine Musikordner hinzugefügt';

  @override
  String get sourceOpenInFileManager => 'Im Dateimanager öffnen';

  @override
  String get sourceShowInFileManager => 'Im Dateimanager anzeigen';

  @override
  String get sourceStopScanningFolder => 'Diesen Ordner nicht mehr scannen';

  @override
  String sourceSwitchedTo(Object name) {
    return 'Gewechselt zu „$name“';
  }

  @override
  String get sourceFolderAlreadyScanned =>
      'Dieser Ordner wird bereits gescannt';

  @override
  String get sourceNoMusicFound => 'Keine Musik gefunden';

  @override
  String sourceScanningCount(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Titel',
      one: '1 Titel',
    );
    return 'Wird gescannt… $_temp0';
  }

  @override
  String sourceFoldersUnreadable(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString Ordner konnten nicht gelesen werden und wurden übersprungen',
      one: '1 Ordner konnte nicht gelesen werden und wurde übersprungen',
    );
    return '$_temp0';
  }

  @override
  String get sourceFolderUnreadable => 'Nicht lesbar, übersprungen';

  @override
  String get sourceCancelScan => 'Scan abbrechen';

  @override
  String get sourceNotFound => 'Musikquelle nicht gefunden';

  @override
  String pluginsLoadedToast(Object count) {
    return '$count Plugins geladen';
  }

  @override
  String get pluginFind => 'Plugins suchen';

  @override
  String get pluginInstallTitle => 'Plugin installieren';

  @override
  String get pluginTabInstalled => 'Installiert';

  @override
  String get pluginTabOfficial => 'Offiziell';

  @override
  String get pluginOpenDir => 'Plugin-Ordner öffnen';

  @override
  String get pluginThirdPartyHint =>
      'Drittanbieter-Plugins werden von ihren jeweiligen Autoren gepflegt';

  @override
  String get pluginDevDocs => 'Plugin-Dokumentation ›';

  @override
  String get pluginComingSoon => 'Demnächst';

  @override
  String get pluginInstallFromLink => 'Über Link installieren';

  @override
  String get pluginInstallFromLinkHint =>
      'GitHub-Repository, Release oder .zip';

  @override
  String pluginUninstallTitle(Object name) {
    return '„$name“ deinstallieren?';
  }

  @override
  String get pluginUninstallMessage =>
      'Einstellungen und Anmeldedaten des Plugins werden gelöscht';

  @override
  String pluginUninstalled(Object name) {
    return '„$name“ deinstalliert';
  }

  @override
  String pluginUpdateAvailable(Object version) {
    return 'Update auf $version verfügbar';
  }

  @override
  String pluginNeedSetting(Object field) {
    return '$field erforderlich';
  }

  @override
  String pluginSignedInAs(Object name) {
    return 'Angemeldet als $name';
  }

  @override
  String pluginDisabledToast(Object name) {
    return '„$name“ deaktiviert';
  }

  @override
  String pluginEnabledToast(Object name) {
    return '„$name“ aktiviert';
  }

  @override
  String get pluginHasUpdate => 'Update';

  @override
  String get pluginSignInAccount => 'Anmelden';

  @override
  String get pluginSettingsEllipsis => 'Plugin-Einstellungen…';

  @override
  String get pluginDisable => 'Plugin deaktivieren';

  @override
  String get pluginReload => 'Plugins neu laden';

  @override
  String get pluginUninstallEllipsis => 'Plugin deinstallieren…';

  @override
  String get pluginDeleteEllipsis => 'Plugin löschen…';

  @override
  String get pluginDisabledBadge => 'Deaktiviert';

  @override
  String get pluginNotLoadedBadge => 'Nicht geladen';

  @override
  String get pluginNotLoadedStatus => 'Plugin konnte nicht geladen werden';

  @override
  String get pluginEmptyTitle => 'Keine Plugins installiert';

  @override
  String get pluginEmptyHint => 'GitHub-Links unterstützt';

  @override
  String get pluginSettingsTitle => 'Plugin-Einstellungen';

  @override
  String get pluginTestConnection => 'Verbindung testen';

  @override
  String get pluginTesting => 'Wird getestet …';

  @override
  String get pluginTestOk => 'Verbunden';

  @override
  String get pluginSectionAccount => 'Konto';

  @override
  String get pluginSectionCapabilities => 'Funktionen';

  @override
  String get pluginSectionPermissions => 'Berechtigungen';

  @override
  String get pluginDisabledHint =>
      'Plugin ist deaktiviert. Zum Anwenden aktivieren';

  @override
  String get pluginUninstallBtn => 'Plugin deinstallieren';

  @override
  String get pluginSignInSyncHint =>
      'Anmelden, um Favoriten und Playlists zu synchronisieren';

  @override
  String get pluginGetIt => 'Holen ›';

  @override
  String pluginUpdatedToast(Object name) {
    return '„$name“ aktualisiert';
  }

  @override
  String pluginInstalledToast(Object name) {
    return '„$name“ installiert';
  }

  @override
  String pluginInstallFailed(Object error) {
    return 'Installation fehlgeschlagen: $error';
  }

  @override
  String get pluginInstallPrompt =>
      'GitHub-Repository-URL oder\nPlugin-Download-Link einfügen';

  @override
  String get pluginInstallPlaceholder => 'github.com/besitzer/repo';

  @override
  String get pluginInstallSupportHint =>
      'Unterstützt GitHub-Repos, Releases, plugin.json und .zip-Links';

  @override
  String get pluginReading => 'Wird gelesen…';

  @override
  String get pluginNextStep => 'Weiter';

  @override
  String get pluginInstallFromLocal =>
      'Aus Ordner auf dem Server installieren…';

  @override
  String pluginPublishedAgo(Object ago) {
    return ', veröffentlicht $ago';
  }

  @override
  String get pluginLocalFolder => 'Lokaler Ordner';

  @override
  String get pluginLatestCode => 'Neuester Code';

  @override
  String pluginInstalledVersion(Object version) {
    return 'Installiert $version';
  }

  @override
  String get pluginPermissionsNeeded => 'Erforderliche Berechtigungen';

  @override
  String get pluginPermNoNetwork => 'Kein Netzwerkzugriff';

  @override
  String get pluginPermNoNetworkDetail =>
      'Stellt keine Verbindung zu Websites her';

  @override
  String get pluginPermAnyWebsite => 'Beliebige Websites';

  @override
  String get pluginPermAnyWebsiteDetail =>
      'Kann sich mit beliebigen Websites verbinden';

  @override
  String get pluginPermAnyWebsiteFull =>
      'Kann auf beliebige Websites zugreifen';

  @override
  String get pluginPermNetwork => 'Netzwerkzugriff';

  @override
  String get pluginPermSignInDetail =>
      'Öffnet eine Anmeldeseite und liest Cookies nach der Anmeldung';

  @override
  String get pluginPermProcess => 'Lokale Programme ausführen';

  @override
  String get pluginPermProcessBadge => 'Erlaubnis erforderlich';

  @override
  String pluginPermProcessDetail(Object programs) {
    return '$programs. Standardmäßig aus; in Plugin-Einstellungen aktivierbar';
  }

  @override
  String get pluginPermIpc => 'Mit lokalen Apps verbinden';

  @override
  String pluginPermIpcDetail(Object names) {
    return 'Kommuniziert mit anderen Apps auf diesem Computer: $names';
  }

  @override
  String get pluginPermStorage => 'Daten speichern';

  @override
  String get pluginPermStorageDetail =>
      'Speichert Einstellungen, Anmeldestatus und Cache';

  @override
  String get pluginCapabilitiesProvided => 'Bereitgestellte Funktionen';

  @override
  String get pluginNavIconHint =>
      'Einträge mit Symbol erscheinen in der Seitenleiste';

  @override
  String get pluginTrustHint =>
      'Installieren Sie nur Plugins aus vertrauenswürdigen Quellen';

  @override
  String get pluginInstalling => 'Wird installiert…';

  @override
  String get pluginYourServer => 'Ihr konfigurierter Server';

  @override
  String pluginCanAccessHosts(Object hosts) {
    return 'Zugriff auf $hosts';
  }

  @override
  String pluginCanAccessHostsMore(Object hosts, Object count) {
    return 'Zugriff auf $hosts (insgesamt $count)';
  }

  @override
  String get pluginOnlyYourServer =>
      'Greift nur auf den in den Einstellungen angegebenen Server zu';

  @override
  String pluginAndYourServer(Object hosts) {
    return '$hosts sowie der in den Einstellungen angegebene Server';
  }

  @override
  String get pluginAnyProgram => 'Beliebiges lokales Programm';

  @override
  String get officialJellyfinDesc => 'Mit einem Jellyfin-Server verbinden';

  @override
  String get officialPlexDesc => 'Mit Plex Media Server verbinden';

  @override
  String get officialSubsonicDesc =>
      'Mit Navidrome und anderen Subsonic-Servern verbinden';

  @override
  String get officialEmbyDesc => 'Mit einem Emby-Server verbinden';

  @override
  String get officialLastfmDesc => 'Gehörte Titel bei Last.fm scrobbeln';

  @override
  String get officialListenbrainzDesc =>
      'Bei ListenBrainz oder eigenem Server scrobbeln';

  @override
  String get officialDiscordDesc => 'Zeigt auf Discord, was du hörst';

  @override
  String get officialWebdavDesc =>
      'Musik von WebDAV-Servern wie NAS, Nextcloud oder OpenList abspielen';

  @override
  String get capSuggest => 'Vorschläge';

  @override
  String get capLyrics => 'Songtexte';

  @override
  String get capPlaylist => 'Playlists';

  @override
  String get capEditPlaylist => 'Playlists bearbeiten';

  @override
  String get capFavorites => 'Favoriten';

  @override
  String get capAlbum => 'Alben';

  @override
  String get capArtist => 'Künstler';

  @override
  String get capRadio => 'Radio';

  @override
  String get capSimilar => 'Ähnliche';

  @override
  String get capHistory => 'Verlauf';

  @override
  String get capScrobble => 'Scrobbeln';

  @override
  String get capPlaybackStatus => 'Wiedergabestatus';

  @override
  String get capDislike => 'Kein Interesse';

  @override
  String get capTrackMenu => 'Titelmenü';

  @override
  String get mcpPortRangeError => 'Port muss zwischen 1024 und 65535 liegen';

  @override
  String mcpPortUpdated(Object port) {
    return 'Port auf $port aktualisiert';
  }

  @override
  String mcpCopiedLabel(Object label) {
    return '$label kopiert';
  }

  @override
  String mcpRunning(Object url) {
    return 'Läuft · $url';
  }

  @override
  String get mcpStopped => 'Gestoppt';

  @override
  String get mcpEnableLocal => 'Lokalen MCP-Server aktivieren';

  @override
  String get mcpEnableHint =>
      'Lauscht nur auf 127.0.0.1 für externe KI-Clients zur Steuerung';

  @override
  String mcpSessions(Object count) {
    return '$count Sitzungen';
  }

  @override
  String get mcpListenPort => 'Port';

  @override
  String get mcpPortHint => 'Standard 18888 (Streamable HTTP)';

  @override
  String get mcpLazyMode => 'MCP Lazy-Loading-Modus';

  @override
  String mcpLazyHintOn(Object core, Object lazy) {
    return 'Zeigt anfangs $core Kern-Tools + $lazy erweiterte Tools bei Bedarf';
  }

  @override
  String mcpLazyHintOff(Object total) {
    return 'Zeigt alle $total von der aktuellen Quelle unterstützten Tools';
  }

  @override
  String get mcpReadOnly => 'Schreibgeschützter Modus';

  @override
  String get mcpReadOnlyHint =>
      'Blockiert Schreibaktionen wie Playlist-Änderungen, Kommentare und Likes';

  @override
  String get mcpAuthSection => 'Authentifizierung';

  @override
  String get mcpRequireToken => 'Bearer Token erforderlich';

  @override
  String get mcpRequireTokenHint =>
      'Clients müssen den Header Authorization: Bearer <token> senden';

  @override
  String get mcpHttpConfigTitle => 'Client-Konfiguration (Streamable HTTP)';

  @override
  String get mcpHttpConfigDesc =>
      'Für HTTP-MCP-Clients wie Antigravity, Cursor und Claude:';

  @override
  String get mcpCopyHttpConfig => 'HTTP-Konfig kopieren';

  @override
  String get mcpHttpConfigLabel => 'Streamable-HTTP-Konfiguration';

  @override
  String get mcpStdioConfigTitle => 'Stdio-Bridge-Konfiguration (Auto-Wake)';

  @override
  String get mcpStdioConfigDesc =>
      'Für reine stdio-Clients; startet die App bei Anfragen automatisch im Hintergrund:';

  @override
  String get mcpCopyStdioConfig => 'Stdio-Bridge-Konfig kopieren';

  @override
  String get mcpStdioConfigLabel => 'Stdio-Bridge-Konfiguration';

  @override
  String mcpPortStartFailed(Object port, Object error) {
    return 'Start auf Port $port fehlgeschlagen: $error';
  }

  @override
  String get tabSongs => 'Titel';

  @override
  String get tabAlbums => 'Alben';

  @override
  String get tabPlaylists => 'Playlists';

  @override
  String get tabArtists => 'Künstler';

  @override
  String get tabArtistSearch => 'Künstler';

  @override
  String get sortTitleAZ => 'Titel A-Z';

  @override
  String get sortReleaseDate => 'Erscheinungsdatum';

  @override
  String get sortDefault => 'Standard';

  @override
  String get sortAlbumAZ => 'Album A-Z';

  @override
  String get libraryEmptyTitle => 'Ihre Mediathek ist leer';

  @override
  String get libraryAddSource => 'Musikquelle hinzufügen';

  @override
  String get libraryNoAlbums => 'Noch keine Alben';

  @override
  String get libraryNoSongs => 'Noch keine Titel';

  @override
  String get libraryLiked => 'Lieblingssongs';

  @override
  String get libraryNoPlaylists => 'Noch keine Playlists';

  @override
  String get libraryNoArtists => 'Noch keine Künstler';

  @override
  String get libraryEarlier => 'Älter';

  @override
  String get libraryCreatedByMe => 'Von mir erstellt';

  @override
  String get libraryCollected => 'Gespeichert';

  @override
  String countTracks(Object count) {
    return '$count Titel';
  }

  @override
  String countSongs(Object count) {
    return '$count Titel';
  }

  @override
  String countAlbums(Object count) {
    return '$count Alben';
  }

  @override
  String countPlays(Object count) {
    return '$count× gespielt';
  }

  @override
  String countComments(Object count) {
    return '$count Kommentare';
  }

  @override
  String durationHours(Object count) {
    return '$count Std.';
  }

  @override
  String durationMinutes(Object count) {
    return '$count Min.';
  }

  @override
  String albumTracksDuration(Object tracks, Object minutes) {
    return '$tracks Titel · $minutes Min.';
  }

  @override
  String get albumNotFound => 'Album nicht gefunden';

  @override
  String get albumKindAlbum => 'Album';

  @override
  String get albumKindSingle => 'Single';

  @override
  String get albumKindCompilation => 'Kompilation';

  @override
  String get albumTracksTitle => 'Titel';

  @override
  String albumReleasedIn(Object year) {
    return 'Veröffentlicht $year';
  }

  @override
  String albumReleasedOn(Object date) {
    return 'Veröffentlicht am $date';
  }

  @override
  String artistFollowed(Object name) {
    return 'Sie folgen nun $name';
  }

  @override
  String get artistUnfollowed => 'Entfolgt';

  @override
  String get artistFollowFailed =>
      'Folgen fehlgeschlagen, später erneut versuchen';

  @override
  String get artistUnfollowFailed =>
      'Entfolgen fehlgeschlagen, später erneut versuchen';

  @override
  String get artistSimilar => 'Ähnliche Künstler';

  @override
  String artistHotTracksOf(Object name) {
    return 'Beliebte Titel von $name';
  }

  @override
  String get artistLatestRelease => 'Neueste Veröffentlichung';

  @override
  String get artistHotTracks => 'Beliebte Titel';

  @override
  String get artistSinglesAndEps => 'Singles & EPs';

  @override
  String get playlistSearchPlaceholder => 'In Playlist suchen';

  @override
  String get playlistColTitle => 'Titel';

  @override
  String get playlistColAlbum => 'Album';

  @override
  String get playlistColAdded => 'Hinzugefügt';

  @override
  String get playlistEmpty => 'Keine Titel in dieser Playlist';

  @override
  String playlistNoMatch(Object query) {
    return 'Keine Treffer für „$query“';
  }

  @override
  String playlistTagCount(Object tag, Object count) {
    return '„$tag“ hat $count Titel';
  }

  @override
  String get searchPlaceholder => 'Titel, Alben, Künstler und Playlists suchen';

  @override
  String get searchUnsupported => 'Dieses Plugin unterstützt keine Suche.';

  @override
  String get searchRecent => 'Letzte Suchen';

  @override
  String get searchRecentResults => 'Letzte Ergebnisse';

  @override
  String get searchHot => 'Trends';

  @override
  String get searchRemoveHistory => 'Aus Verlauf entfernen';

  @override
  String get searchNoSongs => 'Keine Titel gefunden';

  @override
  String get searchNoAlbums => 'Keine Alben gefunden';

  @override
  String get searchNoArtists => 'Keine Künstler gefunden';

  @override
  String get searchNoPlaylists => 'Keine Playlists gefunden';

  @override
  String searchNoResults(Object query) {
    return 'Keine Ergebnisse für „$query“';
  }

  @override
  String searchViewAllSongs(Object count) {
    return 'Alle $count Titel anzeigen';
  }

  @override
  String searchViewAllAlbums(Object count) {
    return 'Alle $count Alben anzeigen';
  }

  @override
  String searchAllCount(Object count) {
    return 'Alle $count';
  }

  @override
  String searchQueueName(Object query) {
    return 'Suche „$query“';
  }

  @override
  String searchMcpQueueName(Object query) {
    return 'Suche: $query';
  }

  @override
  String get commentSortHot => 'Beliebt';

  @override
  String get commentSortLatest => 'Neueste';

  @override
  String get commentWrite => 'Kommentieren';

  @override
  String get commentEmpty => 'Noch keine Kommentare';

  @override
  String get commentLoadFailed => 'Kommentare konnten nicht geladen werden';

  @override
  String get commentLikeFailed => 'Like fehlgeschlagen';

  @override
  String get commentAnonymous => 'Anonym';

  @override
  String get commentReply => 'Antworten';

  @override
  String get commentPosted => 'Kommentar gepostet';

  @override
  String get commentReplyPosted => 'Antwort gepostet';

  @override
  String get commentPostFailed => 'Posten fehlgeschlagen';

  @override
  String get commentWriteTo => 'Kommentar zu';

  @override
  String get commentPosting => 'Wird gepostet…';

  @override
  String get commentPost => 'Posten';

  @override
  String get commentPlaceholder => 'Kommentar schreiben…';

  @override
  String commentReplyPlaceholder(Object name) {
    return '$name antworten…';
  }

  @override
  String get profileLocalUnsupported => 'Lokale Musik hat keine Profilseite.';

  @override
  String profileSourceUnsupported(Object name) {
    return '„$name“ hat keine Profilseite.';
  }

  @override
  String profileSignInHint(Object name) {
    return 'Melden Sie sich bei „$name“ an, um Ihr Profil zu sehen.';
  }

  @override
  String get profileTopArtists => 'Meistgehörte Künstler';

  @override
  String get profileMostPlayed => 'Meistgehört';

  @override
  String get profileMyPlaylists => 'Meine Playlists';

  @override
  String signOutConfirmTitle(Object name) {
    return 'Von „$name“ abmelden?';
  }

  @override
  String get signOutConfirmMessage =>
      'Mediathek, Playlists und Empfehlungen dieser Quelle werden ausgeblendet,\nbis Sie sich erneut anmelden.';

  @override
  String signInDialogTitle(Object name) {
    return 'Bei $name anmelden';
  }

  @override
  String get signInQrFailed => 'QR-Code konnte nicht erstellt werden';

  @override
  String get remoteNeedSignIn => 'Anmeldung erforderlich';

  @override
  String remoteErrorKind(Object kind) {
    return 'Fehler ($kind)';
  }

  @override
  String remotePluginMissing(Object id) {
    return 'Plugin $id ist nicht geladen. Sie können es in den Einstellungen neu laden.';
  }

  @override
  String get remoteSwitchToLocalHint =>
      'Sie können in den Einstellungen zur lokalen Musik wechseln';

  @override
  String get remoteNoDiscover =>
      'Dieses Plugin hat keine Entdecken-Seite. Nutzen Sie die Suche.';

  @override
  String get remoteNoHome =>
      'Dieses Plugin hat keine Startseite. Nutzen Sie die Suche.';

  @override
  String get remoteNoContent => 'Hier gibt es noch nichts.';

  @override
  String get remotePlayAlbumFailed =>
      'Album konnte nicht abgespielt werden, später erneut versuchen';

  @override
  String get greetingLateNight => 'Spät in der Nacht';

  @override
  String get greetingMorning => 'Guten Morgen';

  @override
  String get greetingNoon => 'Guten Tag';

  @override
  String get greetingAfternoon => 'Guten Nachmittag';

  @override
  String get greetingEvening => 'Guten Abend';

  @override
  String get localRecentlyAdded => 'Zuletzt hinzugefügt';

  @override
  String get localEmptyHint =>
      'Noch keine Titel. Fügen Sie in den Einstellungen einen Musikordner hinzu';

  @override
  String get localArtistNotFound => 'Künstler nicht gefunden';

  @override
  String get localFileMovedOrDeleted => 'Datei wurde verschoben oder gelöscht';

  @override
  String get timeJustNow => 'Gerade eben';

  @override
  String timeMinutesAgo(Object count) {
    return 'vor $count Min.';
  }

  @override
  String timeHoursAgo(Object count) {
    return 'vor $count Std.';
  }

  @override
  String timeDaysAgo(Object count) {
    return 'vor $count T.';
  }

  @override
  String timeMonthsAgo(Object count) {
    return 'vor $count Mon.';
  }

  @override
  String timeYearsAgo(Object count) {
    return 'vor $count J.';
  }

  @override
  String get timeToday => 'Heute';

  @override
  String get timeYesterday => 'Gestern';

  @override
  String dateYear(Object year) {
    return '$year';
  }

  @override
  String dateYearMonth(Object year, Object month) {
    return '$month.$year';
  }

  @override
  String dateMonthDay(Object month, Object day) {
    return '$day.$month.';
  }

  @override
  String dateYearMonthDay(Object year, Object month, Object day) {
    return '$day.$month.$year';
  }

  @override
  String toastSignedInAs(Object name) {
    return 'Angemeldet: $name';
  }

  @override
  String get toastPipBlocked =>
      'Mini-Fenster ließ sich nicht öffnen – Pop-ups für diese Seite erlauben';

  @override
  String get toastNotSignedIn => 'Nicht angemeldet';

  @override
  String get toastSignOutFailed => 'Abmeldung fehlgeschlagen';

  @override
  String get toastPlayAlbumFailed => 'Album konnte nicht abgespielt werden';

  @override
  String get toastPlayPlaylistFailed =>
      'Playlist konnte nicht abgespielt werden';

  @override
  String toastPlaybackError(Object error) {
    return 'Wiedergabefehler: $error';
  }

  @override
  String toastCannotPlayTrack(Object title) {
    return '„$title“ kann nicht abgespielt werden';
  }

  @override
  String toastStationEmpty(Object name) {
    return 'Keine Titel in $name';
  }

  @override
  String toastStationOpenFailed(Object name) {
    return '$name konnte nicht geöffnet werden';
  }

  @override
  String toastAddedToPlaylist(Object name) {
    return 'Zu „$name“ hinzugefügt';
  }

  @override
  String toastAddToPlaylistFailed(Object name) {
    return 'Konnte nicht zu „$name“ hinzugefügt werden';
  }

  @override
  String toastPlaylistCreated(Object name) {
    return 'Playlist „$name“ erstellt';
  }

  @override
  String get toastCreatePlaylistFailed =>
      'Playlist konnte nicht erstellt werden';

  @override
  String get toastRemovedFromPlaylist => 'Aus Playlist entfernt';

  @override
  String get toastRemoveFromPlaylistFailed =>
      'Konnte nicht aus Playlist entfernt werden';

  @override
  String get toastNoSimilarFound => 'Keine ähnlichen Titel gefunden';

  @override
  String toastSimilarQueueName(Object title) {
    return 'Ähnlich wie „$title“';
  }

  @override
  String get toastFindSimilarFailed =>
      'Ähnliche Titel konnten nicht gefunden werden';

  @override
  String toastActionFailed(Object title) {
    return '„$title“ fehlgeschlagen';
  }

  @override
  String get toastDisliked => 'Wir empfehlen weniger ähnliche Titel';

  @override
  String toastDislikeFailed(Object name) {
    return '$name konnte nicht benachrichtigt werden';
  }

  @override
  String get toastLikeFailed => 'Titel konnte nicht geliked werden';

  @override
  String get toastUnlikeFailed => 'Like konnte nicht entfernt werden';

  @override
  String get toastSaveAlbumFailed => 'Album konnte nicht gespeichert werden';

  @override
  String get toastUnsaveAlbumFailed => 'Album konnte nicht entfernt werden';

  @override
  String toastAlbumSaved(Object title) {
    return '„$title“ gespeichert';
  }

  @override
  String get toastAlbumUnsaved => 'Aus Mediathek entfernt';

  @override
  String get toastCoverFetched => '封面已更新';

  @override
  String get toastCoverNotFound => '未找到匹配封面';

  @override
  String get toastCoverPickNeeded => '请在服务端文件系统选择图片，然后通过 API 调用设置';

  @override
  String get toastSavePlaylistFailed =>
      'Playlist konnte nicht gespeichert werden';

  @override
  String get toastUnsavePlaylistFailed =>
      'Playlist konnte nicht entfernt werden';

  @override
  String toastPlaylistSaved(Object title) {
    return '„$title“ gespeichert';
  }

  @override
  String get toastPlaylistUnsaved => 'Aus Mediathek entfernt';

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
    return 'id $id ist bereits vergeben';
  }

  @override
  String pluginErrMinAppVersion(Object required, Object current) {
    return 'Erfordert YesPlayMusic $required oder neuer (aktuell: $current)';
  }

  @override
  String get pluginErrEmptyLink => 'Bitte einen Link eingeben';

  @override
  String get pluginErrInvalidLink => 'Unbekannter Link';

  @override
  String pluginErrDownloadNetwork(Object error) {
    return 'Download fehlgeschlagen, Netzwerk prüfen: $error';
  }

  @override
  String pluginErrRepoNotFound(Object slug) {
    return 'GitHub-Repository $slug nicht gefunden';
  }

  @override
  String pluginErrNoManifestInPath(Object path) {
    return 'Keine plugin.json in $path';
  }

  @override
  String get pluginErrNoManifestInLink =>
      'Keine plugin.json unter diesem Link gefunden';

  @override
  String pluginErrMissingEntry(Object file) {
    return 'Einstiegsdatei $file fehlt im Plugin';
  }

  @override
  String pluginErrNotFoundUrl(Object url) {
    return 'Nicht gefunden: $url';
  }

  @override
  String get pluginErrGithubRateLimit =>
      'GitHub hat die Anfrage vorübergehend abgelehnt (Rate-Limit). Später erneut versuchen';

  @override
  String pluginErrDownloadHttp(Object code) {
    return 'Download fehlgeschlagen: HTTP $code';
  }

  @override
  String get pluginErrNonPublicUrl =>
      'Link must not point to localhost, private networks or reserved addresses';

  @override
  String get pluginErrTooLarge => 'Plugin zu groß (über 50 MB)';

  @override
  String get pluginErrInvalidZip =>
      'Heruntergeladene Datei ist kein gültiges .zip-Archiv';

  @override
  String pluginErrManifestJson(Object error) {
    return 'plugin.json ist kein gültiges JSON: $error';
  }

  @override
  String get pluginErrManifestObject => 'plugin.json muss ein JSON-Objekt sein';

  @override
  String pluginErrManifestIdChars(Object id) {
    return 'id „$id“ darf nur Kleinbuchstaben, Ziffern und . _ - enthalten';
  }

  @override
  String get pluginErrManifestIdLocal => 'id „local“ ist reserviert';

  @override
  String get pluginErrManifestNoName => 'name fehlt';

  @override
  String pluginErrManifestMain(Object file) {
    return 'main „$file“ muss eine .js-Datei im Plugin-Ordner sein';
  }

  @override
  String pluginErrManifestIcon(Object file) {
    return 'icon „$file“ muss eine png-, jpg- oder webp-Datei im Plugin-Ordner sein';
  }

  @override
  String pluginErrStopped(Object name) {
    return '$name wurde gestoppt';
  }

  @override
  String pluginErrNoManifestDir(Object dir) {
    return '$dir: plugin.json fehlt';
  }

  @override
  String pluginErrMinVersionSimple(Object name, Object version) {
    return '$name erfordert YesPlayMusic $version oder neuer';
  }

  @override
  String pluginErrProcessExited(Object name) {
    return '$name: Plugin-Prozess unerwartet beendet';
  }

  @override
  String pluginErrNotObject(Object name, Object op) {
    return '$name.$op gab kein Objekt zurück';
  }

  @override
  String pluginErrNotArray(Object name, Object op) {
    return '$name.$op gab kein Array zurück';
  }

  @override
  String pluginErrInvalidStreamUrl(Object name) {
    return '$name gab eine ungültige Stream-URL zurück';
  }

  @override
  String pluginErrDuplicateId(Object id) {
    return 'Doppelte Plugin-ID: $id';
  }

  @override
  String pluginErrTimeoutDisabled(Object seconds) {
    return 'Plugin antwortete $seconds Sek. nicht und wurde deaktiviert';
  }

  @override
  String get pluginErrOomDisabled =>
      'Plugin hatte keinen Speicher mehr und wurde deaktiviert';

  @override
  String get pluginErrLoadTimeout => 'Zeitüberschreitung beim Laden';

  @override
  String pluginErrOpTimeout(Object op, Object seconds) {
    return 'Zeitüberschreitung bei $op ($seconds Sek.)';
  }

  @override
  String get pluginErrClosed => 'Plugin ist geschlossen';

  @override
  String sourceErrUnsupported(Object name, Object op) {
    return '$name unterstützt $op nicht';
  }

  @override
  String sourceErrNotFound(Object source) {
    return 'Quelle nicht gefunden: $source';
  }

  @override
  String get actionReplace => 'Ersetzen';

  @override
  String pluginIdConflict(Object name, Object source) {
    return '„$name“ ist bereits aus $source installiert – eine andere Quelle mit derselben ID. Beim Ersetzen werden seine Einstellungen, Anmeldung und erteilten Berechtigungen gelöscht.';
  }

  @override
  String pluginIdConflictUnknown(Object name) {
    return '„$name“ ist bereits mit derselben ID installiert, aber es lässt sich nicht bestätigen, dass es aus derselben Quelle stammt. Beim Ersetzen werden seine Einstellungen, Anmeldung und erteilten Berechtigungen gelöscht.';
  }

  @override
  String get pluginCheckUpdate => 'Nach Updates suchen';

  @override
  String pluginUpToDate(Object name) {
    return '„$name“ ist aktuell';
  }

  @override
  String pluginUpdateFoundToast(Object name, Object version) {
    return '„$name“ kann auf $version aktualisiert werden';
  }

  @override
  String pluginUpdateCheckFailed(Object error) {
    return 'Suche nach Updates fehlgeschlagen: $error';
  }

  @override
  String get pluginSectionUpdates => 'Updates';

  @override
  String get pluginAutoUpdate => 'Automatisch aktualisieren';

  @override
  String get pluginAutoUpdateDetail =>
      'Installiert neue Versionen im Hintergrund. Versionen, die neue Berechtigungen anfordern, musst du weiterhin selbst bestätigen.';

  @override
  String get pluginAutoUpdateUnsupported =>
      'Nur verfügbar für Plugins, die von GitHub installiert wurden oder ein GitHub-Repository in plugin.json angeben.';

  @override
  String pluginAutoUpdatedToast(Object name, Object version) {
    return '„$name“ wurde auf $version aktualisiert';
  }

  @override
  String get settingsReplayGain => 'Lautstärkeausgleich';

  @override
  String get settingsReplayGainHint => 'Alle Titel gleich laut abspielen';

  @override
  String get gainModeOff => 'Aus';

  @override
  String get gainModeTrack => 'Pro Titel';

  @override
  String get gainModeAlbum => 'Pro Album';

  @override
  String get gainModeSmart => 'Intelligent';

  @override
  String get gainModeOffInfo =>
      'Titel werden in ihrer ursprünglichen Lautstärke abgespielt.';

  @override
  String get gainModeTrackInfo =>
      'Jeder Titel wird auf eine ähnliche Lautheit gebracht. Ideal für Zufallswiedergabe oder Playlists mit Songs aus verschiedenen Alben.';

  @override
  String get gainModeAlbumInfo =>
      'Das ganze Album wird gemeinsam angepasst, laute und leise Stellen zwischen den Songs bleiben erhalten. Ideal, um ganze Alben zu hören.';

  @override
  String get gainModeSmartInfo =>
      'Nutzt „Pro Album“, wenn ein Album der Reihe nach läuft, sonst „Pro Titel“ (Zufall, Playlists, Radio).';

  @override
  String get gainModeNote =>
      'Benötigt ReplayGain-Tags in der Datei oder Lautheitsdaten vom Plugin. Titel ohne beides werden nicht angepasst.';

  @override
  String get settingsEqualizer => 'Equalizer';

  @override
  String get eqPresetFlat => 'Linear';

  @override
  String get eqPresetPop => 'Pop';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetVocal => 'Gesang';

  @override
  String get eqPresetBassBoost => 'Bass-Boost';

  @override
  String get eqPresetTrebleBoost => 'Höhen-Boost';

  @override
  String get eqPresetClassical => 'Klassik';

  @override
  String get eqPresetJazz => 'Jazz';

  @override
  String get eqPresetElectronic => 'Elektronisch';

  @override
  String get eqPresetCustom => 'Eigene';

  @override
  String get sleepTimer => 'Schlaftimer';

  @override
  String sleepMinutes(Object n) {
    return '$n Min.';
  }

  @override
  String get sleepCustom => 'Eigene…';

  @override
  String get sleepAfterTrack => 'Ende dieses Titels';

  @override
  String get sleepOff => 'Timer ausschalten';

  @override
  String sleepLeft(Object time) {
    return 'Noch $time';
  }

  @override
  String get sleepCustomTitle => 'Wiedergabe stoppen nach';

  @override
  String get sleepCustomPlaceholder => 'Minuten';

  @override
  String get sleepCustomAction => 'Starten';

  @override
  String toastSleepIn(Object n) {
    return 'Wiedergabe stoppt in $n Min.';
  }

  @override
  String get toastSleepAfterTrack => 'Wiedergabe stoppt nach diesem Titel';

  @override
  String get toastSleepOff => 'Schlaftimer aus';

  @override
  String get shortcutEnableGlobal => 'Globale Tastenkürzel aktivieren';

  @override
  String get shortcutResetDefaults => 'Zurücksetzen';

  @override
  String get shortcutColumnAction => 'Aktion';

  @override
  String get shortcutScopeApp => 'In der App';

  @override
  String get shortcutScopeGlobal => 'Global';

  @override
  String get shortcutUnset => 'Nicht festgelegt';

  @override
  String get shortcutOpenSearch => 'Suche öffnen';

  @override
  String get shortcutModifiers => 'Sondertasten';

  @override
  String get shortcutMainKey => 'Taste';

  @override
  String get shortcutMoreKeys => 'Weitere Tasten';

  @override
  String get shortcutCommonKeys => 'Häufige Tasten';

  @override
  String get shortcutClear => 'Löschen';

  @override
  String get shortcutReplace => 'Ersetzen';

  @override
  String shortcutConflictUsedBy(Object action) {
    return 'Belegt durch „$action“';
  }

  @override
  String storageCover(Object size) {
    return 'Cover $size';
  }

  @override
  String get pluginAccountAdminOnly =>
      'Plugin-Konten werden vom NAS-Administrator verwaltet.';

  @override
  String get syncConflictTitle => 'Synchronisierungskonflikt';

  @override
  String get syncConflictNotice =>
      'Ein anderes Gerät hat dieses Dokument geändert. Der Browserentwurf bleibt erhalten. Prüfe ihn unter Einstellungen → Allgemein.';

  @override
  String get syncKeepLocal => 'Browserversion behalten';

  @override
  String get pluginPermLocalLibrary => 'NAS-Musikbibliothek lesen';

  @override
  String get pluginPermLocalLibraryInstall =>
      'Standardmäßig aus. Erteile den Zugriff nach der Installation in den Plugin-Einstellungen.';

  @override
  String get pluginPermLocalLibraryDetail =>
      'Das Plugin kann indizierte Titel anzeigen und abspielen, aber nicht auf Dateien oder ein Terminal zugreifen.';
}
