import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/auth_state_providers.dart';

const _resetBg = Color(0xFFFBF9FF);
const _resetInk = Color(0xFF111827);
const _resetMuted = Color(0xFF5B6270);
const _resetGreen = Color(0xFF14532D);
const _resetLine = Color(0xFFE5E3EF);

class PasswordResetScreen extends ConsumerStatefulWidget {
  const PasswordResetScreen({super.key, this.initialNotice});

  final String? initialNotice;

  @override
  ConsumerState<PasswordResetScreen> createState() =>
      _PasswordResetScreenState();
}

class _PasswordResetScreenState extends ConsumerState<PasswordResetScreen> {
  final _emailController = TextEditingController();
  bool _loading = false;
  bool _submitted = false;
  String? _statusMessage;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialNotice != null && widget.initialNotice!.trim().isNotEmpty) {
      _submitted = true;
      _hasError = true;
      _statusMessage = widget.initialNotice;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _submitted = true;
        _hasError = true;
        _statusMessage = 'Please enter a valid account email address.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _hasError = false;
      _statusMessage = null;
    });
    try {
      await ref.read(supabaseAuthServiceProvider).sendPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _hasError = false;
        _statusMessage =
            'Password reset instructions were sent to $email. Check your inbox and spam folder.';
      });
    } on AuthApiException catch (error) {
      if (!mounted) return;
      String friendly = error.message;
      if (error.code == 'email_address_invalid') {
        friendly =
            'Email "$email" cannot receive reset links (blocked/bounced by email provider). Please use a real active email address.';
      } else if (error.code == 'over_email_send_rate_limit') {
        friendly =
            'Too many reset emails sent recently. Please wait a few minutes and try again.';
      }
      setState(() {
        _submitted = true;
        _hasError = true;
        _statusMessage = friendly;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _hasError = true;
        _statusMessage = 'Could not send reset email: $error';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _resetBg,
      appBar: AppBar(
        backgroundColor: _resetBg,
        foregroundColor: _resetInk,
        elevation: 0,
        title: Text(
          'Reset password',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _resetLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lock_reset_rounded,
                      size: 38,
                      color: _resetGreen,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Forgot your password?',
                      style: GoogleFonts.plusJakartaSans(
                        color: _resetInk,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enter your account email address and we will send you a password reset link.',
                      style: GoogleFonts.plusJakartaSans(
                        color: _resetMuted,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Email address',
                      style: GoogleFonts.plusJakartaSans(
                        color: _resetInk,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        hintText: 'hello@thrifty.app',
                        prefixIcon: const Icon(Icons.mail_outline_rounded),
                        filled: true,
                        fillColor: const Color(0xFFF2F0FB),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _loading ? null : _handleSubmit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _resetGreen,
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
                                'Send reset link',
                                style: GoogleFonts.plusJakartaSans(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    if (_submitted && _statusMessage != null) ...[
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
                            color: _resetInk,
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                          ),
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
    );
  }
}
