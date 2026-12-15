import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thrifty/core/models/product_model.dart';
import 'package:thrifty/core/state/cart_provider.dart';
import 'package:thrifty/core/state/chat_provider.dart';
import 'package:thrifty/core/state/notifications_provider.dart';
import 'package:thrifty/core/state/orders_provider.dart';
import 'package:thrifty/core/state/settings_provider.dart';
import 'package:thrifty/core/state/user_location_provider.dart';
import 'package:thrifty/features/auth/presentation/providers/auth_state_providers.dart';
import 'package:thrifty/features/product_detail/presentation/screens/product_detail.dart';

ProductModel _sampleProduct({
  String id = 'prod-1',
  int price = 85000,
  String sellerId = 'seller-1',
  String sellerName = 'Nadia Thrift',
}) {
  return ProductModel(
    id: id,
    name: 'Vintage Work Jacket',
    brand: 'Dickies',
    price: price,
    category: 'Jacket',
    grade: 'Grade A',
    description: 'Clean pre-loved canvas jacket.',
    imageUrls: const ['https://example.com/1.jpg', 'https://example.com/2.jpg'],
    distance: '1.4 km away',
    rating: '4.9',
    sellerId: sellerId,
    sellerName: sellerName,
    sellerAvatar: 'NT',
    pickupLocation: 'Lowokwaru, Malang',
    latitude: -7.9465,
    longitude: 112.6156,
    size: 'L',
    status: 'active',
  );
}

void main() {
  group('CartProvider', () {
    test('adds unique products, calculates total, removes and clears', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final first = _sampleProduct(id: 'p1', price: 85000);
      final second = _sampleProduct(id: 'p2', price: 45000);

      expect(container.read(cartProvider.notifier).add(first), isTrue);
      expect(container.read(cartProvider.notifier).add(first), isFalse);
      expect(container.read(cartProvider.notifier).add(second), isTrue);

      expect(container.read(cartProvider).length, 2);
      expect(container.read(cartTotalProvider), 130000);

      container.read(cartProvider.notifier).removeById('p1');
      expect(container.read(cartProvider).length, 1);
      expect(container.read(cartTotalProvider), 45000);

      container.read(cartProvider.notifier).clear();
      expect(container.read(cartProvider), isEmpty);
      expect(container.read(cartTotalProvider), 0);
    });
  });

  group('OrdersProvider', () {
    test('places order and updates status cleanly', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final product = _sampleProduct();
      final order = await container.read(ordersProvider.notifier).placeOrder(
            items: [product],
            subtotal: product.price,
            paymentMethod: 'QRIS',
            buyerName: 'Raka',
            pickupLocation: 'Lowokwaru, Malang',
            pickupNotes: 'Meet at coffee shop',
          );

      expect(order.id.startsWith('TRF-'), isTrue);
      expect(order.isActive, isTrue);
      expect(container.read(ordersProvider).length, 1);

      await container
          .read(ordersProvider.notifier)
          .updateStatus(order.id, OrderStatus.completed);
      final updated = container.read(ordersProvider).first;
      expect(updated.status, OrderStatus.completed);
      expect(updated.isActive, isFalse);
    });
  });

  group('ChatInboxProvider', () {
    test('creates thread per seller+product and appends messages', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final details = ProductDetailsData.fromModel(_sampleProduct());
      final thread =
          container.read(chatInboxProvider.notifier).ensureThread(details);

      expect(thread.peerName, 'Nadia Thrift');
      expect(thread.messages.length, 1);

      await container
          .read(chatInboxProvider.notifier)
          .sendMessage(details, 'Hi, is it still available?');

      final threads = container.read(chatInboxProvider);
      expect(threads.length, 1);
      expect(threads.first.messages.length, 2);
      expect(threads.first.messages.last.fromCurrentUser, isTrue);
      expect(threads.first.messages.last.text, 'Hi, is it still available?');
    });
  });

  group('NotificationsProvider', () {
    test('tracks unread count and marks items read', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialUnread = container.read(unreadNotificationsCountProvider);
      container.read(notificationsProvider.notifier).add(
            title: 'Order confirmed',
            message: 'Meetup scheduled.',
            category: AppNotificationCategory.order,
          );
      expect(
        container.read(unreadNotificationsCountProvider),
        initialUnread + 1,
      );

      container.read(notificationsProvider.notifier).markAllRead();
      expect(container.read(unreadNotificationsCountProvider), 0);
    });
  });

  group('UserLocationNotifier radius', () {
    test('updates and clears discovery radius', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(userLocationProvider).radiusKm, isNull);
      container.read(userLocationProvider.notifier).setRadius(10);
      expect(container.read(userLocationProvider).radiusKm, 10);

      container.read(userLocationProvider.notifier).setRadius(null);
      expect(container.read(userLocationProvider).radiusKm, isNull);
    });
  });

  group('ProductDetailsData model conversion', () {
    test('preserves sellerId, category, rawPrice, and imageUrls', () {
      final original = _sampleProduct();
      final details = ProductDetailsData.fromModel(original);
      final roundTrip = details.toModel();

      expect(roundTrip.id, original.id);
      expect(roundTrip.sellerId, original.sellerId);
      expect(roundTrip.price, original.price);
      expect(roundTrip.category, original.category);
      expect(roundTrip.imageUrls, original.imageUrls);
      expect(details.icon, Icons.checkroom_rounded);
    });
  });

  group('AppSettingsProvider', () {
    test('updates notification toggles and pickup preference', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(appSettingsProvider).pickupPreference, 'Meet in public');
      container.read(appSettingsProvider.notifier).setPushNotifications(false);
      container.read(appSettingsProvider.notifier).setPriceAlerts(true);
      container.read(appSettingsProvider.notifier).setPickupPreference('Flexible');

      final state = container.read(appSettingsProvider);
      expect(state.pushNotifications, isFalse);
      expect(state.priceAlerts, isTrue);
      expect(state.pickupPreference, 'Flexible');
    });
  });

  group('AccountModeOverrideProvider', () {
    test('switches between Seller and Buyer mode', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(currentSupabaseRoleProvider), isNull);

      await container
          .read(accountModeOverrideProvider.notifier)
          .switchMode('seller');
      expect(container.read(currentSupabaseRoleProvider), 'seller');

      await container
          .read(accountModeOverrideProvider.notifier)
          .switchMode('buyer');
      expect(container.read(currentSupabaseRoleProvider), 'buyer');
    });
  });
}
