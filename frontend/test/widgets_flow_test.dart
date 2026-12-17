import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:thrifty/core/models/product_model.dart';
import 'package:thrifty/core/services/ai_grading_service.dart';
import 'package:thrifty/core/services/supabase_auth_service.dart';
import 'package:thrifty/core/state/cart_provider.dart';
import 'package:thrifty/core/state/chat_provider.dart';
import 'package:thrifty/core/state/notifications_provider.dart';
import 'package:thrifty/core/state/orders_provider.dart';
import 'package:thrifty/core/state/settings_provider.dart';
import 'package:thrifty/features/auth/presentation/providers/auth_state_providers.dart';
import 'package:thrifty/features/auth/presentation/screens/auth_startup_gate.dart';
import 'package:thrifty/features/auth/presentation/screens/password_reset_screen.dart';
import 'package:thrifty/features/auth/presentation/screens/register_screen.dart';
import 'package:thrifty/features/auth/presentation/screens/update_password_screen.dart';
import 'package:thrifty/features/chat/presentation/screens/chat_inbox_screen.dart';
import 'package:thrifty/features/chat/presentation/screens/chat_with_seller_screen.dart';
import 'package:thrifty/features/checkout/presentation/screens/cart_screen.dart';
import 'package:thrifty/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:thrifty/features/help_center/presentation/screens/help_center_screen.dart';
import 'package:thrifty/features/help_center/presentation/screens/support_contact_screen.dart';
import 'package:thrifty/features/home/presentation/screens/filter_screen.dart';
import 'package:thrifty/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:thrifty/features/orders/presentation/screens/orders_screen.dart';
import 'package:thrifty/features/product_detail/presentation/screens/product_detail.dart';
import 'package:thrifty/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:thrifty/features/profile/presentation/screens/profile_screen.dart';
import 'package:thrifty/features/profile/presentation/screens/seller_store_screen.dart';
import 'package:thrifty/features/saved_items/presentation/screens/saved_items_screen.dart';
import 'package:thrifty/features/settings/presentation/screens/privacy_security_screen.dart';
import 'package:thrifty/features/settings/presentation/screens/settings_screen.dart';
import 'package:thrifty/shared/widgets/app_notification_banner.dart';

