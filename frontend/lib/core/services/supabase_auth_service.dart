import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'web_url_helper.dart';

class SupabaseAuthService {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  User? get currentUser => _client.auth.currentUser;

  Future<AuthResponse> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
    required String role,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        'display_name': displayName.trim(),
        'role': role,
      },
    );
  }

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<Map<String, dynamic>?> getProfile(String userId) async {
    return _client
        .from('profiles')
        .select('id, display_name, role, created_at')
        .eq('id', userId)
        .maybeSingle();
  }

  Future<void> updateDisplayName(String displayName) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in is required to update your profile.');
    }
    final cleaned = displayName.trim();
    await _client
        .from('profiles')
        .update({'display_name': cleaned})
        .eq('id', user.id);
    await _client.auth.updateUser(
      UserAttributes(data: {'display_name': cleaned}),
    );
  }

  Future<void> changePassword(String newPassword) async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in is required to change your password.');
    }
    await _client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  static const String mobileResetCallbackUrl = 'io.supabase.thrifty://reset-callback/';

  Future<void> sendPasswordReset(String email, {String? redirectTo}) {
    String? resolvedRedirect = redirectTo;
    if (resolvedRedirect == null) {
      if (kIsWeb) {
        final origin = WebUrlHelper.currentOrigin;
        if (origin != null && origin.startsWith('http')) {
          resolvedRedirect = '$origin/?mode=recovery';
        }
      } else {
        resolvedRedirect = mobileResetCallbackUrl;
      }
    }
    return _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: resolvedRedirect,
    );
  }

  /// Switches the signed-in user's persisted profile role ('buyer' or 'seller').
  /// Returns true when Supabase accepted the update, or false if a legacy DB
  /// trigger rejected the role mutation (e.g. 006_allow_role_switch.sql not run).
  Future<bool> switchAccountRole(String targetRole) async {
    if (targetRole != 'buyer' && targetRole != 'seller') {
      throw ArgumentError.value(targetRole, 'targetRole', 'Must be buyer or seller');
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in is required to switch account mode.');
    }
    try {
      await _client
          .from('profiles')
          .update({'role': targetRole})
          .eq('id', user.id);
      await _client.auth.updateUser(
        UserAttributes(data: {'role': targetRole}),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() => _client.auth.signOut();
}
