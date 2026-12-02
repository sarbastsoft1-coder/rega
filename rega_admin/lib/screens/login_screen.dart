import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/admin_top_header.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
class LoginScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;
  final ValueChanged<String> onLangChanged;
  final ValueChanged<Map<String, dynamic>> onLoggedIn;

  const LoginScreen({
    super.key,
    required this.api,
    required this.lang,
    required this.onLangChanged,
    required this.onLoggedIn,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _idCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool? _serverHealthy;
  String? _error;
  String? _twoFactor;
  String? _challengeId;
  String? _otpSecret;

  @override
  void initState() {
    super.initState();
    _pingServer();
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _passCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pingServer() async {
    try {
      final res = await widget.api.checkHealth();
      if (mounted) {
        setState(() => _serverHealthy = res['db_connected'] == true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _serverHealthy = false);
      }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.login(_idCtrl.text.trim(), _passCtrl.text);
      final step = data['two_factor']?.toString();
      if (step == 'setup' || step == 'code') {
        if (mounted) {
          setState(() {
            _twoFactor = step;
            _challengeId = data['challenge_id']?.toString();
            _otpSecret = data['otp_secret']?.toString();
          });
        }
        return;
      }
      final user = data['user'] as Map<String, dynamic>? ?? {};
      widget.onLoggedIn(user);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _submitCode() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data;
      if (_twoFactor == 'setup') {
        data = await widget.api.confirmAdmin2fa(_codeCtrl.text.trim());
      } else {
        data = await widget.api.verifyAdmin2fa(
          _challengeId ?? '',
          _codeCtrl.text.trim(),
        );
      }
      final user = data['user'] as Map<String, dynamic>? ?? {};
      widget.onLoggedIn(user);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= AdminBreakpoints.tablet;

    return Scaffold(
      backgroundColor: RC.bg(Color(0xFF090D16)),
      body: Row(
        children: [
          if (isWide)
            Expanded(
              flex: 6,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      RC.bg(RegaColors.forestGreen),
                      RC.bg(const Color(0xFF0F172A)),
                      RC.bg(const Color(0xFF111827)),
                    ],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, leftConstraints) => SingleChildScrollView(
                    padding: EdgeInsets.all(screenW < 1100 ? 28 : 40),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (leftConstraints.maxHeight -
                                (screenW < 1100 ? 56 : 96))
                            .clamp(0.0, double.infinity),
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: RC.bg(Colors.white),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Image.asset(
                                    'assets/logo2.png',
                                    width: 36,
                                    height: 36,
                                    errorBuilder: (_, _, _) => const Icon(Icons.bolt_rounded, color: RegaColors.orange, size: 28),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  tx('REGA'),
                                  style: TextStyle(
                                    color: RC.fg(Colors.white),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            Text(
                              AppStrings.tr('login_welcome', widget.lang),
                              style: TextStyle(
                                color: RC.fg(Colors.white),
                                fontSize: screenW < 1100 ? 26 : 32,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              AppStrings.tr('login_footer', widget.lang),
                              style: TextStyle(color: RC.fg(Colors.white38), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            flex: 5,
            child: SafeArea(
              child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 18 : 28),
                    decoration: BoxDecoration(
                      color: RC.bg(Colors.white),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: RC.bg(Colors.black).withValues(alpha: 0.3),
                          blurRadius: 40,
                          offset: const Offset(0, 18),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: (_serverHealthy == true
                                        ? RegaColors.emerald
                                        : (_serverHealthy == false ? RegaColors.crimson : RC.bg(Colors.amber)))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 9,
                                    color: _serverHealthy == true
                                        ? RegaColors.emerald
                                        : (_serverHealthy == false ? RegaColors.crimson : RC.bg(Colors.amber)),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      tx(_serverHealthy == true
                                          ? AppStrings.tr('login_server_online', widget.lang)
                                          : (_serverHealthy == false
                                              ? AppStrings.tr('login_server_offline', widget.lang)
                                              : AppStrings.tr('login_server_checking', widget.lang))),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: RC.fg(Color(0xFF0F172A)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Wrap(
                              spacing: 4,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...['ku', 'ar', 'en'].map((code) {
                                  final active = widget.lang == code;
                                  return InkWell(
                                    onTap: () => widget.onLangChanged(code),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: active ? RegaColors.orange : RC.bg(Color(0xFFF1F5F9)),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        tx(code == 'ku' ? 'کوردی' : (code == 'ar' ? 'عربي' : 'EN')),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: active ? Colors.white : RC.bg(Color(0xFF64748B)),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(width: 4),
                                const AdminThemeToggle(),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: Image.asset(
                            'assets/logo2.png',
                            height: 48,
                            errorBuilder: (_, _, _) => const Icon(Icons.admin_panel_settings, size: 42),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          AppStrings.tr('app_title', widget.lang),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: RC.fg(Color(0xFF0F172A)),
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (_error != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: RegaColors.crimson.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: RegaColors.crimson.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              tx(_error!),
                              style: const TextStyle(color: RegaColors.crimson, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (_twoFactor != null) ...[
                          Text(
                            _twoFactor == 'setup'
                                ? 'Add this key to an authenticator app, then enter the 6-digit code.'
                                : 'Enter the 6-digit code from your authenticator app.',
                            style: TextStyle(
                              color: RC.fg(const Color(0xFF0F172A)),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          if (_otpSecret != null && _otpSecret!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SelectableText(
                              _otpSecret!,
                              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.6),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: _codeCtrl,
                            keyboardType: TextInputType.number,
                            onSubmitted: (_) => _submitCode(),
                            style: TextStyle(color: RC.fg(const Color(0xFF0F172A)), fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(
                              labelText: '6-digit code',
                              prefixIcon: Icon(Icons.pin_outlined),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 52,
                            child: ElevatedButton.icon(
                              onPressed: _loading ? null : _submitCode,
                              icon: _loading
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2.4, color: RC.bg(const Color(0xFF0F172A))),
                                    )
                                  : const Icon(Icons.verified_user_outlined),
                              label: const Text('Confirm code'),
                            ),
                          ),
                        ] else ...[
                        TextField(
                          controller: _idCtrl,
                          style: TextStyle(color: RC.fg(Color(0xFF0F172A)), fontWeight: FontWeight.w700),
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('identifier_label', widget.lang),
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscure,
                          onSubmitted: (_) => _submit(),
                          style: TextStyle(color: RC.fg(Color(0xFF0F172A)), fontWeight: FontWeight.w700),
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('password_label', widget.lang),
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: _loading ? null : _submit,
                            icon: _loading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2.4, color: RC.bg(Color(0xFF0F172A))),
                                  )
                                : const Icon(Icons.login_rounded),
                            label: Text(AppStrings.tr('sign_in', widget.lang)),
                          ),
                        ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }
}


