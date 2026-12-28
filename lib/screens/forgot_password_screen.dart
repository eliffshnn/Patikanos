import 'package:flutter/material.dart';

import '../data/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/nature.dart';

/// Şifremi unuttum: e-postaya kod gönderilir, kodla yeni şifre belirlenir.
/// Başarılı olursa giriş yapmış [AppUser] ile kapanır.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;
  bool _hidden = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on UserServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Sunucuya bağlanılamadı. İnternet bağlantını kontrol et.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _sendCode() {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Geçerli bir e-posta adresi gir.');
      return;
    }
    _run(() async {
      await UserService.requestPasswordReset(email);
      if (mounted) setState(() => _sent = true);
    });
  }

  void _changePassword() {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'E-postandaki 6 haneli kodu yaz.');
      return;
    }
    if (_password.text.length < 8) {
      setState(() => _error = 'Şifre en az 8 karakter olmalı.');
      return;
    }
    _run(() async {
      final user = await UserService.resetPassword(
        email: _email.text.trim(),
        code: code,
        password: _password.text,
      );
      if (mounted) Navigator.pop(context, user);
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(_sent ? 'Yeni şifre belirle' : 'Şifremi unuttum', style: textTheme.headlineLarge),
          const SizedBox(height: 10),
          Text(
            _sent
                ? '${_email.text.trim()} kayıtlıysa 6 haneli bir kod gönderdik. Kod 15 dakika geçerli. '
                    'Gelmediyse gereksiz (spam) klasörüne de bak.'
                : 'E-posta adresini yaz, şifreni sıfırlaman için bir kod gönderelim.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          if (!_sent)
            TextField(
              key: const Key('reset-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _sendCode(),
              decoration: const InputDecoration(hintText: 'ornek@mail.com'),
            )
          else ...[
            TextField(
              key: const Key('reset-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(hintText: '6 haneli kod'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reset-password'),
              controller: _password,
              obscureText: _hidden,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _changePassword(),
              decoration: InputDecoration(
                hintText: 'Yeni şifre (en az 8 karakter)',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _hidden = !_hidden),
                  tooltip: _hidden ? 'Şifreyi göster' : 'Şifreyi gizle',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: AppText.label.copyWith(color: AppColors.bad)),
          ],
          const SizedBox(height: 20),
          PillButton(
            label: _sent ? 'Şifreyi değiştir' : 'Kod gönder',
            onPressed: _loading ? null : (_sent ? _changePassword : _sendCode),
            loading: _loading,
            expand: true,
          ),
          if (_sent)
            TextButton(
              onPressed: _loading
                  ? null
                  : () => setState(() {
                        _sent = false;
                        _error = null;
                        _code.clear();
                      }),
              child: const Text('Kod gelmedi mi? Geri dön'),
            ),
        ],
      ),
    );
  }
}
