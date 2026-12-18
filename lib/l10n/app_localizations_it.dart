// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get navHome => 'Home';

  @override
  String get navDiscover => 'Esplora';

  @override
  String get navLibrary => 'Libreria';

  @override
  String get navSearch => 'Cerca';

  @override
  String get navSearchPage => 'Cerca';

  @override
  String get navSettings => 'Impostazioni';

  @override
  String get navProfile => 'Profilo';

  @override
  String get actionPlay => 'Riproduci';

  @override
  String get actionPause => 'Pausa';

  @override
  String get actionPlayAll => 'Riproduci tutto';

  @override
  String get actionShuffle => 'Casuale';

  @override
  String get actionNext => 'Successivo';

  @override
  String get actionPrev => 'Precedente';

  @override
  String get actionLike => 'Mi piace';

  @override
  String get actionUnlike => 'Rimuovi Mi piace';

  @override
  String get actionSaveAlbum => 'Salva album';

  @override
  String get actionSavePlaylist => 'Salva playlist';

  @override
  String get actionUnsave => 'Rimuovi dalla libreria';

  @override
  String get actionFollow => 'Segui';

  @override
  String get actionFollowing => 'Seguito';

  @override
  String get actionMore => 'Altro';

  @override
  String get actionBack => 'Indietro';

  @override
  String get actionClose => 'Chiudi';

  @override
  String get windowMinimize => 'Riduci a icona';

  @override
  String get windowMaximize => 'Ingrandisci';

  @override
  String get windowRestore => 'Ripristina';

  @override
  String get actionCancel => 'Annulla';

  @override
  String get actionConfirm => 'OK';

  @override
  String get actionClear => 'Cancella';

  @override
  String get actionClearShort => 'Cancella';

  @override
  String get actionRetry => 'Riprova';

  @override
  String get actionOpen => 'Apri';

  @override
  String get actionSave => 'Salva';

  @override
  String get actionSaving => 'Salvataggio…';

  @override
  String get actionDone => 'Fine';

  @override
  String get actionApply => 'Applica';

  @override
  String get actionCopy => 'Copia';

  @override
  String get actionReset => 'Ripristina';

  @override
  String get actionAdd => 'Aggiungi';

  @override
  String get actionSelect => 'Seleziona';

  @override
  String get actionAll => 'Tutto';

  @override
  String get actionCollapse => 'Comprimi';

  @override
  String get actionExpandAllCategories => 'Tutte le categorie';

  @override
  String get actionPrevPage => 'Pagina precedente';

  @override
  String get actionNextPage => 'Pagina successiva';

  @override
  String get actionViewFullText => 'Leggi tutto';

  @override
  String get actionShow => 'Mostra';

  @override
  String get actionHide => 'Nascondi';

  @override
  String get actionReload => 'Ricarica';

  @override
  String get actionInstall => 'Installa';

  @override
  String get actionUpdate => 'Aggiorna';

  @override
  String get actionUninstall => 'Disinstalla';

  @override
  String get actionEnable => 'Attiva';

  @override
  String get actionSignIn => 'Accedi';

  @override
  String get actionSignOut => 'Esci';

  @override
  String get actionManageSources => 'Gestisci sorgenti';

  @override
  String get actionManagePlugins => 'Gestisci plugin';

  @override
  String get actionGoSearch => 'Vai a Cerca';

  @override
  String get actionLoadMore => 'Carica altro';

  @override
  String get stateLoading => 'Caricamento…';

  @override
  String get stateLoadingShort => 'Caricamento…';

  @override
  String get stateLoadFailed => 'Caricamento non riuscito';

  @override
  String get stateCouldNotLoad => 'Impossibile caricare';

  @override
  String get stateSigningIn => 'Accesso in corso…';

  @override
  String get stateSigningInShort => 'Accesso…';

  @override
  String get stateSignedIn => 'Connesso';

  @override
  String get stateNotSignedIn => 'Non connesso';

  @override
  String get stateNone => 'Nessuno';

  @override
  String get statePleaseSelect => 'Seleziona';

  @override
  String get stateCopied => 'Copiato';

  @override
  String get stateSaved => 'Salvato';

  @override
  String stateSaveFailed(Object error) {
    return 'Salvataggio non riuscito: $error';
  }

  @override
  String get miniShuffleOn => 'Casuale: attivo';

  @override
  String get miniRepeatOn => 'Ripeti tutto';

  @override
  String get miniRepeatOne => 'Ripeti brano';

  @override
  String get miniRepeatOff => 'Non ripetere';

  @override
  String get miniPip => 'Mini player window';

  @override
  String get miniPipClose => 'Close the mini player window';

  @override
  String get miniQueue => 'Coda';

  @override
  String get miniOpenNowPlaying => 'Apri In riproduzione';

  @override
  String get miniMute => 'Disattiva audio';

  @override
  String get npTitle => 'In riproduzione';

  @override
  String get npComments => 'Commenti';

  @override
  String get npSimilar => 'Simili';

  @override
  String npSimilarTo(Object title) {
    return 'Simili a $title';
  }

  @override
  String get npNoSimilar => 'Nessun brano simile trovato';

  @override
  String get npUpNext => 'In coda';

  @override
  String get npQueueEmpty => 'Nessun altro brano in coda';

  @override
  String get npFromPrefix => 'Da ';

  @override
  String get npViewAlbum => 'Vai all\'album';

  @override
  String get npViewArtist => 'Vai all\'artista';

  @override
  String get menuPlayNext => 'Riproduci come successivo';

  @override
  String get menuAddedNext => 'Verrà riprodotto per prossimo';

  @override
  String get menuAddToQueue => 'Aggiungi alla coda';

  @override
  String get menuAddedToQueue => 'Aggiunto alla coda';

  @override
  String get menuAddToPlaylist => 'Aggiungi alla playlist';

  @override
  String get menuCreatePlaylist => 'Nuova playlist';

  @override
  String get menuPlaylistNamePlaceholder => 'Nome della playlist';

  @override
  String get menuCreateAndAdd => 'Crea e aggiungi';

  @override
  String get menuPlaySimilar => 'Riproduci brani simili';

  @override
  String get menuDislike => 'Non mi piace';

  @override
  String get menuRemoveFromPlaylist => 'Rimuovi dalla playlist';

  @override
  String get shortcutGroupPlayback => 'Riproduzione';

  @override
  String get shortcutGroupUi => 'Interfaccia';

  @override
  String get shortcutGroupMediaKeys => 'Tasti multimediali';

  @override
  String get shortcutPlayPause => 'Riproduci / Pausa';

  @override
  String get shortcutSpaceKey => 'Spazio';

  @override
  String get shortcutSeekForward => 'Avanti di 5s';

  @override
  String get shortcutSeekBackward => 'Indietro di 5s';

  @override
  String get shortcutVolumeUp => 'Alza volume';

  @override
  String get shortcutVolumeDown => 'Abbassa volume';

  @override
  String get shortcutMute => 'Disattiva audio';

  @override
  String get shortcutRepeat => 'Modalità ripetizione';

  @override
  String get shortcutLikeCurrent => 'Mi piace al brano attuale';

  @override
  String get shortcutDismissOverlay => 'Chiudi In riproduzione / finestra';

  @override
  String get shortcutBack => 'Indietro';

  @override
  String get shortcutForward => 'Avanti';

  @override
  String get shortcutSwitchTab => 'Cambia scheda laterale';

  @override
  String get shortcutKeyRangeTo => 'a';

  @override
  String get shortcutMediaKeysLabel =>
      'Tasti multimediali della tastiera e comandi cuffie';

  @override
  String get shortcutTypingHintMac =>
      'Durante la digitazione sono attivi solo ⌘F ed Esc';

  @override
  String get shortcutTypingHintOther =>
      'Durante la digitazione sono attivi solo Ctrl+F ed Esc';

  @override
  String get menuBarSettings => 'Impostazioni…';

  @override
  String get menuBarView => 'Vista';

  @override
  String get menuBarWindow => 'Finestra';

  @override
  String get swatchLilac => 'Lilla';

  @override
  String get swatchSky => 'Cielo';

  @override
  String get swatchMint => 'Menta';

  @override
  String get swatchSun => 'Sole';

  @override
  String get swatchRose => 'Rosa';

  @override
  String get swatchFlame => 'Fiamma';

  @override
  String get settingsGeneral => 'Generali';

  @override
  String get settingsShortcuts => 'Scorciatoie';

  @override
  String get settingsPlugins => 'Plugin';

  @override
  String get settingsAbout => 'Informazioni';

  @override
  String get settingsAccount => '账号';

  @override
  String get settingsAppearance => 'Aspetto';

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
  String get settingsLyrics => 'Testi';

  @override
  String get settingsPlayback => 'Riproduzione';

  @override
  String get settingsStorage => 'Archiviazione';

  @override
  String get settingsAccentColor => 'Colore principale';

  @override
  String get settingsLanguage => 'Lingua';

  @override
  String get settingsLibraryDefaultPage => 'Pagina predefinita Libreria';

  @override
  String get langSystem => 'Segui sistema';

  @override
  String get settingsMiniLyric => 'Mostra sempre il testo nel mini player';

  @override
  String get settingsKeepRunning =>
      'Continua in background alla chiusura della finestra';

  @override
  String get settingsTrackChangeNotification => 'Notifica al cambio brano';

  @override
  String get trayShowWindow => 'Mostra finestra';

  @override
  String get trayQuit => 'Esci';

  @override
  String get settingsDynamicIsland => 'Dynamic Island';

  @override
  String get settingsDynamicIslandHint =>
      'Mostra il brano in riproduzione attorno al notch superiore; passa il mouse per espandere i controlli';

  @override
  String aboutDownloadVersion(Object version) {
    return 'Scarica $version';
  }

  @override
  String get aboutChecking => 'Controllo in corso…';

  @override
  String get aboutCheckUpdate => 'Controlla aggiornamenti';

  @override
  String aboutVersionPort(Object version) {
    return 'Version $version (web/NAS port)';
  }

  @override
  String get aboutSourcePort =>
      'Source code (web port) · based on upstream YesPlayMusic';

  @override
  String get aboutAutoCheck => 'Controlla aggiornamenti automaticamente';

  @override
  String get aboutAnalytics => 'Invia statistiche di utilizzo anonime';

  @override
  String get aboutSourceAndFeedback => 'Codice sorgente e feedback';

  @override
  String aboutVersion(Object version) {
    return 'Versione $version';
  }

  @override
  String get aboutLogs => 'File di log';

  @override
  String get aboutLogsHint => 'Allega quando segnali un problema';

  @override
  String get aboutOpenFolder => 'Apri cartella';

  @override
  String get aboutOpen => 'Apri';

  @override
  String updaterNewVersion(Object version) {
    return 'Nuova versione $version disponibile';
  }

  @override
  String get updaterUpToDate => 'L\'app è già aggiornata';

  @override
  String get updaterCheckFailed => 'Impossibile controllare gli aggiornamenti';

  @override
  String storageClearTitle(Object size) {
    return 'Svuotare $size di cache?';
  }

  @override
  String get storageClearMessage =>
      'Le cache di API, audio e immagini verranno cancellate\ne scaricate di nuovo quando necessario.';

  @override
  String storageCleared(Object size) {
    return 'Svuotati $size di cache';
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
    return 'Audio $size';
  }

  @override
  String storageImage(Object size) {
    return 'Immagini $size';
  }

  @override
  String get storageClearing => 'Pulizia in corso…';

  @override
  String get storageClearCache => 'Svuota cache';

  @override
  String get sourceMusicSource => 'Sorgente musicale';

  @override
  String get sourceLocal => 'Musica locale';

  @override
  String get sourceLocalDesc => 'Riproduci i file audio sul tuo computer';

  @override
  String get sourceBuiltIn => 'Integrata';

  @override
  String get sourceInUse => 'Attiva';

  @override
  String get sourceScanning => 'Scansione…';

  @override
  String get sourceNoFolders => 'Nessuna cartella aggiunta';

  @override
  String sourceFolderAlbums(Object folders, Object albums) {
    return '$folders cartelle, $albums album';
  }

  @override
  String get sourceAddFolderEllipsis => 'Aggiungi cartella musicale…';

  @override
  String get sourceAddFolder => 'Aggiungi cartella';

  @override
  String get sourceAddMusicFolder => 'Aggiungi cartella musicale';

  @override
  String get sourceRescan => 'Scansiona di nuovo';

  @override
  String get sourceMusicFolders => 'Cartelle musicali';

  @override
  String get sourceNoFoldersAdded => 'Nessuna cartella musicale aggiunta';

  @override
  String get sourceOpenInFileManager => 'Apri nel file manager';

  @override
  String get sourceShowInFileManager => 'Mostra nel file manager';

  @override
  String get sourceStopScanningFolder => 'Non scansionare più questa cartella';

  @override
  String sourceSwitchedTo(Object name) {
    return 'Passato a \"$name\"';
  }

  @override
  String get sourceFolderAlreadyScanned =>
      'Questa cartella è già inclusa nella scansione';

  @override
  String get sourceNoMusicFound => 'Nessuna musica trovata';

  @override
  String sourceScanningCount(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString brani',
      one: '1 brano',
    );
    return 'Scansione… $_temp0';
  }

  @override
  String sourceFoldersUnreadable(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString cartelle non leggibili, ignorate',
      one: '1 cartella non leggibile, ignorata',
    );
    return '$_temp0';
  }

  @override
  String get sourceFolderUnreadable => 'Non leggibile, ignorata';

  @override
  String get sourceCancelScan => 'Annulla scansione';

  @override
  String get sourceNotFound => 'Sorgente musicale non trovata';

  @override
  String pluginsLoadedToast(Object count) {
    return '$count plugin caricati';
  }

  @override
  String get pluginFind => 'Trova plugin';

  @override
  String get pluginInstallTitle => 'Installa plugin';

  @override
  String get pluginTabInstalled => 'Installati';

  @override
  String get pluginTabOfficial => 'Ufficiali';

  @override
  String get pluginOpenDir => 'Apri cartella plugin';

  @override
  String get pluginThirdPartyHint =>
      'I plugin di terze parti sono gestiti dai rispettivi autori';

  @override
  String get pluginDevDocs => 'Documentazione plugin ›';

  @override
  String get pluginComingSoon => 'In arrivo';

  @override
  String get pluginInstallFromLink => 'Installa da link';

  @override
  String get pluginInstallFromLinkHint => 'Repository GitHub, Release o .zip';

  @override
  String pluginUninstallTitle(Object name) {
    return 'Disinstallare \"$name\"?';
  }

  @override
  String get pluginUninstallMessage =>
      'Le impostazioni e i dati di accesso del plugin verranno eliminati';

  @override
  String pluginUninstalled(Object name) {
    return '\"$name\" disinstallato';
  }

  @override
  String pluginUpdateAvailable(Object version) {
    return 'Aggiornamento disponibile: $version';
  }

  @override
  String pluginNeedSetting(Object field) {
    return 'Richiede $field';
  }

  @override
  String pluginSignedInAs(Object name) {
    return 'Connesso come $name';
  }

  @override
  String pluginDisabledToast(Object name) {
    return '\"$name\" disattivato';
  }

  @override
  String pluginEnabledToast(Object name) {
    return '\"$name\" attivato';
  }

  @override
  String get pluginHasUpdate => 'Aggiornamento';

  @override
  String get pluginSignInAccount => 'Accedi';

  @override
  String get pluginSettingsEllipsis => 'Impostazioni plugin…';

  @override
  String get pluginDisable => 'Disattiva plugin';

  @override
  String get pluginReload => 'Ricarica plugin';

  @override
  String get pluginUninstallEllipsis => 'Disinstalla plugin…';

  @override
  String get pluginDeleteEllipsis => 'Elimina plugin…';

  @override
  String get pluginDisabledBadge => 'Disattivato';

  @override
  String get pluginNotLoadedBadge => 'Non caricato';

  @override
  String get pluginNotLoadedStatus => 'Caricamento plugin non riuscito';

  @override
  String get pluginEmptyTitle => 'Nessun plugin installato';

  @override
  String get pluginEmptyHint => 'Installa tramite link GitHub';

  @override
  String get pluginSettingsTitle => 'Impostazioni plugin';

  @override
  String get pluginTestConnection => 'Testa connessione';

  @override
  String get pluginTesting => 'Test in corso…';

  @override
  String get pluginTestOk => 'Connesso';

  @override
  String get pluginSectionAccount => 'Account';

  @override
  String get pluginSectionCapabilities => 'Funzionalità';

  @override
  String get pluginSectionPermissions => 'Permessi';

  @override
  String get pluginDisabledHint => 'Plugin disattivato. Attivalo per usarlo';

  @override
  String get pluginUninstallBtn => 'Disinstalla plugin';

  @override
  String get pluginSignInSyncHint =>
      'Accedi per sincronizzare preferiti e playlist';

  @override
  String get pluginGetIt => 'Ottieni ›';

  @override
  String pluginUpdatedToast(Object name) {
    return '\"$name\" aggiornato';
  }

  @override
  String pluginInstalledToast(Object name) {
    return '\"$name\" installato';
  }

  @override
  String pluginInstallFailed(Object error) {
    return 'Installazione non riuscita: $error';
  }

  @override
  String get pluginInstallPrompt =>
      'Incolla l\'URL di un repository GitHub\no il link di download di un plugin';

  @override
  String get pluginInstallPlaceholder => 'github.com/autore/repository';

  @override
  String get pluginInstallSupportHint =>
      'Supporta repository GitHub, Release, plugin.json e link .zip';

  @override
  String get pluginReading => 'Lettura…';

  @override
  String get pluginNextStep => 'Avanti';

  @override
  String get pluginInstallFromLocal => 'Installa da cartella locale…';

  @override
  String pluginPublishedAgo(Object ago) {
    return ', pubblicato $ago';
  }

  @override
  String get pluginLocalFolder => 'Cartella locale';

  @override
  String get pluginLatestCode => 'Codice più recente';

  @override
  String pluginInstalledVersion(Object version) {
    return 'Installato $version';
  }

  @override
  String get pluginPermissionsNeeded => 'Permessi richiesti';

  @override
  String get pluginPermNoNetwork => 'Nessun accesso alla rete';

  @override
  String get pluginPermNoNetworkDetail => 'Non si connette a nessun sito web';

  @override
  String get pluginPermAnyWebsite => 'Qualsiasi sito web';

  @override
  String get pluginPermAnyWebsiteDetail =>
      'Può connettersi a qualsiasi sito web';

  @override
  String get pluginPermAnyWebsiteFull => 'Può accedere a qualsiasi sito web';

  @override
  String get pluginPermNetwork => 'Accesso alla rete';

  @override
  String get pluginPermSignInDetail =>
      'Apre una pagina di accesso e legge i cookie dopo il login';

  @override
  String get pluginPermProcess => 'Avvia programmi locali';

  @override
  String get pluginPermProcessBadge => 'Richiede autorizzazione';

  @override
  String pluginPermProcessDetail(Object programs) {
    return '$programs. Disattivato per impostazione predefinita; attivabile nelle impostazioni del plugin';
  }

  @override
  String get pluginPermIpc => 'Connessione ad app locali';

  @override
  String pluginPermIpcDetail(Object names) {
    return 'Comunica con altre app su questo computer: $names';
  }

  @override
  String get pluginPermStorage => 'Archiviazione locale';

  @override
  String get pluginPermStorageDetail =>
      'Salva impostazioni, stato di accesso e cache';

  @override
  String get pluginCapabilitiesProvided => 'Funzionalità fornite';

  @override
  String get pluginNavIconHint =>
      'Gli elementi con icona vengono aggiunti alla barra laterale';

  @override
  String get pluginTrustHint => 'Installa solo plugin da fonti affidabili';

  @override
  String get pluginInstalling => 'Installazione…';

  @override
  String get pluginYourServer => 'il tuo server configurato';

  @override
  String pluginCanAccessHosts(Object hosts) {
    return 'Accede a $hosts';
  }

  @override
  String pluginCanAccessHostsMore(Object hosts, Object count) {
    return 'Accede a $hosts e $count in totale';
  }

  @override
  String get pluginOnlyYourServer => 'Accede solo al server configurato';

  @override
  String pluginAndYourServer(Object hosts) {
    return '$hosts e il server configurato';
  }

  @override
  String get pluginAnyProgram => 'Qualsiasi programma locale';

  @override
  String get officialJellyfinDesc => 'Connettiti a un server Jellyfin';

  @override
  String get officialPlexDesc => 'Connettiti a Plex Media Server';

  @override
  String get officialSubsonicDesc =>
      'Connettiti a Navidrome e altri server Subsonic';

  @override
  String get officialEmbyDesc => 'Connettiti a un server Emby';

  @override
  String get officialLastfmDesc => 'Registra i tuoi ascolti su Last.fm';

  @override
  String get officialListenbrainzDesc =>
      'Invia scrobble a ListenBrainz o a un server self-hosted';

  @override
  String get officialDiscordDesc => 'Mostra cosa stai ascoltando su Discord';

  @override
  String get officialWebdavDesc =>
      'Riproduci musica da server WebDAV come NAS, Nextcloud o OpenList';

  @override
  String get capSuggest => 'Suggerimenti';

  @override
  String get capLyrics => 'Testi';

  @override
  String get capPlaylist => 'Playlist';

  @override
  String get capEditPlaylist => 'Modifica playlist';

  @override
  String get capFavorites => 'Preferiti';

  @override
  String get capAlbum => 'Album';

  @override
  String get capArtist => 'Artisti';

  @override
  String get capRadio => 'Radio';

  @override
  String get capSimilar => 'Simili';

  @override
  String get capHistory => 'Cronologia';

  @override
  String get capScrobble => 'Scrobbling';

  @override
  String get capPlaybackStatus => 'Stato riproduzione';

  @override
  String get capDislike => 'Non mi piace';

  @override
  String get capTrackMenu => 'Menu brano';

  @override
  String get mcpPortRangeError =>
      'La porta deve essere compresa tra 1024 e 65535';

  @override
  String mcpPortUpdated(Object port) {
    return 'Porta aggiornata a $port';
  }

  @override
  String mcpCopiedLabel(Object label) {
    return '$label copiata';
  }

  @override
  String mcpRunning(Object url) {
    return 'In esecuzione · $url';
  }

  @override
  String get mcpStopped => 'Fermo';

  @override
  String get mcpEnableLocal => 'Attiva server MCP locale';

  @override
  String get mcpEnableHint =>
      'In ascolto solo su 127.0.0.1 per consentire a client AI esterni di controllare riproduzione e ricerca';

  @override
  String mcpSessions(Object count) {
    return '$count sessioni';
  }

  @override
  String get mcpListenPort => 'Porta';

  @override
  String get mcpPortHint => 'Predefinita 18888 (Streamable HTTP)';

  @override
  String get mcpLazyMode => 'Modalità caricamento lazy MCP';

  @override
  String mcpLazyHintOn(Object core, Object lazy) {
    return 'Espone inizialmente $core strumenti principali + $lazy strumenti estesi su richiesta';
  }

  @override
  String mcpLazyHintOff(Object total) {
    return 'Espone tutti i $total strumenti supportati dalla sorgente attuale';
  }

  @override
  String get mcpReadOnly => 'Modalità sicura sola lettura';

  @override
  String get mcpReadOnlyHint =>
      'Blocca azioni di scrittura come modificare playlist, commentare e mettere Mi piace';

  @override
  String get mcpAuthSection => 'Autenticazione';

  @override
  String get mcpRequireToken => 'Richiedi Bearer Token';

  @override
  String get mcpRequireTokenHint =>
      'I client devono inviare l\'intestazione Authorization: Bearer <token>';

  @override
  String get mcpHttpConfigTitle => 'Configurazione client (Streamable HTTP)';

  @override
  String get mcpHttpConfigDesc =>
      'Per client HTTP MCP come Antigravity, Cursor e Claude:';

  @override
  String get mcpCopyHttpConfig => 'Copia config. HTTP';

  @override
  String get mcpHttpConfigLabel => 'Configurazione Streamable HTTP';

  @override
  String get mcpStdioConfigTitle =>
      'Configurazione bridge Stdio (avvio automatico)';

  @override
  String get mcpStdioConfigDesc =>
      'Per client solo stdio; avvia automaticamente l\'app in background se non è aperta:';

  @override
  String get mcpCopyStdioConfig => 'Copia config. Stdio';

  @override
  String get mcpStdioConfigLabel => 'Configurazione bridge Stdio';

  @override
  String mcpPortStartFailed(Object port, Object error) {
    return 'Avvio fallito sulla porta $port: $error';
  }

  @override
  String get tabSongs => 'Brani';

  @override
  String get tabAlbums => 'Album';

  @override
  String get tabPlaylists => 'Playlist';

  @override
  String get tabArtists => 'Artisti';

  @override
  String get tabArtistSearch => 'Artisti';

  @override
  String get sortTitleAZ => 'Titolo A-Z';

  @override
  String get sortReleaseDate => 'Data di uscita';

  @override
  String get sortDefault => 'Predefinito';

  @override
  String get sortAlbumAZ => 'Album A-Z';

  @override
  String get libraryEmptyTitle => 'La tua libreria è vuota';

  @override
  String get libraryAddSource => 'Aggiungi sorgente musicale';

  @override
  String get libraryNoAlbums => 'Nessun album';

  @override
  String get libraryNoSongs => 'Nessun brano';

  @override
  String get libraryLiked => 'Liked Songs';

  @override
  String get libraryNoPlaylists => 'Nessuna playlist';

  @override
  String get libraryNoArtists => 'Nessun artista';

  @override
  String get libraryEarlier => 'Precedenti';

  @override
  String get libraryCreatedByMe => 'Create da me';

  @override
  String get libraryCollected => 'Salvate';

  @override
  String countTracks(Object count) {
    return '$count brani';
  }

  @override
  String countSongs(Object count) {
    return '$count brani';
  }

  @override
  String countAlbums(Object count) {
    return '$count album';
  }

  @override
  String countPlays(Object count) {
    return '$count riproduzioni';
  }

  @override
  String countComments(Object count) {
    return '$count commenti';
  }

  @override
  String durationHours(Object count) {
    return '$count h';
  }

  @override
  String durationMinutes(Object count) {
    return '$count min';
  }

  @override
  String albumTracksDuration(Object tracks, Object minutes) {
    return '$tracks brani · $minutes min';
  }

  @override
  String get albumNotFound => 'Album non trovato';

  @override
  String get albumKindAlbum => 'Album';

  @override
  String get albumKindSingle => 'Singolo';

  @override
  String get albumKindCompilation => 'Raccolta';

  @override
  String get albumTracksTitle => 'Tracce';

  @override
  String albumReleasedIn(Object year) {
    return 'Pubblicato nel $year';
  }

  @override
  String albumReleasedOn(Object date) {
    return 'Pubblicato il $date';
  }

  @override
  String artistFollowed(Object name) {
    return 'Ora segui $name';
  }

  @override
  String get artistUnfollowed => 'Non segui più';

  @override
  String get artistFollowFailed => 'Impossibile seguire, riprova più tardi';

  @override
  String get artistUnfollowFailed =>
      'Impossibile smettere di seguire, riprova più tardi';

  @override
  String get artistSimilar => 'Artisti simili';

  @override
  String artistHotTracksOf(Object name) {
    return 'Brani popolari di $name';
  }

  @override
  String get artistLatestRelease => 'Ultima uscita';

  @override
  String get artistHotTracks => 'Brani popolari';

  @override
  String get artistSinglesAndEps => 'Singoli ed EP';

  @override
  String get playlistSearchPlaceholder => 'Cerca nella playlist';

  @override
  String get playlistColTitle => 'Titolo';

  @override
  String get playlistColAlbum => 'Album';

  @override
  String get playlistColAdded => 'Aggiunto il';

  @override
  String get playlistEmpty => 'Nessun brano in questa playlist';

  @override
  String playlistNoMatch(Object query) {
    return 'Nessun risultato per \"$query\"';
  }

  @override
  String playlistTagCount(Object tag, Object count) {
    return '\"$tag\" contiene $count brani';
  }

  @override
  String get searchPlaceholder => 'Cerca brani, album, artisti e playlist';

  @override
  String get searchUnsupported => 'Questo plugin non supporta la ricerca.';

  @override
  String get searchRecent => 'Ricerche recenti';

  @override
  String get searchRecentResults => 'Risultati recenti';

  @override
  String get searchHot => 'Di tendenza';

  @override
  String get searchRemoveHistory => 'Rimuovi dalla cronologia';

  @override
  String get searchNoSongs => 'Nessun brano trovato';

  @override
  String get searchNoAlbums => 'Nessun album trovato';

  @override
  String get searchNoArtists => 'Nessun artista trovato';

  @override
  String get searchNoPlaylists => 'Nessuna playlist trovata';

  @override
  String searchNoResults(Object query) {
    return 'Nessun risultato per \"$query\"';
  }

  @override
  String searchViewAllSongs(Object count) {
    return 'Vedi tutti i $count brani';
  }

  @override
  String searchViewAllAlbums(Object count) {
    return 'Vedi tutti i $count album';
  }

  @override
  String searchAllCount(Object count) {
    return 'Tutti ($count)';
  }

  @override
  String searchQueueName(Object query) {
    return 'Cerca \"$query\"';
  }

  @override
  String searchMcpQueueName(Object query) {
    return 'Ricerca: $query';
  }

  @override
  String get commentSortHot => 'Popolari';

  @override
  String get commentSortLatest => 'Recenti';

  @override
  String get commentWrite => 'Scrivi commento';

  @override
  String get commentEmpty => 'Nessun commento';

  @override
  String get commentLoadFailed => 'Impossibile caricare i commenti';

  @override
  String get commentLikeFailed => 'Impossibile mettere Mi piace';

  @override
  String get commentAnonymous => 'Anonimo';

  @override
  String get commentReply => 'Rispondi';

  @override
  String get commentPosted => 'Commento pubblicato';

  @override
  String get commentReplyPosted => 'Risposta pubblicata';

  @override
  String get commentPostFailed => 'Pubblicazione non riuscita';

  @override
  String get commentWriteTo => 'Commenta';

  @override
  String get commentPosting => 'Pubblicazione…';

  @override
  String get commentPost => 'Pubblica';

  @override
  String get commentPlaceholder => 'Scrivi un commento…';

  @override
  String commentReplyPlaceholder(Object name) {
    return 'Rispondi a $name…';
  }

  @override
  String get profileLocalUnsupported =>
      'Musica locale non ha una pagina profilo.';

  @override
  String profileSourceUnsupported(Object name) {
    return '\"$name\" non ha una pagina profilo.';
  }

  @override
  String profileSignInHint(Object name) {
    return 'Accedi a \"$name\" per vedere il tuo profilo.';
  }

  @override
  String get profileTopArtists => 'Artisti più ascoltati';

  @override
  String get profileMostPlayed => 'Più ascoltati';

  @override
  String get profileMyPlaylists => 'Le mie playlist';

  @override
  String signOutConfirmTitle(Object name) {
    return 'Uscire da \"$name\"?';
  }

  @override
  String get signOutConfirmMessage =>
      'Libreria, playlist e consigli di questa sorgente verranno nascosti\nfinché non effettuerai di nuovo l\'accesso.';

  @override
  String signInDialogTitle(Object name) {
    return 'Accedi a $name';
  }

  @override
  String get signInQrFailed => 'Impossibile generare il codice QR';

  @override
  String get remoteNeedSignIn => 'Accesso richiesto';

  @override
  String remoteErrorKind(Object kind) {
    return 'Errore ($kind)';
  }

  @override
  String remotePluginMissing(Object id) {
    return 'Il plugin $id non è caricato. Puoi ricaricare i plugin nelle Impostazioni.';
  }

  @override
  String get remoteSwitchToLocalHint =>
      'Puoi tornare a Musica locale nelle Impostazioni';

  @override
  String get remoteNoDiscover =>
      'Questo plugin non ha una pagina Esplora. Prova con Cerca.';

  @override
  String get remoteNoHome =>
      'Questo plugin non ha una pagina Home. Prova con Cerca.';

  @override
  String get remoteNoContent => 'Nessun contenuto al momento.';

  @override
  String get remotePlayAlbumFailed =>
      'Impossibile riprodurre questo album, riprova più tardi';

  @override
  String get greetingLateNight => 'Notte fonda';

  @override
  String get greetingMorning => 'Buongiorno';

  @override
  String get greetingNoon => 'Buon pomeriggio';

  @override
  String get greetingAfternoon => 'Buon pomeriggio';

  @override
  String get greetingEvening => 'Buonasera';

  @override
  String get localRecentlyAdded => 'Aggiunti di recente';

  @override
  String get localEmptyHint =>
      'Nessun brano. Aggiungi una cartella musicale nelle Impostazioni';

  @override
  String get localArtistNotFound => 'Artista non trovato';

  @override
  String get localFileMovedOrDeleted => 'File spostato o eliminato';

  @override
  String get timeJustNow => 'Adesso';

  @override
  String timeMinutesAgo(Object count) {
    return '$count min fa';
  }

  @override
  String timeHoursAgo(Object count) {
    return '$count h fa';
  }

  @override
  String timeDaysAgo(Object count) {
    return '$count g fa';
  }

  @override
  String timeMonthsAgo(Object count) {
    return '$count mesi fa';
  }

  @override
  String timeYearsAgo(Object count) {
    return '$count anni fa';
  }

  @override
  String get timeToday => 'Oggi';

  @override
  String get timeYesterday => 'Ieri';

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
    return 'Connesso: $name';
  }

  @override
  String get toastPipBlocked =>
      'Could not open the mini window — allow pop-ups for this site and try again';

  @override
  String get toastNotSignedIn => 'Non connesso';

  @override
  String get toastSignOutFailed => 'Disconnessione non riuscita';

  @override
  String get toastPlayAlbumFailed => 'Impossibile riprodurre questo album';

  @override
  String get toastPlayPlaylistFailed =>
      'Impossibile riprodurre questa playlist';

  @override
  String toastPlaybackError(Object error) {
    return 'Errore di riproduzione: $error';
  }

  @override
  String toastCannotPlayTrack(Object title) {
    return 'Impossibile riprodurre \"$title\"';
  }

  @override
  String toastStationEmpty(Object name) {
    return 'Nessun brano in $name';
  }

  @override
  String toastStationOpenFailed(Object name) {
    return 'Impossibile aprire $name';
  }

  @override
  String toastAddedToPlaylist(Object name) {
    return 'Aggiunto a \"$name\"';
  }

  @override
  String toastAddToPlaylistFailed(Object name) {
    return 'Impossibile aggiungere a \"$name\"';
  }

  @override
  String toastPlaylistCreated(Object name) {
    return 'Playlist \"$name\" creata';
  }

  @override
  String get toastCreatePlaylistFailed => 'Impossibile creare la playlist';

  @override
  String get toastRemovedFromPlaylist => 'Rimosso dalla playlist';

  @override
  String get toastRemoveFromPlaylistFailed =>
      'Impossibile rimuovere dalla playlist';

  @override
  String get toastNoSimilarFound => 'Nessun brano simile trovato';

  @override
  String toastSimilarQueueName(Object title) {
    return 'Simili a \"$title\"';
  }

  @override
  String get toastFindSimilarFailed => 'Impossibile trovare brani simili';

  @override
  String toastActionFailed(Object title) {
    return '\"$title\" non riuscito';
  }

  @override
  String get toastDisliked => 'Consiglieremo meno brani come questo';

  @override
  String toastDislikeFailed(Object name) {
    return 'Impossibile notificare $name';
  }

  @override
  String get toastLikeFailed => 'Impossibile mettere Mi piace';

  @override
  String get toastUnlikeFailed => 'Impossibile rimuovere Mi piace';

  @override
  String get toastSaveAlbumFailed => 'Impossibile salvare questo album';

  @override
  String get toastUnsaveAlbumFailed => 'Impossibile rimuovere questo album';

  @override
  String toastAlbumSaved(Object title) {
    return '\"$title\" salvato';
  }

  @override
  String get toastAlbumUnsaved => 'Rimosso dalla libreria';

  @override
  String get toastCoverFetched => '封面已更新';

  @override
  String get toastCoverNotFound => '未找到匹配封面';

  @override
  String get toastCoverPickNeeded => '请在服务端文件系统选择图片，然后通过 API 调用设置';

  @override
  String get toastSavePlaylistFailed => 'Impossibile salvare questa playlist';

  @override
  String get toastUnsavePlaylistFailed =>
      'Impossibile rimuovere questa playlist';

  @override
  String toastPlaylistSaved(Object title) {
    return '\"$title\" salvata';
  }

  @override
  String get toastPlaylistUnsaved => 'Rimossa dalla libreria';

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
    return 'id $id già in uso';
  }

  @override
  String pluginErrMinAppVersion(Object required, Object current) {
    return 'Richiede YesPlayMusic $required o successivo (attuale: $current)';
  }

  @override
  String get pluginErrEmptyLink => 'Inserisci un link';

  @override
  String get pluginErrInvalidLink => 'Link non riconosciuto';

  @override
  String pluginErrDownloadNetwork(Object error) {
    return 'Download non riuscito, controlla la rete: $error';
  }

  @override
  String pluginErrRepoNotFound(Object slug) {
    return 'Repository GitHub $slug non trovato';
  }

  @override
  String pluginErrNoManifestInPath(Object path) {
    return 'plugin.json non trovato in $path';
  }

  @override
  String get pluginErrNoManifestInLink =>
      'plugin.json non trovato a questo link';

  @override
  String pluginErrMissingEntry(Object file) {
    return 'File di ingresso $file mancante nel plugin';
  }

  @override
  String pluginErrNotFoundUrl(Object url) {
    return 'Non trovato: $url';
  }

  @override
  String get pluginErrGithubRateLimit =>
      'GitHub ha rifiutato temporaneamente la richiesta (limite di frequenza). Riprova più tardi';

  @override
  String pluginErrDownloadHttp(Object code) {
    return 'Download non riuscito: HTTP $code';
  }

  @override
  String get pluginErrNonPublicUrl =>
      'Link must not point to localhost, private networks or reserved addresses';

  @override
  String get pluginErrTooLarge => 'Il plugin è troppo grande (oltre 50 MB)';

  @override
  String get pluginErrInvalidZip =>
      'Il file scaricato non è un archivio .zip valido';

  @override
  String pluginErrManifestJson(Object error) {
    return 'plugin.json non è un JSON valido: $error';
  }

  @override
  String get pluginErrManifestObject =>
      'plugin.json deve essere un oggetto JSON';

  @override
  String pluginErrManifestIdChars(Object id) {
    return 'id \"$id\" può contenere solo lettere minuscole, cifre e . _ -';
  }

  @override
  String get pluginErrManifestIdLocal => 'id \"local\" è riservato';

  @override
  String get pluginErrManifestNoName => 'Campo name mancante';

  @override
  String pluginErrManifestMain(Object file) {
    return 'main \"$file\" deve essere un file .js nella cartella del plugin';
  }

  @override
  String pluginErrManifestIcon(Object file) {
    return 'icon \"$file\" deve essere un file png, jpg o webp nella cartella del plugin';
  }

  @override
  String pluginErrStopped(Object name) {
    return '$name si è arrestato';
  }

  @override
  String pluginErrNoManifestDir(Object dir) {
    return '$dir: plugin.json mancante';
  }

  @override
  String pluginErrMinVersionSimple(Object name, Object version) {
    return '$name richiede YesPlayMusic $version o successivo';
  }

  @override
  String pluginErrProcessExited(Object name) {
    return '$name: il processo del plugin è terminato in modo imprevisto';
  }

  @override
  String pluginErrNotObject(Object name, Object op) {
    return '$name.$op non ha restituito un oggetto';
  }

  @override
  String pluginErrNotArray(Object name, Object op) {
    return '$name.$op non ha restituito un array';
  }

  @override
  String pluginErrInvalidStreamUrl(Object name) {
    return '$name ha restituito un URL di streaming non valido';
  }

  @override
  String pluginErrDuplicateId(Object id) {
    return 'id plugin duplicato: $id';
  }

  @override
  String pluginErrTimeoutDisabled(Object seconds) {
    return 'Il plugin non ha risposto entro ${seconds}s ed è stato disattivato';
  }

  @override
  String get pluginErrOomDisabled =>
      'Il plugin ha esaurito la memoria ed è stato disattivato';

  @override
  String get pluginErrLoadTimeout => 'Timeout di caricamento';

  @override
  String pluginErrOpTimeout(Object op, Object seconds) {
    return 'Timeout di $op (${seconds}s)';
  }

  @override
  String get pluginErrClosed => 'Plugin chiuso';

  @override
  String sourceErrUnsupported(Object name, Object op) {
    return '$name non supporta $op';
  }

  @override
  String sourceErrNotFound(Object source) {
    return 'Sorgente non trovata: $source';
  }

  @override
  String get actionReplace => 'Sostituisci';

  @override
  String pluginIdConflict(Object name, Object source) {
    return '\"$name\" è già installato da $source, una sorgente diversa con lo stesso id. Sostituendolo verranno cancellati impostazioni, accesso e permessi concessi.';
  }

  @override
  String pluginIdConflictUnknown(Object name) {
    return '\"$name\" è già installato con lo stesso id, ma non è possibile confermare che provenga dalla stessa sorgente. Sostituendolo verranno cancellati impostazioni, accesso e permessi concessi.';
  }

  @override
  String get pluginCheckUpdate => 'Controlla aggiornamenti';

  @override
  String pluginUpToDate(Object name) {
    return '\"$name\" è aggiornato';
  }

  @override
  String pluginUpdateFoundToast(Object name, Object version) {
    return '\"$name\" può essere aggiornato a $version';
  }

  @override
  String pluginUpdateCheckFailed(Object error) {
    return 'Impossibile controllare gli aggiornamenti: $error';
  }

  @override
  String get pluginSectionUpdates => 'Aggiornamenti';

  @override
  String get pluginAutoUpdate => 'Aggiornamento automatico';

  @override
  String get pluginAutoUpdateDetail =>
      'Installa nuove versioni in background. Le versioni che richiedono nuovi permessi chiederanno comunque conferma.';

  @override
  String get pluginAutoUpdateUnsupported =>
      'Disponibile solo per plugin installati da GitHub o con repository GitHub in plugin.json.';

  @override
  String pluginAutoUpdatedToast(Object name, Object version) {
    return '\"$name\" aggiornato a $version';
  }

  @override
  String get settingsReplayGain => 'Normalizzazione volume';

  @override
  String get settingsReplayGainHint =>
      'Riproduce tutti i brani allo stesso volume';

  @override
  String get gainModeOff => 'Disattivata';

  @override
  String get gainModeTrack => 'Per brano';

  @override
  String get gainModeAlbum => 'Per album';

  @override
  String get gainModeSmart => 'Intelligente';

  @override
  String get gainModeOffInfo =>
      'I brani vengono riprodotti al loro volume originale.';

  @override
  String get gainModeTrackInfo =>
      'Ogni brano viene regolato a un livello simile. Ideale per la riproduzione casuale o playlist con album diversi.';

  @override
  String get gainModeAlbumInfo =>
      'L\'intero album viene regolato insieme per mantenere la dinamica originale tra i brani. Ideale per l\'ascolto di album completi.';

  @override
  String get gainModeSmartInfo =>
      'Usa Per album quando riproduci un album in ordine, e Per brano negli altri casi (casuale, playlist, radio).';

  @override
  String get gainModeNote =>
      'Richiede tag ReplayGain nel file o dati di volume dal plugin. I brani privi di questi dati non vengono regolati.';

  @override
  String get settingsEqualizer => 'Equalizzatore';

  @override
  String get eqPresetFlat => 'Piatto';

  @override
  String get eqPresetPop => 'Pop';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetVocal => 'Voce';

  @override
  String get eqPresetBassBoost => 'Bassi potenziati';

  @override
  String get eqPresetTrebleBoost => 'Alti potenziati';

  @override
  String get eqPresetClassical => 'Classica';

  @override
  String get eqPresetJazz => 'Jazz';

  @override
  String get eqPresetElectronic => 'Elettronica';

  @override
  String get eqPresetCustom => 'Personalizzato';

  @override
  String get sleepTimer => 'Timer di spegnimento';

  @override
  String sleepMinutes(Object n) {
    return '$n min';
  }

  @override
  String get sleepCustom => 'Personalizzato…';

  @override
  String get sleepAfterTrack => 'Fine di questo brano';

  @override
  String get sleepOff => 'Disattiva timer';

  @override
  String sleepLeft(Object time) {
    return '$time rimanenti';
  }

  @override
  String get sleepCustomTitle => 'Interrompi riproduzione dopo';

  @override
  String get sleepCustomPlaceholder => 'Minuti';

  @override
  String get sleepCustomAction => 'Avvia';

  @override
  String toastSleepIn(Object n) {
    return 'La riproduzione si interromperà tra $n min';
  }

  @override
  String get toastSleepAfterTrack =>
      'La riproduzione si interromperà dopo questo brano';

  @override
  String get toastSleepOff => 'Timer di spegnimento disattivato';

  @override
  String get shortcutEnableGlobal => 'Attiva scorciatoie globali';

  @override
  String get shortcutResetDefaults => 'Ripristina predefiniti';

  @override
  String get shortcutColumnAction => 'Azione';

  @override
  String get shortcutScopeApp => 'Nell\'app';

  @override
  String get shortcutScopeGlobal => 'Globale';

  @override
  String get shortcutUnset => 'Non assegnato';

  @override
  String get shortcutOpenSearch => 'Apri ricerca';

  @override
  String get shortcutModifiers => 'Modificatori';

  @override
  String get shortcutMainKey => 'Tasto';

  @override
  String get shortcutMoreKeys => 'Altri tasti';

  @override
  String get shortcutCommonKeys => 'Tasti comuni';

  @override
  String get shortcutClear => 'Cancella';

  @override
  String get shortcutReplace => 'Sostituisci';

  @override
  String shortcutConflictUsedBy(Object action) {
    return 'Usato da \"$action\"';
  }

  @override
  String storageCover(Object size) {
    return 'Artwork $size';
  }

  @override
  String get pluginAccountAdminOnly =>
      'Plugin accounts are managed by the NAS administrator.';

  @override
  String get syncConflictTitle => 'Conflitto di sincronizzazione';

  @override
  String get syncConflictNotice =>
      'Un altro dispositivo ha modificato questo documento. La bozza del browser è stata conservata. Controllala in Impostazioni → Generali.';

  @override
  String get syncKeepLocal => 'Mantieni la versione del browser';

  @override
  String get pluginPermLocalLibrary => 'Leggi la libreria musicale del NAS';

  @override
  String get pluginPermLocalLibraryInstall =>
      'Disattivato per impostazione predefinita. Concedi l’accesso nelle impostazioni del plugin dopo l’installazione.';

  @override
  String get pluginPermLocalLibraryDetail =>
      'Consente di mostrare e riprodurre i brani indicizzati senza accesso ai file o al terminale.';
}
