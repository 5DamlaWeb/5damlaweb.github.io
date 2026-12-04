import 'package:flutter/material.dart';

import '../models/user_account.dart';
import '../services/auth_service.dart';
import '../widgets/common.dart';

enum _AuthMode { login, register }

/// Masaüstünde iki sütunlu geniş karşılama ekranı, mobilde dikey kart düzeni sunan
/// yerel giriş / kayıt ekranı.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
  });

  final AuthService authService;
  final ValueChanged<UserAccount> onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  _AuthMode _mode = _AuthMode.login;
  bool _obscurePass = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);
    try {
      final UserAccount user;
      if (_mode == _AuthMode.login) {
        user = await widget.authService.login(
          identifier: _idCtrl.text,
          password: _passCtrl.text,
        );
      } else {
        user = await widget.authService.register(
          fullName: _nameCtrl.text,
          identifier: _idCtrl.text,
          password: _passCtrl.text,
        );
      }
      if (!mounted) return;
      widget.onAuthenticated(user);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildFormSection(bool isRegister) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_AuthMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _AuthMode.login, label: Text('Giriş Yap')),
            ButtonSegment(
              value: _AuthMode.register,
              label: Text('Yeni Hesap Oluştur'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() {
            _mode = s.first;
            _error = null;
          }),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppPalette.cardBorder),
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isRegister
                      ? 'Çiftçi Hesabınızı Oluşturun'
                      : 'Hesabınıza Giriş Yapın',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.darkText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isRegister
                      ? 'Tarlalarınız ve sulama geçmişiniz bu tarayıcıda güvenle saklanır.'
                      : 'Kayıtlı telefon veya e-posta bilginizle devam edin.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppPalette.mutedText,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 18),
                if (isRegister) ...[
                  TextFormField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Ad Soyad',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      helperText: 'Ana ekranda size hitap etmek için kullanılır',
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Adınızı ve soyadınızı yazın'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: _idCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Telefon veya E-posta',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                    helperText: 'Örn. 0532 123 45 67 veya ahmet@ornek.com',
                  ),
                  validator: (v) => (v == null || v.trim().length < 4)
                      ? 'Geçerli bir telefon veya e-posta girin'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passCtrl,
                  obscureText: _obscurePass,
                  decoration: InputDecoration(
                    labelText: 'Şifre',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    helperText: isRegister
                        ? 'En az 4 karakterlik kolay hatırlayacağınız bir şifre'
                        : null,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePass = !_obscurePass),
                      icon: Icon(
                        _obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 4)
                      ? 'Şifre en az 4 karakter olmalı'
                      : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppPalette.softRedBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppPalette.red,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppPalette.red,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.3,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            isRegister
                                ? 'Hesap Oluştur ve Devam Et'
                                : 'Giriş Yap',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isRegister
                      ? 'Hesabınız bu cihazda güvenle oluşturulur.'
                      : 'Hesabınız yoksa yukarıdan "Yeni Hesap Oluştur" sekmesine geçin.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRegister = _mode == _AuthMode.register;
    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 880;

    if (isDesktop) {
      return Scaffold(
        backgroundColor: AppPalette.background,
        body: Row(
          children: [
            Expanded(
              flex: 5,
              child: Container(
                height: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppPalette.forestDark, Color(0xFF144827)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 40,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.water_drop_rounded,
                                color: Color(0xFFA7F3D0),
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Text(
                                '5Damla · Akıllı Sulama Web',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Mevcut Sulama Sisteminizle Daha Az Su ve Enerji Harcayın',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            height: 1.18,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Tüm tarlalarınızı tek web panelinden takip edin; boru patlağı, açık kalan vana ve hava değişimlerini anında görün.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 28),
                        const _HeroFeatureRow(
                          icon: Icons.bolt_rounded,
                          text: 'Online ve çevrimdışı çalışan hibrit karar motoru',
                        ),
                        const SizedBox(height: 12),
                        const _HeroFeatureRow(
                          icon: Icons.shield_outlined,
                          text: 'Vana sayacı + toprak sensörü ile anomali yakalama',
                        ),
                        const SizedBox(height: 12),
                        const _HeroFeatureRow(
                          icon: Icons.settings_remote_rounded,
                          text: 'Röle kutusu ve otomasyon için uzaktan müdahale',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 6,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(36),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: _buildFormSection(isRegister),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppPalette.background,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppPalette.forestDark, Color(0xFF144827)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.water_drop_rounded,
                        color: Color(0xFFA7F3D0),
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '5Damla · Akıllı Sulama',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tüm tarlalarınızı tek ekrandan yönetin; mevcut sisteminizle daha az su ve elektrik harcayın.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: _buildFormSection(isRegister),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroFeatureRow extends StatelessWidget {
  const _HeroFeatureRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: const Color(0xFFA7F3D0)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
