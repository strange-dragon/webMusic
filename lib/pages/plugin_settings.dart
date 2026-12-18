// Plugin settings dialog (Sketch final "v31 / 设置 · 插件 · 设置弹窗"):
// account, items declared in settings in plugin.json, permissions, uninstall at the bottom left.
// When the plugin exports testConnection, a Test Connection button below the settings tries the unsaved values.
//
// Setting types are text, password, boolean, select; values are all strings, booleans stored as
// "true"/"". Settings and execution grants live on the NAS; this dialog only
// edits them for administrators.

import 'package:flutter/widgets.dart';

import '../backend/api.dart';
import '../l10n/l10n.dart';
import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart';
import '../plugin/plugin_source.dart';
import '../state.dart';
import '../system.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart';
import 'plugin_ui.dart';

/// Opens plugin settings. [running] is the running plugin; pass null for disabled plugins.
void showPluginSettings(
  BuildContext context,
  PluginManifest manifest,
  String dir, {
  PluginSource? running,
}) {
  showPluginDialog(
    context,
    width: 560,
    builder: (close) => _PluginSettings(
      manifest: manifest,
      dir: dir,
      running: running,
      onClose: close,
    ),
  );
}

class _PluginSettings extends StatefulWidget {
  const _PluginSettings({
    required this.manifest,
    required this.dir,
    required this.running,
    required this.onClose,
  });
  final PluginManifest manifest;
  final String dir;
  final PluginSource? running;
  final VoidCallback onClose;

  @override
  State<_PluginSettings> createState() => _PluginSettingsState();
}

class _PluginSettingsState extends State<_PluginSettings> {
  PluginManifest get _mf => widget.manifest;
  late final List<m.Setting> _items = _mf.info.settings
      .where((s) => s.key.isNotEmpty)
      .toList();
  late Map<String, String> _saved;
  late Map<String, String> _values;
  late Map<String, TextEditingController> _text;
  late Map<String, FocusNode> _focus;
  final Set<String> _shown = {}; // password fields shown in plain text
  // Disabled plugins aren't running; see what they provide from the exports in the source
  late final Set<String> _ops =
      widget.running?.ops ?? const <String>{};
  bool get _canManage => Api.instance.user?.isAdmin ?? false;
  late bool _programs;
  late bool _savedPrograms;
  bool _localLibrary = false;
  bool _savedLocalLibrary = false;
  String get _localLibraryPermission =>
      '/api/plugins/${Uri.encodeComponent(_mf.id)}/local-library-permission';
  late final bool _updatable = context.appRead.canCheckPluginUpdate(_mf.id);
  late bool _autoUpdate = context.appRead.autoUpdatePlugins.contains(_mf.id);
  bool _loadingSettings = false;
  bool _serverSettingsLoaded = false;
  var _saving = false;

  // Test Connection: in progress, and the result (the success / failure message).
  var _testing = false;
  bool? _testOk;
  String _testText = '';

  static bool _isText(m.Setting s) =>
      s.type != 'boolean' && !(s.type == 'select' && s.options.isNotEmpty);

  Map<String, String> _readSaved() {
    final running = widget.running;
    if (running == null) return {};
    return {
      for (final setting in _items)
        setting.key: running.setting(setting.key),
    };
  }

  Map<String, String> _defaultValues(Map<String, String> saved) => {
    for (final setting in _items)
      setting.key: saved[setting.key] ?? setting.defaultValue,
  };

  @override
  void initState() {
    super.initState();
    _saved = _readSaved();
    _values = _defaultValues(_saved);
    _text = {
      for (final setting in _items)
        if (_isText(setting))
          setting.key: TextEditingController(text: _values[setting.key]),
    };
    _focus = {
      for (final setting in _items)
        if (_isText(setting)) setting.key: FocusNode(),
    };
    _programs = widget.running?.allowPrograms ?? false;
    _savedPrograms = _programs;
    _serverSettingsLoaded = !_canManage ||
        (_items.isEmpty && _mf.process.isEmpty && !_mf.localLibrary);
    if (_canManage && !_serverSettingsLoaded) {
      _loadServerSettings();
    }
  }