ProductModel _product({
  String id = 'item-1',
  String name = 'Vintage Denim Jacket',
  String category = 'Jacket',
  int price = 120000,
  String grade = 'Grade A',
}) {
  return ProductModel(
    id: id,
    name: name,
    brand: 'Levi\'s',
    price: price,
    category: category,
    grade: grade,
    description: 'Clean vintage jacket',
    imageUrls: const [],
    distance: '2.0 km away',
    rating: '4.9',
    sellerId: 'seller-1',
    sellerName: 'Arga Thrift',
    sellerAvatar: 'AT',
    pickupLocation: 'Lowokwaru, Malang',
    size: 'L',
    status: 'active',
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('Models & AiGradingService parsing', () {
    test('ProductModel.fromSupabase handles missing optional fields safely', () {
      final model = ProductModel.fromSupabase({
        'id': 'p-10',
        'name': 'Oxford Shirt',
        'brand': 'Uniqlo',
        'price': 75000,
        'category': 'Shirt',
        'final_grade': 'B',
        'image_urls': null,
      });

      expect(model.id, 'p-10');
      expect(model.grade, 'Grade B');
      expect(model.imageUrls, isEmpty);
      expect(model.latitude, isNull);
      expect(model.formattedPrice, 'Rp 75.000');
    });

    test('AiGradingResult.fromJson parses payload and fallback flags', () {
      final result = AiGradingResult.fromJson({
        'category': 'Jacket',
        'category_confidence': 0.91,
        'all_categories': {'Jacket': 0.91, 'Shirt': 0.09},
        'grade': 'Grade B',
        'grade_title': 'Grade B · Very Good',
        'grade_subtitle': 'Sangat Bagus',
        'grade_confidence': 0.82,
        'all_grades': {'Grade B': 0.82},
        'quality_score': 85,
        'breakdown': {
          'fabric_integrity': 86,
          'color_vibrancy': 82,
          'seam_condition': 88,
        },
      }, isLive: false);

      expect(result.category, 'Jacket');
      expect(result.grade, 'Grade B');
      expect(result.qualityScore, 85);
      expect(result.isLiveModel, isFalse);
    });
  });

  group('Mobile Screen Widget Tests (390x844)', () {
    testWidgets('CartScreen displays items, removes item, and updates total', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(cartProvider.notifier).add(_product(id: 'c1', price: 85000));
      container.read(cartProvider.notifier).add(_product(id: 'c2', name: 'Boxy Tee', price: 40000));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CartScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Cart (2)'), findsOneWidget);
      expect(find.text('Vintage Denim Jacket'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove from cart').first);
      await tester.pumpAndSettle();

      expect(find.text('Your Cart (1)'), findsOneWidget);
      expect(container.read(cartTotalProvider), 40000);
    });

    testWidgets('FilterScreen shows dynamic matching count and returns FilterResult', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      FilterResult? returned;
      final products = [
        _product(id: 'f1', category: 'Jacket', price: 120000, grade: 'Grade A'),
        _product(id: 'f2', category: 'T-Shirt', price: 45000, grade: 'Grade B'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      returned = await Navigator.of(context).push<FilterResult>(
                        MaterialPageRoute(
                          builder: (_) => FilterScreen(availableProducts: products),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Show 2 Results'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('T-Shirt'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('T-Shirt'));
      await tester.pumpAndSettle();

      expect(find.text('Show 1 Results'), findsOneWidget);

      await tester.tap(find.text('Show 1 Results'));
      await tester.pumpAndSettle();

      expect(returned, isNotNull);
      expect(returned!.category, 'T-Shirt');
    });

    testWidgets('OrdersScreen displays active order and moves to history when received', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(ordersProvider.notifier).placeOrder(
            items: [_product()],
            subtotal: 120000,
            paymentMethod: 'QRIS',
            buyerName: 'Dinda',
            pickupLocation: 'Lowokwaru, Malang',
            pickupNotes: 'Meet at cafe',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: OrdersScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending Meetup'), findsOneWidget);
      expect(
        find.textContaining('Tolong lakukan transaksi dan beritahu kalau sudah bayar'),
        findsOneWidget,
      );
      expect(find.text('Chat Seller'), findsOneWidget);
      expect(find.text('Cancel Order'), findsOneWidget);

      // Buyer taps "Belum" first -> remains active with Pending Transaction notification
      await tester.tap(find.text('Selesaikan Transaksi'));
      await tester.pumpAndSettle();
      expect(find.text('Apakah kamu sudah menerima produknya?'), findsOneWidget);
      await tester.tap(find.text('Belum'));
      await tester.pumpAndSettle();
      expect(container.read(ordersProvider).first.status, OrderStatus.pendingMeetup);

      // Buyer confirms product received -> still active waiting for seller
      await tester.tap(find.text('Selesaikan Transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iya, Sudah Terima'));
      await tester.pumpAndSettle();
      expect(container.read(ordersProvider).first.buyerConfirmed, isTrue);
      expect(container.read(ordersProvider).first.status, OrderStatus.readyForPickup);

      // Seller confirms meetup & transaction -> now Completed and moves to History
      await container
          .read(accountModeOverrideProvider.notifier)
          .switchMode('seller');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi Transaksi'));
      await tester.pumpAndSettle();
      expect(
        find.text('Apakah kamu sudah menemui pelanggan dan melakukan transaksi?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Iya, Sudah'));
      await tester.pumpAndSettle();

      expect(container.read(ordersProvider).first.sellerConfirmed, isTrue);
      expect(container.read(ordersProvider).first.status, OrderStatus.completed);
      expect(
        container.read(notificationsProvider).any((n) => n.title.startsWith('Transaksi Selesai')),
        isTrue,
      );

      await tester.tap(find.textContaining('History'));
      await tester.pumpAndSettle();

      expect(find.text('Completed'), findsOneWidget);
    });

    testWidgets('NotificationsScreen marks all notifications read', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mark all read'), findsOneWidget);
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();

      expect(container.read(unreadNotificationsCountProvider), 0);
      expect(find.text('Mark all read'), findsNothing);
    });

    testWidgets('SupportContactScreen validates input and submits ticket notification', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final beforeCount = container.read(notificationsProvider).length;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SupportContactScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send to Support'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please describe your issue in at least 10 characters.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextFormField).last,
        'Need help checking the AI grade for my jacket order.',
      );
      await tester.tap(find.text('Send to Support'));
      await tester.pumpAndSettle();

      expect(find.text('Request submitted'), findsOneWidget);
      expect(container.read(notificationsProvider).length, beforeCount + 1);
    });

    testWidgets('SettingsScreen updates AppSettingsProvider switches', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(appSettingsProvider).pushNotifications, isTrue);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();

      expect(container.read(appSettingsProvider).pushNotifications, isFalse);
    });

    testWidgets('CheckoutScreen cancelling QRIS sheet keeps cart intact', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final item = _product(id: 'chk-cancel', price: 120000);
      container.read(cartProvider.notifier).add(item);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: CheckoutScreen(
              items: [item],
              subtotal: 120000,
              itemCount: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pay with QRIS'));
      await tester.pumpAndSettle();

      expect(find.text('QRIS Payment'), findsOneWidget);
      expect(find.text('Confirm Paid (Demo)'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('QRIS Payment'), findsNothing);
      expect(container.read(cartProvider).length, 1);
      expect(container.read(ordersProvider), isEmpty);
    });

    testWidgets('CheckoutScreen places order and opens OrderConfirmationScreen', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final item = _product(id: 'chk-1', price: 120000);
      container.read(cartProvider.notifier).add(item);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: CheckoutScreen(
              items: [item],
              subtotal: 120000,
              itemCount: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pay with QRIS'));
      await tester.pumpAndSettle();

      expect(find.text('QRIS Payment'), findsOneWidget);
      await tester.tap(find.text('Confirm Paid (Demo)'));
      await tester.pumpAndSettle();

      expect(find.text('Order Confirmed'), findsOneWidget);
      expect(container.read(cartProvider), isEmpty);
      expect(container.read(ordersProvider).length, 1);
    });

    testWidgets('ChatWithSellerScreen displays real seller and sends message to ChatInboxScreen', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final details = ProductDetailsData.fromModel(_product());

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: ChatWithSellerScreen(product: details)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Arga Thrift'), findsOneWidget);
      expect(find.text('Dinda Putri'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Masih ready kak?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(container.read(chatInboxProvider).length, 1);
      expect(
        container.read(chatInboxProvider).first.lastMessage?.text,
        'Masih ready kak?',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ChatInboxScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Arga Thrift'), findsOneWidget);
      expect(find.text('Masih ready kak?'), findsOneWidget);
    });

    testWidgets('All new & updated screens render cleanly at 390x844', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      for (final screen in const <Widget>[
        ProfileScreen(),
        EditProfileScreen(),
        PasswordResetScreen(),
        SellerStoreScreen(
          sellerId: '',
          sellerName: 'Arga Thrift',
          sellerAvatar: 'AT',
        ),
        PrivacySecurityScreen(),
        SavedItemsScreen(),
        HelpCenterScreen(),
      ]) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: screen),
          ),
        );
        await tester.pumpAndSettle();
      }
    });

    testWidgets('AppNotificationBannerHost pops up notification banner and auto-dismisses', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: navKey,
            builder: (context, child) => AppNotificationBannerHost(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
            routes: {
              '/notifications': (context) => const NotificationsScreen(),
            },
            home: const Scaffold(body: Center(child: Text('Root'))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(notificationsProvider.notifier).add(
            title: 'Order THR-9988 placed',
            message: 'Meetup confirmed in Lowokwaru.',
            category: AppNotificationCategory.order,
          );
      await tester.pump();

      expect(find.text('Order THR-9988 placed'), findsOneWidget);
      expect(find.text('Meetup confirmed in Lowokwaru.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Order THR-9988 placed'), findsNothing);
    });

    testWidgets('RegisterScreen omits Seller/Buyer picker at 390x844', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: RegisterScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('I want to'), findsNothing);
      expect(find.text('Create Account'), findsWidgets);
    });

    testWidgets(
      'OrdersScreen Seller mode shows payment alert and Mark Processed notification',
      (tester) async {
        _setPhoneViewport(tester);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final navKey = GlobalKey<NavigatorState>();

        await container
            .read(accountModeOverrideProvider.notifier)
            .switchMode('seller');

        final order = await container.read(ordersProvider.notifier).placeOrder(
              items: [_product()],
              subtotal: 120000,
              paymentMethod: 'QRIS',
              buyerName: 'Dinda',
              pickupLocation: 'Lowokwaru, Malang',
              pickupNotes: 'Meet at cafe',
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: navKey,
              builder: (context, child) => AppNotificationBannerHost(
                navigatorKey: navKey,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const OrdersScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Seller Orders & Payments'), findsOneWidget);
        expect(
          find.text('Pending Transaction · Dibayar via QRIS'),
          findsOneWidget,
        );
        expect(find.text('Mark Processed'), findsOneWidget);

        await tester.tap(find.text('Mark Processed'));
        await tester.pump();

        expect(
          container.read(ordersProvider).first.status,
          OrderStatus.readyForPickup,
        );
        expect(
          find.text('Processed · Menunggu konfirmasi transaksi'),
          findsOneWidget,
        );
        expect(find.text('Order ${order.id} processed'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets(
      'ProfileScreen single switch button toggles User <-> Seller and returns to Home',
      (tester) async {
        _setPhoneViewport(tester);
        const testUser = User(
          id: 'user-1',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{},
          aud: 'authenticated',
          email: 'tiara@example.com',
          createdAt: '2026-12-15T00:00:00Z',
        );
        final container = ProviderContainer(
          overrides: [
            currentSupabaseUserProvider.overrideWithValue(testUser),
            currentSupabaseProfileProvider.overrideWith(
              (ref) async => <String, dynamic>{
                'id': 'user-1',
                'display_name': 'Tiara',
                'role': 'buyer',
              },
            ),
          ],
        );
        addTearDown(container.dispose);
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: navKey,
              builder: (context, child) => AppNotificationBannerHost(
                navigatorKey: navKey,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('User account'), findsOneWidget);
        expect(find.text('Account mode · User'), findsOneWidget);
        expect(find.text('Switch to Seller'), findsOneWidget);
        expect(find.text('Switch to User'), findsNothing);

        await tester.ensureVisible(find.text('Switch to Seller'));
        await tester.tap(find.text('Switch to Seller'));
        await tester.pumpAndSettle();

        expect(container.read(currentSupabaseRoleProvider), 'seller');
        expect(find.text('Seller Mode · Payment & Order Alerts'), findsOneWidget);
        expect(find.text('Sell Item'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.text('Profile').last);
        await tester.pumpAndSettle();

        expect(find.text('Seller account'), findsOneWidget);
        expect(find.text('Account mode · Seller'), findsOneWidget);
        expect(find.text('Switch to User'), findsOneWidget);
        expect(find.text('Switch to Seller'), findsNothing);

        await tester.ensureVisible(find.text('Switch to User'));
        await tester.tap(find.text('Switch to User'));
        await tester.pumpAndSettle();

        expect(container.read(currentSupabaseRoleProvider), 'buyer');
        expect(find.text('Seller Mode · Payment & Order Alerts'), findsNothing);
        expect(find.text('Sell Item'), findsNothing);

        await tester.pump(const Duration(seconds: 5));
      },
    );

    test('Password recovery URI helpers recognize recovery and login flags', () {
      expect(
        uriIndicatesPasswordRecovery(
          Uri.parse('http://localhost:8090/?mode=recovery&code=abc'),
        ),
        isTrue,
      );
      expect(
        uriIndicatesPasswordRecovery(
          Uri.parse(
            'http://localhost:8090/#access_token=tok&type=recovery',
          ),
        ),
        isTrue,
      );
      expect(
        uriIndicatesPasswordRecovery(Uri.parse('http://localhost:8090/')),
        isFalse,
      );
      expect(
        uriRequestsLoginAfterReset(
          Uri.parse('http://localhost:8090/?auth=login&reset=ok'),
        ),
        isTrue,
      );
      expect(
        uriRequestsLoginAfterReset(Uri.parse('http://localhost:8090/')),
        isFalse,
      );
    });

    testWidgets(
      'UpdatePasswordScreen validates, updates password, signs out, and loads LoginScreen',
      (tester) async {
        _setPhoneViewport(tester);
        final fakeAuth = _FakeSupabaseAuthService();
        const recoveryUser = User(
          id: 'rec-user-1',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{},
          aud: 'authenticated',
          email: 'tiara@example.com',
          createdAt: '2026-12-17T00:00:00Z',
        );
        final container = ProviderContainer(
          overrides: [
            supabaseAuthServiceProvider.overrideWithValue(fakeAuth),
            currentSupabaseUserProvider.overrideWithValue(recoveryUser),
            initialPasswordRecoveryProvider.overrideWithValue(true),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: UpdatePasswordScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Create new password'), findsOneWidget);
        expect(find.text('tiara@example.com'), findsOneWidget);

        await tester.enterText(find.byType(TextField).at(0), '123');
        await tester.enterText(find.byType(TextField).at(1), '123');
        await tester.tap(find.text('Update Password'));
        await tester.pumpAndSettle();
        expect(
          find.text('Password must be at least 6 characters.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField).at(0), 'newpass123');
        await tester.enterText(find.byType(TextField).at(1), 'mismatch123');
        await tester.tap(find.text('Update Password'));
        await tester.pumpAndSettle();
        expect(
          find.text('Confirmation password does not match.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField).at(1), 'newpass123');
        await tester.tap(find.text('Update Password'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();

        expect(fakeAuth.updatedPassword, 'newpass123');
        expect(fakeAuth.signOutCount, 1);
        expect(container.read(passwordRecoveryProvider), isFalse);
        expect(find.text('Log In'), findsOneWidget);
        expect(
          find.text('Password updated! Please log in with your new password.'),
          findsOneWidget,
        );
        expect(find.text('tiara@example.com'), findsOneWidget);
      },
    );

    testWidgets(
      'AuthStartupGate opens UpdatePasswordScreen when passwordRecovery is active',
      (tester) async {
        _setPhoneViewport(tester);
        const recoveryUser = User(
          id: 'rec-user-2',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{},
          aud: 'authenticated',
          email: 'reset.user@example.com',
          createdAt: '2026-12-17T00:00:00Z',
        );
        final container = ProviderContainer(
          overrides: [
            authStateProvider.overrideWithValue(
              AsyncValue.data(
                const AuthState(
                  AuthChangeEvent.passwordRecovery,
                  null,
                ),
              ),
            ),
            currentSupabaseUserProvider.overrideWithValue(recoveryUser),
            initialPasswordRecoveryProvider.overrideWithValue(true),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: AuthStartupGate()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Create new password'), findsOneWidget);
        expect(find.text('reset.user@example.com'), findsOneWidget);
      },
    );
  });
}

class _FakeSupabaseAuthService extends SupabaseAuthService {
  String? updatedPassword;
  int signOutCount = 0;

  @override
  Future<void> changePassword(String newPassword) async {
    updatedPassword = newPassword;
  }

  @override
  Future<void> signOut() async {
    signOutCount += 1;
  }
}
