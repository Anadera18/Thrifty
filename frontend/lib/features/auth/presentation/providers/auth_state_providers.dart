import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/supabase_auth_service.dart';

final supabaseAuthServiceProvider = Provider<SupabaseAuthService>(
  (ref) => SupabaseAuthService(),
);

bool get _isSupabaseReady {
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
}

final authStateProvider = StreamProvider<AuthState>((ref) {
  if (!_isSupabaseReady) {
    return const Stream<AuthState>.empty();
  }
  final controller = StreamController<AuthState>();
  final subscription = ref
      .read(supabaseAuthServiceProvider)
      .authStateChanges
      .listen(
    controller.add,
    onError: (Object error, StackTrace stackTrace) {
      controller.addError(error, stackTrace);
    },
  );

  ref.onDispose(() {
    unawaited(() async {
      await subscription.cancel();
      await controller.close();
    }());
  });

  return controller.stream;
});

bool uriIndicatesPasswordRecovery(Uri uri) {
  if (uri.queryParameters['mode'] == 'recovery' ||
      uri.queryParameters['type'] == 'recovery') {
    return true;
  }
  final frag = uri.fragment;
  if (frag.contains('=')) {
    final fragParams = Uri.splitQueryString(frag.replaceFirst(RegExp(r'^/'), ''));
    if (fragParams['type'] == 'recovery' || fragParams['mode'] == 'recovery') {
      return true;
    }
  }
  return false;
}

bool uriRequestsLoginAfterReset(Uri uri) {
  return uri.queryParameters['auth'] == 'login' ||
      uri.queryParameters['reset'] == 'ok';
}

final initialPasswordRecoveryProvider = Provider<bool>((ref) => false);

final initialPostResetLoginProvider = Provider<bool>((ref) => false);

class PasswordRecoveryNotifier extends Notifier<bool> {
  @override
  bool build() {
    final fromInitialUri = ref.watch(initialPasswordRecoveryProvider);
    ref.listen<AsyncValue<AuthState>>(authStateProvider, (_, next) {
      next.whenData((auth) {
        if (auth.event == AuthChangeEvent.passwordRecovery) {
          state = true;
        } else if (auth.event == AuthChangeEvent.signedOut) {
          state = false;
        }
      });
    });
    final currentEvent = ref.read(authStateProvider).asData?.value.event;
    return fromInitialUri || currentEvent == AuthChangeEvent.passwordRecovery;
  }

  void activate() => state = true;

  void clear() => state = false;
}

final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryNotifier, bool>(
  PasswordRecoveryNotifier.new,
);

final currentSupabaseUserProvider = Provider<User?>((ref) {
  if (!_isSupabaseReady) return null;
  final authState = ref.watch(authStateProvider);
  final service = ref.read(supabaseAuthServiceProvider);

  return authState.when(
    data: (state) => state.session?.user,
    loading: () => service.currentUser,
    error: (_, __) => service.currentUser,
  );
});

final currentSupabaseProfileProvider =
    FutureProvider<Map<String, dynamic>?>((ref) async {
  final user = ref.watch(currentSupabaseUserProvider);
  if (user == null) return null;

  return ref.read(supabaseAuthServiceProvider).getProfile(user.id);
});

class AccountModeOverrideNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(currentSupabaseUserProvider.select((u) => u?.id));
    return null;
  }

  Future<bool> switchMode(String targetRole) async {
    if (targetRole != 'buyer' && targetRole != 'seller') return false;
    state = targetRole;
    if (!_isSupabaseReady || ref.read(currentSupabaseUserProvider) == null) {
      return false;
    }
    final synced =
        await ref.read(supabaseAuthServiceProvider).switchAccountRole(targetRole);
    ref.invalidate(currentSupabaseProfileProvider);
    return synced;
  }
}

final accountModeOverrideProvider =
    NotifierProvider<AccountModeOverrideNotifier, String?>(
  AccountModeOverrideNotifier.new,
);

final currentSupabaseRoleProvider = Provider<String?>((ref) {
  final override = ref.watch(accountModeOverrideProvider);
  if (override == 'buyer' || override == 'seller') return override;

  final user = ref.watch(currentSupabaseUserProvider);
  if (user == null) return null;

  final profile = ref.watch(currentSupabaseProfileProvider);
  return profile.when(
    data: (row) {
      final role = row?['role'];
      if (role == 'buyer' || role == 'seller') return role as String;
      return 'buyer';
    },
    loading: () => null,
    error: (_, __) => null,
  );
});