  Future<void> _loadServerSettings() async {
    setState(() => _loadingSettings = true);
    try {
      final values = _items.isEmpty
          ? const <String, String>{}
          : await Api.instance.pluginSettings(_mf.id);
      final programs = _mf.process.isEmpty
          ? false
          : await Api.instance.pluginProcessPermission(_mf.id);
      final localLibrary = _mf.localLibrary &&
          (await Api.instance.getJson(_localLibraryPermission))['enabled'] == true;
      if (!mounted) return;
      setState(() {
        _localLibrary = _savedLocalLibrary = localLibrary;
        _saved = values;
        _values = _defaultValues(values);
        _programs = programs;
        _savedPrograms = programs;
        for (final entry in _text.entries) {
          entry.value.text = _values[entry.key] ?? '';
        }
        _serverSettingsLoaded = true;
        _loadingSettings = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingSettings = false);
      showToast('读取 NAS 插件设置失败：$e');
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_canManage && !_serverSettingsLoaded) {
      showToast('NAS 插件配置尚未成功读取，不能保存');
      return;
    }
    setState(() => _saving = true);
    final app = context.appRead;
    final values = _formValues;
    try {
      final r = widget.running;
      if (_canManage && r != null) {
        await app.setPluginSettings(r, values);
      } else if (_canManage) {
        for (final setting in _items) {
          final value = values[setting.key] ?? '';
          if (value != (_saved[setting.key] ?? setting.defaultValue)) {
            await Api.instance.setPluginSetting(_mf.id, setting.key, value);
          }
        }
      }
      if (_canManage && _programs != _savedPrograms) {
        await app.setAllowPrograms(_mf.id, _programs);
      }
      if (_canManage && _localLibrary != _savedLocalLibrary) {
        await Api.instance.postJson(_localLibraryPermission, {'enabled': _localLibrary});
        await app.loadPlugins();
      }
      if (_autoUpdate != app.autoUpdatePlugins.contains(_mf.id)) {
        app.setAutoUpdatePlugin(_mf.id, _autoUpdate);
      }
      showToast(L.stateSaved);
      widget.onClose();
    } catch (e) {
      showToast(L.stateSaveFailed('$e'));
      if (mounted) setState(() => _saving = false);
    }
  }

  Map<String, String> get _formValues => {
    ..._values,
    for (final e in _text.entries) e.key: e.value.text.trim(),
  };

  Future<void> _test() async {
    final r = widget.running;
    if (r == null || _testing) return;
    setState(() {
      _testing = true;
      _testOk = null;
    });
    bool ok;
    String text;
    try {
      final msg = await r.testConnection(_formValues);
      ok = true;
      text = msg.isEmpty ? L.pluginTestOk : msg;
    } on SourceError catch (e) {
      ok = false;
      text = e.reason.isEmpty ? e.kind.name : e.reason;
    } catch (e) {
      ok = false;
      text = '$e';
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = ok;
      _testText = text;
    });
  }

