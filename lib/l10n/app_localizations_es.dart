// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get navHome => 'Inicio';

  @override
  String get navDiscover => 'Explorar';

  @override
  String get navLibrary => 'Biblioteca';

  @override
  String get navSearch => 'Buscar';

  @override
  String get navSearchPage => 'Búsqueda';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get navProfile => 'Perfil';

  @override
  String get actionPlay => 'Reproducir';

  @override
  String get actionPause => 'Pausar';

  @override
  String get actionPlayAll => 'Reproducir todo';

  @override
  String get actionShuffle => 'Aleatorio';

  @override
  String get actionNext => 'Siguiente';

  @override
  String get actionPrev => 'Anterior';

  @override
  String get actionLike => 'Me gusta';

  @override
  String get actionUnlike => 'Quitar me gusta';

  @override
  String get actionSaveAlbum => 'Guardar álbum';

  @override
  String get actionSavePlaylist => 'Guardar playlist';

  @override
  String get actionUnsave => 'Quitar de la biblioteca';

  @override
  String get actionFollow => 'Seguir';

  @override
  String get actionFollowing => 'Siguiendo';

  @override
  String get actionMore => 'Más';

  @override
  String get actionBack => 'Atrás';

  @override
  String get actionClose => 'Cerrar';

  @override
  String get windowMinimize => 'Minimizar';

  @override
  String get windowMaximize => 'Maximizar';

  @override
  String get windowRestore => 'Restaurar';

  @override
  String get actionCancel => 'Cancelar';

  @override
  String get actionConfirm => 'Aceptar';

  @override
  String get actionClear => 'Limpiar';

  @override
  String get actionClearShort => 'Limpiar';

  @override
  String get actionRetry => 'Reintentar';

  @override
  String get actionOpen => 'Abrir';

  @override
  String get actionSave => 'Guardar';

  @override
  String get actionSaving => 'Guardando…';

  @override
  String get actionDone => 'Listo';

  @override
  String get actionApply => 'Aplicar';

  @override
  String get actionCopy => 'Copiar';

  @override
  String get actionReset => 'Restablecer';

  @override
  String get actionAdd => 'Añadir';

  @override
  String get actionSelect => 'Seleccionar';

  @override
  String get actionAll => 'Todo';

  @override
  String get actionCollapse => 'Contraer';

  @override
  String get actionExpandAllCategories => 'Todas las categorías';

  @override
  String get actionPrevPage => 'Página anterior';

  @override
  String get actionNextPage => 'Página siguiente';

  @override
  String get actionViewFullText => 'Leer más';

  @override
  String get actionShow => 'Mostrar';

  @override
  String get actionHide => 'Ocultar';

  @override
  String get actionReload => 'Recargar';

  @override
  String get actionInstall => 'Instalar';

  @override
  String get actionUpdate => 'Actualizar';

  @override
  String get actionUninstall => 'Desinstalar';

  @override
  String get actionEnable => 'Activar';

  @override
  String get actionSignIn => 'Iniciar sesión';

  @override
  String get actionSignOut => 'Cerrar sesión';

  @override
  String get actionManageSources => 'Gestionar fuentes';

  @override
  String get actionManagePlugins => 'Gestionar plugins';

  @override
  String get actionGoSearch => 'Ir a buscar';

  @override
  String get actionLoadMore => 'Cargar más';

  @override
  String get stateLoading => 'Cargando…';

  @override
  String get stateLoadingShort => 'Cargando…';

  @override
  String get stateLoadFailed => 'Error al cargar';

  @override
  String get stateCouldNotLoad => 'No se pudo cargar';

  @override
  String get stateSigningIn => 'Iniciando sesión…';

  @override
  String get stateSigningInShort => 'Iniciando…';

  @override
  String get stateSignedIn => 'Sesión iniciada';

  @override
  String get stateNotSignedIn => 'Sin iniciar sesión';

  @override
  String get stateNone => 'Ninguno';

  @override
  String get statePleaseSelect => 'Seleccionar';

  @override
  String get stateCopied => 'Copiado';

  @override
  String get stateSaved => 'Guardado';

  @override
  String stateSaveFailed(Object error) {
    return 'Error al guardar: $error';
  }

  @override
  String get miniShuffleOn => 'Aleatorio: activado';

  @override
  String get miniRepeatOn => 'Repetir todo';

  @override
  String get miniRepeatOne => 'Repetir una';

  @override
  String get miniRepeatOff => 'No repetir';

  @override
  String get miniPip => 'Ventana del reproductor mini';

  @override
  String get miniPipClose => 'Cerrar la ventana del reproductor mini';

  @override
  String get miniQueue => 'Cola de reproducción';

  @override
  String get miniOpenNowPlaying => 'Abrir reproducción actual';

  @override
  String get miniMute => 'Silenciar';

  @override
  String get npTitle => 'Reproduciendo';

  @override
  String get npComments => 'Comentarios';

  @override
  String get npSimilar => 'Similares';

  @override
  String npSimilarTo(Object title) {
    return 'Similares a $title';
  }

  @override
  String get npNoSimilar => 'No se encontraron canciones similares';

  @override
  String get npUpNext => 'A continuación';

  @override
  String get npQueueEmpty => 'No hay más canciones en la cola';

  @override
  String get npFromPrefix => 'De ';

  @override
  String get npViewAlbum => 'Ver álbum';

  @override
  String get npViewArtist => 'Ver artista';

  @override
  String get menuPlayNext => 'Reproducir a continuación';

  @override
  String get menuAddedNext => 'Se reproducirá a continuación';

  @override
  String get menuAddToQueue => 'Añadir a la cola';

  @override
  String get menuAddedToQueue => 'Añadido a la cola';

  @override
  String get menuAddToPlaylist => 'Añadir a playlist';

  @override
  String get menuCreatePlaylist => 'Nueva playlist';

  @override
  String get menuPlaylistNamePlaceholder => 'Nombre de la playlist';

  @override
  String get menuCreateAndAdd => 'Crear y añadir';

  @override
  String get menuPlaySimilar => 'Reproducir canciones similares';

  @override
  String get menuDislike => 'No me gusta';

  @override
  String get menuRemoveFromPlaylist => 'Quitar de la playlist';

  @override
  String get shortcutGroupPlayback => 'Reproducción';

  @override
  String get shortcutGroupUi => 'Interfaz';

  @override
  String get shortcutGroupMediaKeys => 'Teclas multimedia';

  @override
  String get shortcutPlayPause => 'Reproducir / Pausar';

  @override
  String get shortcutSpaceKey => 'Espacio';

  @override
  String get shortcutSeekForward => 'Avanzar 5 s';

  @override
  String get shortcutSeekBackward => 'Retroceder 5 s';

  @override
  String get shortcutVolumeUp => 'Subir volumen';

  @override
  String get shortcutVolumeDown => 'Bajar volumen';

  @override
  String get shortcutMute => 'Silenciar';

  @override
  String get shortcutRepeat => 'Modo de repetición';

  @override
  String get shortcutLikeCurrent => 'Me gusta a la canción actual';

  @override
  String get shortcutDismissOverlay => 'Cerrar reproducción / diálogo';

  @override
  String get shortcutBack => 'Atrás';

  @override
  String get shortcutForward => 'Adelante';

  @override
  String get shortcutSwitchTab => 'Cambiar pestaña lateral';

  @override
  String get shortcutKeyRangeTo => 'a';

  @override
  String get shortcutMediaKeysLabel =>
      'Teclas multimedia del teclado y auriculares';

  @override
  String get shortcutTypingHintMac => 'Al escribir, solo funcionan ⌘F y Esc';

  @override
  String get shortcutTypingHintOther =>
      'Al escribir, solo funcionan Ctrl+F y Esc';

  @override
  String get menuBarSettings => 'Ajustes…';

  @override
  String get menuBarView => 'Visualización';

  @override
  String get menuBarWindow => 'Ventana';

  @override
  String get swatchLilac => 'Lila';

  @override
  String get swatchSky => 'Cielo';

  @override
  String get swatchMint => 'Menta';

  @override
  String get swatchSun => 'Sol';

  @override
  String get swatchRose => 'Rosa';

  @override
  String get swatchFlame => 'Llama';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsShortcuts => 'Atajos';

  @override
  String get settingsPlugins => 'Plugins';

  @override
  String get settingsAbout => 'Acerca de';

  @override
  String get settingsAccount => '账号';

  @override
  String get settingsAppearance => 'Apariencia';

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
  String get settingsLyrics => 'Letras';

  @override
  String get settingsPlayback => 'Reproducción';

  @override
  String get settingsStorage => 'Almacenamiento';

  @override
  String get settingsAccentColor => 'Color de acento';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsLibraryDefaultPage => 'Página inicial de biblioteca';

  @override
  String get langSystem => 'Seguir al sistema';

  @override
  String get settingsMiniLyric =>
      'Mostrar siempre la letra en el minirreproductor';

  @override
  String get settingsKeepRunning =>
      'Seguir en segundo plano al cerrar la ventana';

  @override
  String get settingsTrackChangeNotification =>
      'Notificar al cambiar de canción';

  @override
  String get trayShowWindow => 'Mostrar ventana';

  @override
  String get trayQuit => 'Salir';

  @override
  String get settingsDynamicIsland => 'Isla dinámica';

  @override
  String get settingsDynamicIslandHint =>
      'Muestra lo que suena junto al notch en la parte superior de la pantalla; pasa el ratón para ver los controles';

  @override
  String aboutDownloadVersion(Object version) {
    return 'Descargar $version';
  }

  @override
  String get aboutChecking => 'Comprobando…';

  @override
  String get aboutCheckUpdate => 'Buscar actualizaciones';

  @override
  String aboutVersionPort(Object version) {
    return 'Versión $version (versión web/NAS)';
  }

  @override
  String get aboutSourcePort =>
      'Código fuente (versión web) · basado en YesPlayMusic';

  @override
  String get aboutAutoCheck => 'Buscar actualizaciones automáticamente';

  @override
  String get aboutAnalytics => 'Enviar estadísticas de uso anónimas';

  @override
  String get aboutSourceAndFeedback => 'Código fuente y comentarios';

  @override
  String aboutVersion(Object version) {
    return 'Versión $version';
  }

  @override
  String get aboutLogs => 'Registros';

  @override
  String get aboutLogsHint => 'Adjúntalos al informar un problema';

  @override
  String get aboutOpenFolder => 'Abrir carpeta';

  @override
  String get aboutOpen => 'Abrir';

  @override
  String updaterNewVersion(Object version) {
    return 'Nueva versión $version disponible';
  }

  @override
  String get updaterUpToDate => 'Tienes la última versión';

  @override
  String get updaterCheckFailed => 'Error al buscar actualizaciones';

  @override
  String storageClearTitle(Object size) {
    return '¿Borrar $size de caché?';
  }

  @override
  String get storageClearMessage =>
      'Se borrará toda la caché\ny se volverá a descargar cuando haga falta.';

  @override
  String storageCleared(Object size) {
    return 'Se borraron $size de caché';
  }

  @override
  String storageDiskTotal(Object total) {
    return '/ $total en total';
  }

  @override
  String storageFree(Object free) {
    return '$free libres';
  }

  @override
  String storageOther(Object size) {
    return 'Otros $size';
  }

  @override
  String storageLibrary(Object count, Object size) {
    return 'Biblioteca $count pistas · $size';
  }

  @override
  String storageAudio(Object size) {
    return 'Audio $size';
  }

  @override
  String storageImage(Object size) {
    return 'Imágenes $size';
  }

  @override
  String get storageClearing => 'Borrando…';

  @override
  String get storageClearCache => 'Borrar caché';

  @override
  String get sourceMusicSource => 'Fuente de música';

  @override
  String get sourceLocal => 'Música local';

  @override
  String get sourceLocalDesc => 'Reproduce archivos de audio de tu ordenador';

  @override
  String get sourceBuiltIn => 'Integrado';

  @override
  String get sourceInUse => 'En uso';

  @override
  String get sourceScanning => 'Escaneando…';

  @override
  String get sourceNoFolders => 'Sin carpetas añadidas';

  @override
  String sourceFolderAlbums(Object folders, Object albums) {
    return '$folders carpetas, $albums álbumes';
  }

  @override
  String get sourceAddFolderEllipsis => 'Añadir carpeta de música…';

  @override
  String get sourceAddFolder => 'Añadir carpeta';

  @override
  String get sourceAddMusicFolder => 'Añadir carpeta de música';

  @override
  String get sourceRescan => 'Reescanear';

  @override
  String get sourceMusicFolders => 'Carpetas de música';

  @override
  String get sourceNoFoldersAdded => 'Aún no se han añadido carpetas de música';

  @override
  String get sourceOpenInFileManager => 'Abrir en el gestor de archivos';

  @override
  String get sourceShowInFileManager => 'Mostrar en el gestor de archivos';

  @override
  String get sourceStopScanningFolder => 'Dejar de escanear esta carpeta';

  @override
  String sourceSwitchedTo(Object name) {
    return 'Cambiado a «$name»';
  }

  @override
  String get sourceFolderAlreadyScanned =>
      'Esta carpeta ya está incluida en el escaneo';

  @override
  String get sourceNoMusicFound => 'No se encontró música';

  @override
  String sourceScanningCount(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString canciones',
      one: '1 canción',
    );
    return 'Escaneando… $_temp0';
  }

  @override
  String sourceFoldersUnreadable(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron leer $countString carpetas y se omitieron',
      one: 'No se pudo leer 1 carpeta y se omitió',
    );
    return '$_temp0';
  }

  @override
  String get sourceFolderUnreadable => 'No se pudo leer, omitida';

  @override
  String get sourceCancelScan => 'Cancelar escaneo';

  @override
  String get sourceNotFound => 'Fuente de música no encontrada';

  @override
  String pluginsLoadedToast(Object count) {
    return '$count plugins cargados';
  }

  @override
  String get pluginFind => 'Buscar plugins';

  @override
  String get pluginInstallTitle => 'Instalar plugin';

  @override
  String get pluginTabInstalled => 'Instalados';

  @override
  String get pluginTabOfficial => 'Oficiales';

  @override
  String get pluginOpenDir => 'Abrir carpeta de plugins';

  @override
  String get pluginThirdPartyHint =>
      'Los plugins de terceros son mantenidos por sus respectivos autores';

  @override
  String get pluginDevDocs => 'Documentación de plugins ›';

  @override
  String get pluginComingSoon => 'Próximamente';

  @override
  String get pluginInstallFromLink => 'Instalar desde enlace';

  @override
  String get pluginInstallFromLinkHint =>
      'Repositorio de GitHub, Release o .zip';

  @override
  String pluginUninstallTitle(Object name) {
    return '¿Desinstalar «$name»?';
  }

  @override
  String get pluginUninstallMessage =>
      'Se eliminarán los ajustes y la sesión del plugin';

  @override
  String pluginUninstalled(Object name) {
    return '«$name» desinstalado';
  }

  @override
  String pluginUpdateAvailable(Object version) {
    return 'Actualización a $version';
  }

  @override
  String pluginNeedSetting(Object field) {
    return 'Requiere $field';
  }

  @override
  String pluginSignedInAs(Object name) {
    return 'Conectado como $name';
  }

  @override
  String pluginDisabledToast(Object name) {
    return '«$name» desactivado';
  }

  @override
  String pluginEnabledToast(Object name) {
    return '«$name» activado';
  }

  @override
  String get pluginHasUpdate => 'Actualización';

  @override
  String get pluginSignInAccount => 'Iniciar sesión';

  @override
  String get pluginSettingsEllipsis => 'Ajustes del plugin…';

  @override
  String get pluginDisable => 'Desactivar plugin';

  @override
  String get pluginReload => 'Recargar plugins';

  @override
  String get pluginUninstallEllipsis => 'Desinstalar plugin…';

  @override
  String get pluginDeleteEllipsis => 'Eliminar plugin…';

  @override
  String get pluginDisabledBadge => 'Desactivado';

  @override
  String get pluginNotLoadedBadge => 'No cargado';

  @override
  String get pluginNotLoadedStatus => 'El plugin no se cargó';

  @override
  String get pluginEmptyTitle => 'No hay plugins instalados';

  @override
  String get pluginEmptyHint => 'Compatible con enlaces de GitHub';

  @override
  String get pluginSettingsTitle => 'Ajustes del plugin';

  @override
  String get pluginTestConnection => 'Probar conexión';

  @override
  String get pluginTesting => 'Probando…';

  @override
  String get pluginTestOk => 'Conectado';

  @override
  String get pluginSectionAccount => 'Cuenta';

  @override
  String get pluginSectionCapabilities => 'Capacidades';

  @override
  String get pluginSectionPermissions => 'Permisos';

  @override
  String get pluginDisabledHint =>
      'El plugin está desactivado. Actívalo para aplicarlo';

  @override
  String get pluginUninstallBtn => 'Desinstalar plugin';

  @override
  String get pluginSignInSyncHint =>
      'Inicia sesión para sincronizar favoritos y playlists';

  @override
  String get pluginGetIt => 'Obtener ›';

  @override
  String pluginUpdatedToast(Object name) {
    return '«$name» actualizado';
  }

  @override
  String pluginInstalledToast(Object name) {
    return '«$name» instalado';
  }

  @override
  String pluginInstallFailed(Object error) {
    return 'Error al instalar: $error';
  }

  @override
  String get pluginInstallPrompt =>
      'Pega la URL de un repositorio de GitHub\no un enlace de descarga del plugin';

  @override
  String get pluginInstallPlaceholder => 'github.com/autor/repo';

  @override
  String get pluginInstallSupportHint =>
      'Admite repositorios de GitHub, Releases, plugin.json y enlaces .zip';

  @override
  String get pluginReading => 'Leyendo…';

  @override
  String get pluginNextStep => 'Siguiente';

  @override
  String get pluginInstallFromLocal =>
      'Instalar desde una carpeta del servidor…';

  @override
  String pluginPublishedAgo(Object ago) {
    return ', publicado $ago';
  }

  @override
  String get pluginLocalFolder => 'Carpeta local';

  @override
  String get pluginLatestCode => 'Último código';

  @override
  String pluginInstalledVersion(Object version) {
    return 'Instalado $version';
  }

  @override
  String get pluginPermissionsNeeded => 'Permisos necesarios';

  @override
  String get pluginPermNoNetwork => 'Sin acceso a la red';

  @override
  String get pluginPermNoNetworkDetail => 'No se conecta a ningún sitio web';

  @override
  String get pluginPermAnyWebsite => 'Cualquier sitio web';

  @override
  String get pluginPermAnyWebsiteDetail =>
      'Puede conectarse a cualquier sitio web';

  @override
  String get pluginPermAnyWebsiteFull => 'Puede acceder a cualquier sitio web';

  @override
  String get pluginPermNetwork => 'Acceso a la red';

  @override
  String get pluginPermSignInDetail =>
      'Abre una página de inicio de sesión y lee las cookies';

  @override
  String get pluginPermProcess => 'Ejecutar programas locales';

  @override
  String get pluginPermProcessBadge => 'Requiere permiso';

  @override
  String pluginPermProcessDetail(Object programs) {
    return '$programs. Desactivado por defecto; activable en ajustes del plugin';
  }

  @override
  String get pluginPermIpc => 'Conectar con aplicaciones locales';

  @override
  String pluginPermIpcDetail(Object names) {
    return 'Se comunica con otras aplicaciones de este equipo: $names';
  }

  @override
  String get pluginPermStorage => 'Guardar datos';

  @override
  String get pluginPermStorageDetail => 'Guarda ajustes, sesión y caché';

  @override
  String get pluginCapabilitiesProvided => 'Capacidades ofrecidas';

  @override
  String get pluginNavIconHint =>
      'Los elementos con icono se añaden a la barra lateral';

  @override
  String get pluginTrustHint => 'Instala solo plugins de fuentes de confianza';

  @override
  String get pluginInstalling => 'Instalando…';

  @override
  String get pluginYourServer => 'tu servidor configurado';

  @override
  String pluginCanAccessHosts(Object hosts) {
    return 'Accede a $hosts';
  }

  @override
  String pluginCanAccessHostsMore(Object hosts, Object count) {
    return 'Accede a $hosts ($count en total)';
  }

  @override
  String get pluginOnlyYourServer =>
      'Solo accede al servidor configurado en los ajustes';

  @override
  String pluginAndYourServer(Object hosts) {
    return '$hosts, y el servidor configurado en los ajustes';
  }

  @override
  String get pluginAnyProgram => 'Cualquier programa local';

  @override
  String get officialJellyfinDesc => 'Conectar a un servidor Jellyfin';

  @override
  String get officialPlexDesc => 'Conectar a Plex Media Server';

  @override
  String get officialSubsonicDesc =>
      'Conectar a Navidrome y otros servidores Subsonic';

  @override
  String get officialEmbyDesc => 'Conectar a un servidor Emby';

  @override
  String get officialLastfmDesc => 'Registra lo que escuchas en Last.fm';

  @override
  String get officialListenbrainzDesc =>
      'Registra en ListenBrainz o en un servidor propio';

  @override
  String get officialDiscordDesc => 'Muestra en Discord lo que escuchas';

  @override
  String get officialWebdavDesc =>
      'Reproduce música de servidores WebDAV como un NAS, Nextcloud u OpenList';

  @override
  String get capSuggest => 'Sugerencias';

  @override
  String get capLyrics => 'Letras';

  @override
  String get capPlaylist => 'Playlists';

  @override
  String get capEditPlaylist => 'Editar playlists';

  @override
  String get capFavorites => 'Favoritos';

  @override
  String get capAlbum => 'Álbumes';

  @override
  String get capArtist => 'Artistas';

  @override
  String get capRadio => 'Radio';

  @override
  String get capSimilar => 'Similares';

  @override
  String get capHistory => 'Historial';

  @override
  String get capScrobble => 'Scrobbling';

  @override
  String get capPlaybackStatus => 'Estado de reproducción';

  @override
  String get capDislike => 'No me interesa';

  @override
  String get capTrackMenu => 'Menú de canción';

  @override
  String get mcpPortRangeError => 'El puerto debe estar entre 1024 y 65535';

  @override
  String mcpPortUpdated(Object port) {
    return 'Puerto actualizado a $port';
  }

  @override
  String mcpCopiedLabel(Object label) {
    return '$label copiado';
  }

  @override
  String mcpRunning(Object url) {
    return 'En ejecución · $url';
  }

  @override
  String get mcpStopped => 'Detenido';

  @override
  String get mcpEnableLocal => 'Activar servidor MCP local';

  @override
  String get mcpEnableHint =>
      'Solo escucha en 127.0.0.1 para clientes de IA externos';

  @override
  String mcpSessions(Object count) {
    return '$count sesiones';
  }

  @override
  String get mcpListenPort => 'Puerto de escucha';

  @override
  String get mcpPortHint => 'Por defecto 18888 (Streamable HTTP)';

  @override
  String get mcpLazyMode => 'Modo carga diferida MCP';

  @override
  String mcpLazyHintOn(Object core, Object lazy) {
    return 'Expone inicialmente $core herramientas básicas + $lazy extendidas bajo demanda';
  }

  @override
  String mcpLazyHintOff(Object total) {
    return 'Expone las $total herramientas soportadas por la fuente actual';
  }

  @override
  String get mcpReadOnly => 'Modo seguro de solo lectura';

  @override
  String get mcpReadOnlyHint =>
      'Bloquea acciones de escritura como editar playlists, comentar o dar me gusta';

  @override
  String get mcpAuthSection => 'Autenticación';

  @override
  String get mcpRequireToken => 'Requerir Bearer Token';

  @override
  String get mcpRequireTokenHint =>
      'Los clientes deben enviar la cabecera Authorization: Bearer <token>';

  @override
  String get mcpHttpConfigTitle => 'Configuración de cliente (Streamable HTTP)';

  @override
  String get mcpHttpConfigDesc =>
      'Para clientes MCP HTTP como Antigravity, Cursor y Claude:';

  @override
  String get mcpCopyHttpConfig => 'Copiar config HTTP';

  @override
  String get mcpHttpConfigLabel => 'Configuración Streamable HTTP';

  @override
  String get mcpStdioConfigTitle =>
      'Configuración puente Stdio (autoactivación)';

  @override
  String get mcpStdioConfigDesc =>
      'Para clientes solo stdio; inicia la app en segundo plano automáticamente si está cerrada:';

  @override
  String get mcpCopyStdioConfig => 'Copiar config Stdio';

  @override
  String get mcpStdioConfigLabel => 'Configuración puente Stdio';

  @override
  String mcpPortStartFailed(Object port, Object error) {
    return 'Error al iniciar en el puerto $port: $error';
  }

  @override
  String get tabSongs => 'Canciones';

  @override
  String get tabAlbums => 'Álbumes';

  @override
  String get tabPlaylists => 'Playlists';

  @override
  String get tabArtists => 'Artistas';

  @override
  String get tabArtistSearch => 'Artistas';

  @override
  String get sortTitleAZ => 'Título A-Z';

  @override
  String get sortReleaseDate => 'Fecha de lanzamiento';

  @override
  String get sortDefault => 'Predeterminado';

  @override
  String get sortAlbumAZ => 'Álbum A-Z';

  @override
  String get libraryEmptyTitle => 'Tu biblioteca está vacía';

  @override
  String get libraryAddSource => 'Añadir fuente';

  @override
  String get libraryNoAlbums => 'Aún no hay álbumes';

  @override
  String get libraryNoSongs => 'Aún no hay canciones';

  @override
  String get libraryLiked => 'Canciones que me gustan';

  @override
  String get libraryNoPlaylists => 'Aún no hay playlists';

  @override
  String get libraryNoArtists => 'Aún no hay artistas';

  @override
  String get libraryEarlier => 'Anteriores';

  @override
  String get libraryCreatedByMe => 'Creadas por mí';

  @override
  String get libraryCollected => 'Guardadas';

  @override
  String countTracks(Object count) {
    return '$count canciones';
  }

  @override
  String countSongs(Object count) {
    return '$count canciones';
  }

  @override
  String countAlbums(Object count) {
    return '$count álbumes';
  }

  @override
  String countPlays(Object count) {
    return '$count reproducciones';
  }

  @override
  String countComments(Object count) {
    return '$count comentarios';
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
    return '$tracks canciones · $minutes min';
  }

  @override
  String get albumNotFound => 'Álbum no encontrado';

  @override
  String get albumKindAlbum => 'Álbum';

  @override
  String get albumKindSingle => 'Sencillo';

  @override
  String get albumKindCompilation => 'Recopilatorio';

  @override
  String get albumTracksTitle => 'Canciones';

  @override
  String albumReleasedIn(Object year) {
    return 'Publicado en $year';
  }

  @override
  String albumReleasedOn(Object date) {
    return 'Publicado el $date';
  }

  @override
  String artistFollowed(Object name) {
    return 'Siguiendo a $name';
  }

  @override
  String get artistUnfollowed => 'Dejaste de seguir';

  @override
  String get artistFollowFailed => 'No se pudo seguir, inténtalo más tarde';

  @override
  String get artistUnfollowFailed =>
      'No se pudo dejar de seguir, inténtalo más tarde';

  @override
  String get artistSimilar => 'Artistas similares';

  @override
  String artistHotTracksOf(Object name) {
    return 'Populares de $name';
  }

  @override
  String get artistLatestRelease => 'Último lanzamiento';

  @override
  String get artistHotTracks => 'Populares';

  @override
  String get artistSinglesAndEps => 'Sencillos y EP';

  @override
  String get playlistSearchPlaceholder => 'Buscar en la playlist';

  @override
  String get playlistColTitle => 'Título';

  @override
  String get playlistColAlbum => 'Álbum';

  @override
  String get playlistColAdded => 'Fecha añadida';

  @override
  String get playlistEmpty => 'No hay canciones en esta playlist';

  @override
  String playlistNoMatch(Object query) {
    return 'Sin resultados para «$query»';
  }

  @override
  String playlistTagCount(Object tag, Object count) {
    return '«$tag» tiene $count canciones';
  }

  @override
  String get searchPlaceholder =>
      'Buscar canciones, álbumes, artistas y playlists';

  @override
  String get searchUnsupported => 'Este plugin no admite búsqueda.';

  @override
  String get searchRecent => 'Búsquedas recientes';

  @override
  String get searchRecentResults => 'Resultados recientes';

  @override
  String get searchHot => 'Tendencias';

  @override
  String get searchRemoveHistory => 'Eliminar del historial';

  @override
  String get searchNoSongs => 'No se encontraron canciones';

  @override
  String get searchNoAlbums => 'No se encontraron álbumes';

  @override
  String get searchNoArtists => 'No se encontraron artistas';

  @override
  String get searchNoPlaylists => 'No se encontraron listas de reproducción';

  @override
  String searchNoResults(Object query) {
    return 'Sin resultados para «$query»';
  }

  @override
  String searchViewAllSongs(Object count) {
    return 'Ver las $count canciones';
  }

  @override
  String searchViewAllAlbums(Object count) {
    return 'Ver los $count álbumes';
  }

  @override
  String searchAllCount(Object count) {
    return 'Todo ($count)';
  }

  @override
  String searchQueueName(Object query) {
    return 'Buscar «$query»';
  }

  @override
  String searchMcpQueueName(Object query) {
    return 'Buscar: $query';
  }

  @override
  String get commentSortHot => 'Destacados';

  @override
  String get commentSortLatest => 'Recientes';

  @override
  String get commentWrite => 'Escribir comentario';

  @override
  String get commentEmpty => 'Aún no hay comentarios';

  @override
  String get commentLoadFailed => 'Error al cargar comentarios';

  @override
  String get commentLikeFailed => 'Error al dar me gusta';

  @override
  String get commentAnonymous => 'Anónimo';

  @override
  String get commentReply => 'Responder';

  @override
  String get commentPosted => 'Comentario publicado';

  @override
  String get commentReplyPosted => 'Respuesta publicada';

  @override
  String get commentPostFailed => 'Error al publicar';

  @override
  String get commentWriteTo => 'Comentar en';

  @override
  String get commentPosting => 'Publicando…';

  @override
  String get commentPost => 'Publicar';

  @override
  String get commentPlaceholder => 'Escribe un comentario…';

  @override
  String commentReplyPlaceholder(Object name) {
    return 'Responder a $name…';
  }

  @override
  String get profileLocalUnsupported =>
      'La música local no tiene página de perfil.';

  @override
  String profileSourceUnsupported(Object name) {
    return '«$name» no tiene página de perfil.';
  }

  @override
  String profileSignInHint(Object name) {
    return 'Inicia sesión en «$name» para ver tu perfil.';
  }

  @override
  String get profileTopArtists => 'Artistas más escuchados';

  @override
  String get profileMostPlayed => 'Más escuchadas';

  @override
  String get profileMyPlaylists => 'Mis playlists';

  @override
  String signOutConfirmTitle(Object name) {
    return '¿Cerrar sesión en «$name»?';
  }

  @override
  String get signOutConfirmMessage =>
      'Tu biblioteca, playlists y recomendaciones de esta fuente se ocultarán\nhasta que vuelvas a iniciar sesión.';

  @override
  String signInDialogTitle(Object name) {
    return 'Iniciar sesión en $name';
  }

  @override
  String get signInQrFailed => 'Error al generar el código QR';

  @override
  String get remoteNeedSignIn => 'Inicio de sesión requerido';

  @override
  String remoteErrorKind(Object kind) {
    return 'Error ($kind)';
  }

  @override
  String remotePluginMissing(Object id) {
    return 'El plugin $id no está cargado. Puedes recargarlo en Ajustes.';
  }

  @override
  String get remoteSwitchToLocalHint =>
      'Puedes volver a Música local en Ajustes';

  @override
  String get remoteNoDiscover =>
      'Este plugin no tiene página Explorar. Prueba la búsqueda.';

  @override
  String get remoteNoHome =>
      'Este plugin no tiene página de inicio. Prueba la búsqueda.';

  @override
  String get remoteNoContent => 'Nada por aquí todavía.';

  @override
  String get remotePlayAlbumFailed =>
      'No se pudo reproducir este álbum, inténtalo más tarde';

  @override
  String get greetingLateNight => 'Buenas noches';

  @override
  String get greetingMorning => 'Buenos días';

  @override
  String get greetingNoon => 'Buenas tardes';

  @override
  String get greetingAfternoon => 'Buenas tardes';

  @override
  String get greetingEvening => 'Buenas noches';

  @override
  String get localRecentlyAdded => 'Añadidos recientemente';

  @override
  String get localEmptyHint =>
      'Aún no hay canciones. Añade una carpeta de música en Ajustes';

  @override
  String get localArtistNotFound => 'Artista no encontrado';

  @override
  String get localFileMovedOrDeleted => 'El archivo se movió o eliminó';

  @override
  String get timeJustNow => 'Ahora mismo';

  @override
  String timeMinutesAgo(Object count) {
    return 'hace $count min';
  }

  @override
  String timeHoursAgo(Object count) {
    return 'hace $count h';
  }

  @override
  String timeDaysAgo(Object count) {
    return 'hace $count d';
  }

  @override
  String timeMonthsAgo(Object count) {
    return 'hace $count mes(es)';
  }

  @override
  String timeYearsAgo(Object count) {
    return 'hace $count año(s)';
  }

  @override
  String get timeToday => 'Hoy';

  @override
  String get timeYesterday => 'Ayer';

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
    return 'Sesión iniciada: $name';
  }

  @override
  String get toastPipBlocked =>
      'No se pudo abrir la ventana mini: permite las ventanas emergentes';

  @override
  String get toastNotSignedIn => 'Sin iniciar sesión';

  @override
  String get toastSignOutFailed => 'Error al cerrar sesión';

  @override
  String get toastPlayAlbumFailed => 'No se pudo reproducir este álbum';

  @override
  String get toastPlayPlaylistFailed => 'No se pudo reproducir esta playlist';

  @override
  String toastPlaybackError(Object error) {
    return 'Error de reproducción: $error';
  }

  @override
  String toastCannotPlayTrack(Object title) {
    return 'No se puede reproducir «$title»';
  }

  @override
  String toastStationEmpty(Object name) {
    return 'No hay canciones en $name';
  }

  @override
  String toastStationOpenFailed(Object name) {
    return 'No se pudo abrir $name';
  }

  @override
  String toastAddedToPlaylist(Object name) {
    return 'Añadido a «$name»';
  }

  @override
  String toastAddToPlaylistFailed(Object name) {
    return 'No se pudo añadir a «$name»';
  }

  @override
  String toastPlaylistCreated(Object name) {
    return 'Playlist «$name» creada';
  }

  @override
  String get toastCreatePlaylistFailed => 'No se pudo crear la playlist';

  @override
  String get toastRemovedFromPlaylist => 'Quitado de la playlist';

  @override
  String get toastRemoveFromPlaylistFailed =>
      'No se pudo quitar de la playlist';

  @override
  String get toastNoSimilarFound => 'No se encontraron canciones similares';

  @override
  String toastSimilarQueueName(Object title) {
    return 'Similares a «$title»';
  }

  @override
  String get toastFindSimilarFailed =>
      'No se pudieron buscar canciones similares';

  @override
  String toastActionFailed(Object title) {
    return '«$title» falló';
  }

  @override
  String get toastDisliked => 'Recomendaremos menos canciones como esta';

  @override
  String toastDislikeFailed(Object name) {
    return 'No se pudo avisar a $name';
  }

  @override
  String get toastLikeFailed => 'No se pudo dar me gusta';

  @override
  String get toastUnlikeFailed => 'No se pudo quitar me gusta';

  @override
  String get toastSaveAlbumFailed => 'No se pudo guardar este álbum';

  @override
  String get toastUnsaveAlbumFailed => 'No se pudo quitar este álbum';

  @override
  String toastAlbumSaved(Object title) {
    return '«$title» guardado';
  }

  @override
  String get toastAlbumUnsaved => 'Quitado de la biblioteca';

  @override
  String get toastCoverFetched => '封面已更新';

  @override
  String get toastCoverNotFound => '未找到匹配封面';

  @override
  String get toastCoverPickNeeded => '请在服务端文件系统选择图片，然后通过 API 调用设置';

  @override
  String get toastSavePlaylistFailed => 'No se pudo guardar esta playlist';

  @override
  String get toastUnsavePlaylistFailed => 'No se pudo quitar esta playlist';

  @override
  String toastPlaylistSaved(Object title) {
    return '«$title» guardada';
  }

  @override
  String get toastPlaylistUnsaved => 'Quitada de la biblioteca';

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
    return 'El id $id ya está en uso';
  }

  @override
  String pluginErrMinAppVersion(Object required, Object current) {
    return 'Requiere YesPlayMusic $required o superior (actual: $current)';
  }

  @override
  String get pluginErrEmptyLink => 'Introduce un enlace';

  @override
  String get pluginErrInvalidLink => 'Enlace no reconocido';

  @override
  String pluginErrDownloadNetwork(Object error) {
    return 'Error de descarga, comprueba tu red: $error';
  }

  @override
  String pluginErrRepoNotFound(Object slug) {
    return 'Repositorio de GitHub $slug no encontrado';
  }

  @override
  String pluginErrNoManifestInPath(Object path) {
    return 'No hay plugin.json en $path';
  }

  @override
  String get pluginErrNoManifestInLink =>
      'No se encontró plugin.json en este enlace';

  @override
  String pluginErrMissingEntry(Object file) {
    return 'Falta el archivo de entrada $file';
  }

  @override
  String pluginErrNotFoundUrl(Object url) {
    return 'No encontrado: $url';
  }

  @override
  String get pluginErrGithubRateLimit =>
      'GitHub rechazó temporalmente la solicitud (límite alcanzado). Inténtalo más tarde';

  @override
  String pluginErrDownloadHttp(Object code) {
    return 'Error de descarga: HTTP $code';
  }

  @override
  String get pluginErrNonPublicUrl =>
      'Link must not point to localhost, private networks or reserved addresses';

  @override
  String get pluginErrTooLarge => 'Plugin demasiado grande (más de 50 MB)';

  @override
  String get pluginErrInvalidZip =>
      'El archivo descargado no es un .zip válido';

  @override
  String pluginErrManifestJson(Object error) {
    return 'plugin.json no es un JSON válido: $error';
  }

  @override
  String get pluginErrManifestObject => 'plugin.json debe ser un objeto JSON';

  @override
  String pluginErrManifestIdChars(Object id) {
    return 'id \"$id\" solo puede usar minúsculas, dígitos y . _ -';
  }

  @override
  String get pluginErrManifestIdLocal => 'id \"local\" está reservado';

  @override
  String get pluginErrManifestNoName => 'Falta name';

  @override
  String pluginErrManifestMain(Object file) {
    return 'main \"$file\" debe ser un archivo .js dentro de la carpeta del plugin';
  }

  @override
  String pluginErrManifestIcon(Object file) {
    return 'icon \"$file\" debe ser un archivo png, jpg o webp dentro de la carpeta del plugin';
  }

  @override
  String pluginErrStopped(Object name) {
    return '$name se ha detenido';
  }

  @override
  String pluginErrNoManifestDir(Object dir) {
    return '$dir: falta plugin.json';
  }

  @override
  String pluginErrMinVersionSimple(Object name, Object version) {
    return '$name requiere YesPlayMusic $version o superior';
  }

  @override
  String pluginErrProcessExited(Object name) {
    return '$name: el proceso del plugin se cerró inesperadamente';
  }

  @override
  String pluginErrNotObject(Object name, Object op) {
    return '$name.$op no devolvió un objeto';
  }

  @override
  String pluginErrNotArray(Object name, Object op) {
    return '$name.$op no devolvió un array';
  }

  @override
  String pluginErrInvalidStreamUrl(Object name) {
    return '$name devolvió una URL de reproducción no válida';
  }

  @override
  String pluginErrDuplicateId(Object id) {
    return 'id de plugin duplicado: $id';
  }

  @override
  String pluginErrTimeoutDisabled(Object seconds) {
    return 'El plugin no respondió en $seconds s y se desactivó';
  }

  @override
  String get pluginErrOomDisabled =>
      'El plugin se quedó sin memoria y se desactivó';

  @override
  String get pluginErrLoadTimeout => 'Tiempo de carga agotado';

  @override
  String pluginErrOpTimeout(Object op, Object seconds) {
    return 'Tiempo agotado para $op ($seconds s)';
  }

  @override
  String get pluginErrClosed => 'El plugin está cerrado';

  @override
  String sourceErrUnsupported(Object name, Object op) {
    return '$name no admite $op';
  }

  @override
  String sourceErrNotFound(Object source) {
    return 'No se encontró la fuente $source';
  }

  @override
  String get actionReplace => 'Reemplazar';

  @override
  String pluginIdConflict(Object name, Object source) {
    return '«$name» ya está instalado desde $source, otro origen con el mismo id. Al reemplazarlo se borran sus ajustes, su sesión y los permisos concedidos.';
  }

  @override
  String pluginIdConflictUnknown(Object name) {
    return '«$name» ya está instalado con el mismo id, pero no se puede confirmar que venga del mismo origen. Al reemplazarlo se borran sus ajustes, su sesión y los permisos concedidos.';
  }

  @override
  String get pluginCheckUpdate => 'Buscar actualizaciones';

  @override
  String pluginUpToDate(Object name) {
    return '«$name» está actualizado';
  }

  @override
  String pluginUpdateFoundToast(Object name, Object version) {
    return '«$name» se puede actualizar a $version';
  }

  @override
  String pluginUpdateCheckFailed(Object error) {
    return 'No se pudieron buscar actualizaciones: $error';
  }

  @override
  String get pluginSectionUpdates => 'Actualizaciones';

  @override
  String get pluginAutoUpdate => 'Actualizar automáticamente';

  @override
  String get pluginAutoUpdateDetail =>
      'Instala las versiones nuevas en segundo plano. Las versiones que piden permisos nuevos siguen necesitando tu confirmación.';

  @override
  String get pluginAutoUpdateUnsupported =>
      'Solo disponible para plugins instalados desde GitHub o que indiquen un repositorio de GitHub en plugin.json.';

  @override
  String pluginAutoUpdatedToast(Object name, Object version) {
    return '«$name» se actualizó a $version';
  }

  @override
  String get settingsReplayGain => 'Normalización de volumen';

  @override
  String get settingsReplayGainHint =>
      'Reproduce todas las canciones al mismo volumen';

  @override
  String get gainModeOff => 'Desactivada';

  @override
  String get gainModeTrack => 'Por canción';

  @override
  String get gainModeAlbum => 'Por álbum';

  @override
  String get gainModeSmart => 'Inteligente';

  @override
  String get gainModeOffInfo => 'Las canciones suenan a su volumen original.';

  @override
  String get gainModeTrackInfo =>
      'Cada canción se ajusta a un volumen similar. Ideal para el modo aleatorio o listas con canciones de distintos álbumes.';

  @override
  String get gainModeAlbumInfo =>
      'Todo el álbum se ajusta a la vez, así se mantiene el contraste de volumen entre sus canciones. Ideal para escuchar álbumes completos.';

  @override
  String get gainModeSmartInfo =>
      'Usa «Por álbum» al reproducir un álbum en orden y «Por canción» en los demás casos (aleatorio, listas, radio).';

  @override
  String get gainModeNote =>
      'Requiere etiquetas ReplayGain en el archivo o datos de volumen del plugin. Las canciones sin ninguno no se ajustan.';

  @override
  String get settingsEqualizer => 'Ecualizador';

  @override
  String get eqPresetFlat => 'Plano';

  @override
  String get eqPresetPop => 'Pop';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetVocal => 'Voz';

  @override
  String get eqPresetBassBoost => 'Más graves';

  @override
  String get eqPresetTrebleBoost => 'Más agudos';

  @override
  String get eqPresetClassical => 'Clásica';

  @override
  String get eqPresetJazz => 'Jazz';

  @override
  String get eqPresetElectronic => 'Electrónica';

  @override
  String get eqPresetCustom => 'Personal';

  @override
  String get sleepTimer => 'Temporizador';

  @override
  String sleepMinutes(Object n) {
    return '$n min';
  }

  @override
  String get sleepCustom => 'Personalizado…';

  @override
  String get sleepAfterTrack => 'Al terminar esta canción';

  @override
  String get sleepOff => 'Desactivar temporizador';

  @override
  String sleepLeft(Object time) {
    return 'Quedan $time';
  }

  @override
  String get sleepCustomTitle => 'Detener la reproducción en';

  @override
  String get sleepCustomPlaceholder => 'Minutos';

  @override
  String get sleepCustomAction => 'Iniciar';

  @override
  String toastSleepIn(Object n) {
    return 'La reproducción se detendrá en $n min';
  }

  @override
  String get toastSleepAfterTrack =>
      'La reproducción se detendrá tras esta canción';

  @override
  String get toastSleepOff => 'Temporizador desactivado';

  @override
  String get shortcutEnableGlobal => 'Activar atajos globales';

  @override
  String get shortcutResetDefaults => 'Restablecer';

  @override
  String get shortcutColumnAction => 'Acción';

  @override
  String get shortcutScopeApp => 'En la app';

  @override
  String get shortcutScopeGlobal => 'Global';

  @override
  String get shortcutUnset => 'Sin asignar';

  @override
  String get shortcutOpenSearch => 'Abrir búsqueda';

  @override
  String get shortcutModifiers => 'Modificadores';

  @override
  String get shortcutMainKey => 'Tecla';

  @override
  String get shortcutMoreKeys => 'Más teclas';

  @override
  String get shortcutCommonKeys => 'Teclas comunes';

  @override
  String get shortcutClear => 'Borrar';

  @override
  String get shortcutReplace => 'Reemplazar';

  @override
  String shortcutConflictUsedBy(Object action) {
    return 'Usado por «$action»';
  }

  @override
  String storageCover(Object size) {
    return 'Portadas $size';
  }

  @override
  String get pluginAccountAdminOnly =>
      'Las cuentas de los plugins las administra el administrador del NAS.';

  @override
  String get syncConflictTitle => 'Conflicto de sincronización';

  @override
  String get syncConflictNotice =>
      'Otro dispositivo modificó este documento. Se conservó el borrador del navegador. Revísalo en Ajustes → General.';

  @override
  String get syncKeepLocal => 'Conservar versión del navegador';

  @override
  String get pluginPermLocalLibrary => 'Leer la biblioteca musical del NAS';

  @override
  String get pluginPermLocalLibraryInstall =>
      'Desactivado por defecto. Concede acceso en los ajustes del complemento tras instalarlo.';

  @override
  String get pluginPermLocalLibraryDetail =>
      'Permite mostrar y reproducir canciones indexadas sin acceso a archivos ni a la terminal.';
}
