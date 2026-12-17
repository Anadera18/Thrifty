import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/services/web_url_helper.dart';
import 'features/auth/presentation/providers/auth_state_providers.dart';
import 'features/auth/presentation/screens/auth_startup_gate.dart';
import 'features/auth/presentation/screens/update_password_screen.dart';
import 'features/auth/presentation/widgets/seller_only_gate.dart';
import 'features/chat/presentation/screens/chat_inbox_screen.dart';
import 'features/checkout/presentation/screens/cart_screen.dart';
import 'features/help_center/presentation/screens/help_center_screen.dart';
import 'features/notifications/presentation/screens/notifications_screen.dart';
import 'features/orders/presentation/screens/orders_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/search/presentation/screens/search.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'features/add_product/presentation/screens/add_product_screen.dart';
import 'shared/widgets/app_notification_banner.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    debugPrint(
      'Supabase config loaded: '
      'URL=${supabaseUrl.isNotEmpty}, '
      'publishable key=${supabasePublishableKey.isNotEmpty}.',
    );
    runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Supabase configuration was not loaded. Check that '
                'frontend/supabase.env.json contains the exact keys '
                'SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY, then run Flutter '
                'with --dart-define-from-file=supabase.env.json from the '
                'frontend folder.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  final initialRecovery = kIsWeb && uriIndicatesPasswordRecovery(Uri.base);
  final initialPostResetLogin = kIsWeb && uriRequestsLoginAfterReset(Uri.base);

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  if (initialPostResetLogin && !initialRecovery) {
    WebUrlHelper.replacePath('/');
  }

  if (kDebugMode) {
    unawaited(_checkSupabaseConnection());
  }

  runApp(
    ProviderScope(
      overrides: [
        initialPasswordRecoveryProvider.overrideWithValue(initialRecovery),
        initialPostResetLoginProvider.overrideWithValue(initialPostResetLogin),
      ],
      child: const ThriftyApp(),
    ),
  );
}

Future<void> _checkSupabaseConnection() async {
  try {
    final rows = await Supabase.instance.client
        .from('products')
        .select('id')
        .eq('status', 'active')
        .limit(1);
    debugPrint(
      'Supabase active-products smoke check passed '
      '(${rows.length} row(s) returned).',
    );
  } catch (error) {
    debugPrint('Supabase active-products smoke check failed: $error');
  }
}

class ThriftyApp extends ConsumerStatefulWidget {
  const ThriftyApp({super.key});

  @override
  ConsumerState<ThriftyApp> createState() => _ThriftyAppState();
}

class _ThriftyAppState extends ConsumerState<ThriftyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(passwordRecoveryProvider, (prev, next) {
      if (next && prev != true) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      }
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Thrifty',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF14532D),
      ),
      builder: (context, child) => AppNotificationBannerHost(
        navigatorKey: _navigatorKey,
        child: child ?? const SizedBox.shrink(),
      ),

      // Halaman pertama aplikasi
      home: const AuthStartupGate(),

      // Daftar rute halaman
      routes: {
        '/search': (context) => const FilterSearchScreen(),
        '/sell-item': (context) => const SellerOnlyGate(
          child: AddProductScreen(),
        ),
        '/profile': (context) => const ProfileScreen(),
        '/orders': (context) => const OrdersScreen(),
        '/inbox': (context) => const ChatInboxScreen(),
        '/cart': (context) => const CartScreen(),
        '/notifications': (context) => const NotificationsScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/help': (context) => const HelpCenterScreen(),
        '/update-password': (context) => const UpdatePasswordScreen(),
      },
    );
  }
}