  Widget _testRow() {
    final l = context.l10n;
    final ok = _testOk;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Btn(
          label: _testing ? l.pluginTesting : l.pluginTestConnection,
          icon: 'link',
          size: BtnSize.s,
          enabled: !_testing,
          onTap: _test,
        ),
        if (ok != null && !_testing) ...[
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Ico(
              ok ? 'check-circle' : 'warning',
              size: 16,
              color: ok ? P.ink : errorColor,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: tx(
                _testText,
                13,
                w: w500,
                c: ok ? P.ink : errorColor,
                lines: 4,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _uninstall() async {
    final app = context.appRead;
    final l = context.l10n;
    // This context is gone once the dialog closes, so the confirmation hangs on the root Overlay
    final root = Overlay.of(context, rootOverlay: true).context;
    widget.onClose();
    final name = pluginTr(widget.dir, _mf.info.name);
    final ok = await confirmAction(
      root,
      icon: 'trash',
      title: l.pluginUninstallTitle(name),
      message: l.pluginUninstallMessage,
      action: l.actionUninstall,
      danger: true,
    );
    if (!ok) return;
    await app.uninstallPlugin(_mf.id, widget.dir);
    showToast(L.pluginUninstalled(name));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final r = widget.running;
    final isCurrent = app.sourceId == _mf.id;
    final hasForm =
        _items.isNotEmpty || _mf.process.isNotEmpty || _mf.player.isNotEmpty || _updatable;
    final caps = capabilityLabels(_ops, l);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
          child: PluginDialogHeader(
            manifest: _mf,
            dir: widget.dir,
            onClose: widget.onClose,
            badges: [if (isCurrent) UiBadge(l.sourceInUse, accented: true)],
          ),
        ),
        Flexible(
          child: ScrollEdgeFade(
            fadeEnd: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (r != null && r.can(Op.signIn)) ...[
                    sectionLabel(l.pluginSectionAccount),
                    const SizedBox(height: 10),
                    _account(app, r),
                    const SizedBox(height: 28),
                  ],
                  if (_items.isNotEmpty && _canManage) ...[
                    sectionLabel(l.pluginSettingsTitle),
                    for (final s in _items) ...[
                      const SizedBox(height: 16),
                      _item(s),
                    ],
                    if (r != null && r.can(Op.testConnection)) ...[
                      const SizedBox(height: 16),
                      _testRow(),
                    ],
                    const SizedBox(height: 28),
                  ],
                  if (caps.isNotEmpty ||
                      navTitles(_mf, dir: widget.dir).isNotEmpty) ...[
                    sectionLabel(l.pluginSectionCapabilities),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in caps) InfoChip(c),
                        for (final n in navTitles(_mf, dir: widget.dir))
                          InfoChip(n, icon: 'sidebar'),
                      ],
                    ),
                    const SizedBox(height: 28),
                  ],
                  sectionLabel(l.pluginSectionPermissions),
                  const SizedBox(height: 12),
                  PermRow(
                    icon: 'globe',
                    title: l.pluginPermNetwork,
                    detail: hostsText(_mf, l10n: l),
                  ),
                  if (_mf.process.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    PermRow(
                      icon: 'terminal',
                      title: l.pluginPermProcess,
                      detail: programsText(_mf.process, l),
                      trailing: Toggle(
                        value: _programs,
                        onChanged: _canManage && _serverSettingsLoaded
                            ? (v) => setState(() => _programs = v)
                            : null,
                      ),
                    ),
                  ],
                  if (_mf.localLibrary && _canManage) ...[
                    const SizedBox(height: 16),
                    PermRow(
                      icon: 'music',
                      title: l.pluginPermLocalLibrary,
                      detail: l.pluginPermLocalLibraryDetail,
                      trailing: Toggle(
                        value: _localLibrary,
                        onChanged: _serverSettingsLoaded
                            ? (v) => setState(() => _localLibrary = v)
                            : null,
                      ),
                    ),
                  ],
                  if (_mf.player.contains('state')) ...[
                    const SizedBox(height: 16),
                    PermRow(
                      icon: 'music',
                      title: '读取播放状态',
                      detail: '可读取当前曲目、播放/暂停状态和播放进度。',
                    ),
                  ],
                  if (_mf.player.contains('lyrics')) ...[
                    const SizedBox(height: 16),
                    PermRow(
                      icon: 'align-left',
                      title: '读取当前歌词',
                      detail: '可读取当前曲目的歌词与翻译。',
                    ),
                  ],
                  const SizedBox(height: 28),
                  sectionLabel(l.pluginSectionUpdates),
                  const SizedBox(height: 12),
                  PermRow(
                    icon: 'download',
                    title: l.pluginAutoUpdate,
                    detail: _updatable
                        ? l.pluginAutoUpdateDetail
                        : l.pluginAutoUpdateUnsupported,
                    trailing: Toggle(
                      value: _updatable && _autoUpdate,
                      onChanged: _updatable
                          ? (v) => setState(() => _autoUpdate = v)
                          : null,
                    ),
                  ),
                  if (!_canManage || r == null) ...[
                    const SizedBox(height: 20),
                    tx(
                      _canManage
                          ? (_loadingSettings
                              ? '正在读取 NAS 上的插件配置…'
                              : _serverSettingsLoaded
                                  ? '插件在 NAS 上共享运行；本浏览器禁用插件不会影响服务端配置。'
                                  : '无法读取 NAS 插件配置，保存操作已禁用。')
                          : '插件设置和安装由 NAS 管理员统一管理。',
                      12,
                      w: w500,
                      c: P.faint,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Container(height: 1, color: P.dark ? wa(0.06) : P.line),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 24, 32, 32),
          child: Row(
            children: [
              if (_canManage)
                DangerTextBtn(
                  label: l.pluginUninstallBtn,
                  icon: 'trash',
                  onTap: _uninstall,
                ),
              const Spacer(),
              if ((_canManage && hasForm) || _updatable) ...[
                SizedBox(
                  width: 96,
                  child: Btn(
                    label: l.actionCancel,
                    size: BtnSize.l,
                    expand: true,
                    onTap: widget.onClose,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 96,
                  child: Btn(
                    label: _saving ? l.actionSaving : l.actionSave,
                    size: BtnSize.l,
                    kind: BtnKind.primary,
                    expand: true,
                    enabled: !_saving &&
                        (!_canManage || _serverSettingsLoaded),
                    onTap: _save,
                  ),
                ),
              ] else
                SizedBox(
                  width: 96,
                  child: Btn(
                    label: l.actionDone,
                    size: BtnSize.l,
                    kind: BtnKind.primary,
                    expand: true,
                    onTap: widget.onClose,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _account(AppState app, PluginSource s) {
    final account = app.accounts[s.id];
    final signingIn = app.signingIn.contains(s.id);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: squircle(20, color: P.dark ? wa(0.08) : ba(0.05)),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: P.dark ? wa(0.12) : ba(0.08),
            ),
            child: Ico('user', size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tx(account?.name ?? context.l10n.stateNotSignedIn, 14, w: w600),
                const SizedBox(height: 2),
                tx(
                  account == null
                      ? context.l10n.pluginSignInSyncHint
                      : context.l10n.stateSignedIn,
                  12,
                  w: w500,
                  c: P.faint,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (!_canManage)
            SizedBox(
              width: 132,
              child: tx(
                context.l10n.pluginAccountAdminOnly,
                11,
                w: w500,
                c: P.faint,
                lines: 2,
                align: TextAlign.end,
              ),
            )
          else if (signingIn)
            tx(context.l10n.stateSigningInShort, 12, w: w600, c: P.faint)
          else
            Btn(
              label: account == null
                  ? context.l10n.actionSignIn
                  : context.l10n.actionSignOut,
              size: BtnSize.s,
              onTap: () {
                if (account == null) {
                  widget.onClose();
                  app.signIn(s);
                } else {
                  confirmSignOut(context, s);
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _item(m.Setting s) {
    final label = s.label.isEmpty ? s.key : pluginTr(widget.dir, s.label);
    final help = s.help.isEmpty
        ? null
        : tx(
            pluginTr(widget.dir, s.help),
            12,
            w: w500,
            c: P.faint,
            lines: 3,
            h: 1.5,
          );
    if (s.type == 'boolean') {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tx(label, 14, w: w500),
                if (help != null) ...[const SizedBox(height: 2), help],
              ],
            ),
          ),
          const SizedBox(width: 16),
          Toggle(
            value: _values[s.key] == 'true',
            onChanged: _canManage
                ? (v) => setState(() => _values[s.key] = v ? 'true' : '')
                : null,
          ),
        ],
      );
    }
    if (!_isText(s)) {
      final cur = s.options.where((o) => o.value == _values[s.key]).firstOrNull;
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tx(label, 14, w: w500),
                if (help != null) ...[const SizedBox(height: 2), help],
              ],
            ),
          ),
          const SizedBox(width: 16),
          Builder(
            builder: (ctx) => Tap(
              onTap: _canManage ? () => menuBelow(
                ctx,
                MenuSpec(
                  groups: [
                    [
                      for (final o in s.options)
                        MenuItem(
                          '',
                          o.label.isEmpty
                              ? o.value
                              : pluginTr(widget.dir, o.label),
                          checked: o.value == _values[s.key],
                          onTap: () => setState(() => _values[s.key] = o.value),
                        ),
                    ],
                  ],
                ),
              ) : null,
              builder: (_, h, _) => AnimatedContainer(
                duration: fast,
                width: 160,
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: squircle(
                  20,
                  color: P.dark
                      ? (h ? wa(0.12) : wa(0.08))
                      : (h ? ba(0.10) : ba(0.06)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: tx(
                        cur == null
                            ? context.l10n.statePleaseSelect
                            : (cur.label.isEmpty
                                  ? cur.value
                                  : pluginTr(widget.dir, cur.label)),
                        14,
                        w: w500,
                        c: cur == null ? P.faint : P.ink,
                      ),
                    ),
                    Ico('chevron-down', size: 16, color: P.muted),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    final secret = s.type == 'password';
    final shown = _shown.contains(s.key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: tx(label, 13, w: w500, c: P.muted),
            ),
            if (s.link.isNotEmpty)
              Tap(
                onTap: () => openExternal(s.link),
                builder: (_, h, _) => tx(
                  context.l10n.pluginGetIt,
                  13,
                  w: w600,
                  c: h ? P.ink : accent,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FieldShell(
          focus: _focus[s.key]!,
          child: Row(
            children: [
              Expanded(
                child: EditableText(
                  controller: _text[s.key]!,
                  focusNode: _focus[s.key]!,
                  readOnly: !_canManage,
                  obscureText: secret && !shown,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: ts(14, w: w500, c: P.ink),
                  cursorColor: accent,
                  backgroundCursorColor: P.muted,
                  selectionColor: accent.withValues(alpha: 0.35),
                  cursorWidth: 2,
                  cursorRadius: const Radius.circular(1),
                  onSubmitted: (_) => _save(),
                ),
              ),
              if (secret) ...[
                const SizedBox(width: 8),
                Tap(
                  tip: shown
                      ? context.l10n.actionHide
                      : context.l10n.actionShow,
                  onTap: () => setState(
                    () => shown ? _shown.remove(s.key) : _shown.add(s.key),
                  ),
                  builder: (_, h, _) => Ico(
                    shown ? 'eye-off' : 'eye',
                    size: 16,
                    color: h ? P.ink : P.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (help != null) ...[const SizedBox(height: 6), help],
      ],
    );
  }
}
