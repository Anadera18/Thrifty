import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<void> sendPasswordReset(String email) {
    return _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOut() => _client.auth.signOut();
}
