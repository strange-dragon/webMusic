import 'package:flutter/widgets.dart';

import '../backend/api.dart';
import '../backend/native_connection.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart' show InputBox;

/// First-run connection setup for native clients. The existing Web sign-in
/// page and all player / library pages remain unchanged.
class NativeConnectionPage extends StatefulWidget {
  const NativeConnectionPage({
    super.key,
    required this.initialServerUrl,
    required this.onConnected,
  });

  final String initialServerUrl;
  final Future<void> Function(ApiUser user) onConnected;

  @override
  State<NativeConnectionPage> createState() => _NativeConnectionPageState();
}

class _NativeConnectionPageState extends State<NativeConnectionPage> {
  late final _server = TextEditingController(text: widget.initialServerUrl);
  final _token = TextEditingController();
  final _serverFocus = FocusNode();
  final _tokenFocus = FocusNode();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _server.dispose();
    _token.dispose();
    _serverFocus.dispose();
    _tokenFocus.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final user = await NativeConnection.instance.connect(
        serverUrl: _server.text,
        apiToken: _token.text,
      );
      await widget.onConnected(user);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ApiException || error is FormatException
              ? error.toString()
              : '连接失败：$error';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    FocusNode focus,
    String hint, {
    bool obscure = false,
    VoidCallback? onSubmitted,
  }) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: squircle(12, color: P.raised, side: BorderSide(color: P.line)),
      alignment: Alignment.center,
      child: InputBox(
        controller: controller,
        focusNode: focus,
        placeholder: hint,
        size: 14,
        obscure: obscure,
        onSubmitted: (_) => onSubmitted?.call(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: P.ground,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: squircle(24, color: P.surface),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: tx('webMusic', 24, w: FontWeight.w800)),
                const SizedBox(height: 6),
                Center(
                  child: tx('连接你的 NAS 音乐服务', 12, c: P.faint, w: FontWeight.w500),
                ),
                const SizedBox(height: 24),
                tx('服务器地址', 12, c: P.muted, w: FontWeight.w600),
                const SizedBox(height: 7),
                _field(
                  _server,
                  _serverFocus,
                  'https://music.example.com',
                  onSubmitted: _tokenFocus.requestFocus,
                ),
                const SizedBox(height: 14),
                tx('API Token', 12, c: P.muted, w: FontWeight.w600),
                const SizedBox(height: 7),
                _field(
                  _token,
                  _tokenFocus,
                  '粘贴从 Web 管理端创建的 API Token',
                  obscure: true,
                  onSubmitted: _connect,
                ),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  tx(_error, 12, c: const Color(0xFFE5484D), w: FontWeight.w500),
                ],
                const SizedBox(height: 20),
                Btn(
                  label: _busy ? '连接中…' : '连接',
                  size: BtnSize.l,
                  kind: BtnKind.primary,
                  expand: true,
                  onTap: _busy ? null : _connect,
                ),
                const SizedBox(height: 14),
                Center(
                  child: tx(
                    '先在浏览器登录 NAS，在 API Token 管理中创建专用 Token。建议使用 HTTPS；HTTP 仅用于可信的局域网。',
                    11,
                    c: P.faint,
                    w: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
