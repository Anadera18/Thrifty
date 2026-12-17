import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:thrifty/core/state/chat_provider.dart';
import 'package:thrifty/features/chat/presentation/screens/chat_with_seller_screen.dart';
import 'package:thrifty/features/product_detail/presentation/screens/product_detail.dart';

void main() {
  test('chat threadId is scoped to seller, buyer, and product', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(chatInboxProvider.notifier);
    const product = ProductDetailsData(
      id: 'prod-123',
      sellerId: 'seller-abc',
      sellerName: 'Toko Thrift',
      name: 'Denim Jacket',
      brand: 'Levi',
      price: 'Rp 150.000',
      distance: '1.2 km',
      rating: '4.9',
      grade: 'Grade A',
      placeholderColor: Color(0xFFD9E8EA),
      iconColor: Color(0xFF4F7880),
      icon: Icons.checkroom_rounded,
    );

    final tidA = notifier.threadIdFor(product, buyerId: 'buyer-1');
    final tidB = notifier.threadIdFor(product, buyerId: 'buyer-2');
    expect(tidA, 'seller-abc__buyer-1__prod-123');
    expect(tidB, 'seller-abc__buyer-2__prod-123');
    expect(tidA, isNot(tidB));
  });

  test('cannot initiate chat without a product id (no free-form chat room)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(chatInboxProvider.notifier);
    const noProduct = ProductDetailsData(
      id: '',
      sellerId: 'seller-abc',
      sellerName: 'Toko Thrift',
      name: 'Unknown',
      brand: 'THRIFTY',
      price: '-',
      distance: '',
      rating: '4.9',
      grade: 'Grade A',
      placeholderColor: Color(0xFFD9E8EA),
      iconColor: Color(0xFF4F7880),
      icon: Icons.checkroom_rounded,
    );

    expect(notifier.canInitiateProductChat(noProduct), isFalse);
  });

  testWidgets('ChatWithSellerScreen blocks sending when product id is empty', (
    tester,
  ) async {
    const noProduct = ProductDetailsData(
      id: '',
      sellerId: 'seller-abc',
      sellerName: 'Toko Thrift',
      name: 'No Product Chat',
      brand: 'THRIFTY',
      price: '-',
      distance: '',
      rating: '4.9',
      grade: 'Grade A',
      placeholderColor: Color(0xFFD9E8EA),
      iconColor: Color(0xFF4F7880),
      icon: Icons.checkroom_rounded,
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ChatWithSellerScreen(product: noProduct)),
      ),
    );
    await tester.pump();

    expect(
      find.text('Chat is only available for active product listings.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.send_rounded), findsNothing);
  });
}
