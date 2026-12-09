// Sign-in page for the self-hosted server.
//
// One account per household member, Jellyfin style: the admin creates the
// accounts, everyone keeps their own favourites, playlists, settings and
// playback position. The session is a cookie set by the server, so a reload
// keeps you signed in.

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../backend/api.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart' show InputBox;

class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.onSignedIn, this.login});

  /// Called with the account once the server accepts the credentials.
  final Future<void> Function(ApiUser user) onSignedIn;

  /// Injectable authentication boundary for deterministic UI tests and other clients.
  final Future<ApiUser> Function(String name, String password)? login;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _nameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _nameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final name = _name.text.trim();
    final password = _password.text;
    if (name.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final authenticate = widget.login ?? Api.instance.login;
      final user = await authenticate(name, password);
      await widget.onSignedIn(user);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController c,
    FocusNode node,
    String hint, {
    bool obscure = false,
    bool autofocus = false,
    VoidCallback? onSubmitted,
  }) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: squircle(12, color: P.raised, side: BorderSide(color: P.line)),
      alignment: Alignment.center,
      child: InputBox(
        controller: c,
        focusNode: node,
        placeholder: hint,
        size: 14,
        obscure: obscure,
        autofocus: autofocus,
        onSubmitted: (_) => onSubmitted?.call(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: P.ground,
      alignment: Alignment.center,
      child: Container(
        width: 360,
        padding: const EdgeInsets.all(28),
        decoration: squircle(24, color: P.surface),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: SvgPicture.asset('icons/logo.svg', width: 48, height: 48, colorFilter: ColorFilter.mode(P.ink, BlendMode.srcIn))),
            const SizedBox(height: 6),
            Center(child: tx('NAS 音乐服务', 12, c: P.faint, w: FontWeight.w500)),
            const SizedBox(height: 26),
            _field(
              _name,
              _nameFocus,
              '用户名',
              autofocus: true,
              onSubmitted: _passwordFocus.requestFocus,
            ),
            const SizedBox(height: 12),
            _field(
              _password,
              _passwordFocus,
              '密码',
              obscure: true,
              onSubmitted: _submit,
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 12),
              tx(_error, 12, c: const Color(0xFFE5484D), w: FontWeight.w500),
            ],
            const SizedBox(height: 20),
            Btn(
              label: _busy ? '登录中…' : '登录',
              size: BtnSize.l,
              kind: BtnKind.primary,
              expand: true,
              onTap: _busy ? null : _submit,
            ),
            const SizedBox(height: 14),
            Center(
              child: tx(
                '第一次使用？服务端启动日志里有一行初始管理员密码',
                11,
                c: P.faint,
                w: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
