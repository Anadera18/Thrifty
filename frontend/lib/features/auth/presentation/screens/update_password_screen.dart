import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/web_url_helper.dart';
import '../providers/auth_state_providers.dart';
import '../widgets/thrifty_logo.dart';
import 'login_screen.dart';

const _bg = Color(0xFFFBF9FF);
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _fieldBg = Color(0xFFF2F0FB);
const _green = Color(0xFF14532D);
const _line = Color(0xFFE5E3EF);

class UpdatePasswordScreen extends ConsumerStatefulWidget {
  const UpdatePasswordScreen({super.key});

  @override
  ConsumerState<UpdatePasswordScreen> createState() =>
      _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends ConsumerState<UpdatePasswordScreen> {
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  bool _updated = false;
  String? _statusMessage;
  bool _hasError = false;

  @override
  void dispose() {
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || _updated) return;
    FocusScope.of(context).unfocus();

    final newPassword = _newPassCtrl.text;
    final confirmPassword = _confirmPassCtrl.text;

    if (newPassword.length < 6) {
      setState(() {
        _hasError = true;
        _statusMessage = 'Password must be at least 6 characters.';
      });
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() {
        _hasError = true;
        _statusMessage = 'Confirmation password does not match.';
      });
      return;
    }

    final email = ref.read(currentSupabaseUserProvider)?.email;
    final authService = ref.read(supabaseAuthServiceProvider);

    setState(() {
      _loading = true;
      _hasError = false;
      _statusMessage = null;
    });

    try {
      await authService.changePassword(newPassword);
      if (!mounted) return;
      setState(() {
        _updated = true;
        _loading = false;
        _hasError = false;
        _statusMessage =
            'Password updated! Reloading so you can log in with your new password…';
      });

      await Future<void>.delayed(const Duration(milliseconds: 600));
      ref.read(passwordRecoveryProvider.notifier).clear();
      try {
        await authService.signOut();
      } catch (_) {
        // Proceed cleanly to fresh LoginScreen even if session already cleared.
      }
      if (!mounted) return;

      if (kIsWeb) {
        final origin = WebUrlHelper.currentOrigin;
        if (origin != null &&
            origin.startsWith('http') &&
            WebUrlHelper.reloadToUrl('$origin/?auth=login&reset=ok')) {
          return;
        }
      }

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(
            initialEmail: email,
            initialNotice:
                'Password updated! Please log in with your new password.',
          ),
        ),
        (_) => false,
      );
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasError = true;
        _statusMessage = _mapAuthError(error);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasError = true;
        _statusMessage = 'Could not update password: $error';
      });
    }
  }

  String _mapAuthError(AuthApiException error) {
    if (error.code == 'same_password') {
      return 'New password must be different from your previous password.';
    }
    if (error.code == 'session_expired' || error.code == 'invalid_jwt') {
      return 'Recovery link expired. Please request a new password reset email.';
    }
    return error.message.isNotEmpty
        ? error.message
        : 'Could not update password. Please request a new reset link.';
  }

  Future<void> _backToLogin() async {
    final email = ref.read(currentSupabaseUserProvider)?.email;
    final authService = ref.read(supabaseAuthServiceProvider);
    ref.read(passwordRecoveryProvider.notifier).clear();
    try {
      await authService.signOut();
    } catch (_) {}
    if (!mounted) return;
    if (kIsWeb) {
      WebUrlHelper.replacePath('/');
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(initialEmail: email),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(currentSupabaseUserProvider)?.email;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ThriftyLogo(size: 102, useFullLogo: true),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF3EC),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.lock_reset_rounded,
                                color: _green,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Create new password',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: _ink,
                                    ),
                                  ),
                                  if (email != null && email.isNotEmpty)
                                    Text(
                                      email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: _muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Enter a new password for your account. After saving, the app will reload so you can sign in with your updated credentials.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            height: 1.45,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'New password',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _newPassCtrl,
                          obscureText: _obscureNew,
                          enabled: !_loading && !_updated,
                          decoration: InputDecoration(
                            hintText: 'At least 6 characters',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscureNew = !_obscureNew),
                              icon: Icon(
                                _obscureNew
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                            filled: true,
                            fillColor: _fieldBg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Confirm new password',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _confirmPassCtrl,
                          obscureText: _obscureConfirm,
                          enabled: !_loading && !_updated,
                          decoration: InputDecoration(
                            hintText: 'Re-enter new password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                            filled: true,
                            fillColor: _fieldBg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _hasError
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _hasError
                                    ? const Color(0xFFFCA5A5)
                                    : const Color(0xFF86EFAC),
                              ),
                            ),
                            child: Text(
                              _statusMessage!,
                              style: GoogleFonts.plusJakartaSans(
                                color: _ink,
                                fontSize: 12,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: (_loading || _updated) ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _green,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    'Update Password',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed: (_loading || _updated) ? null : _backToLogin,
                            child: Text(
                              'Back to Login',
                              style: GoogleFonts.plusJakartaSans(
                                color: _muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
