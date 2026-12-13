import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_model.dart';

enum OrderStatus {
  pendingMeetup('Pending Meetup'),
  readyForPickup('Ready for Pickup'),
  completed('Completed'),
  cancelled('Cancelled');

  const OrderStatus(this.label);
  final String label;

  static OrderStatus fromString(String? raw) {
    for (final val in OrderStatus.values) {
      if (val.name == raw || val.label == raw) return val;
    }
    return OrderStatus.pendingMeetup;
  }
}

class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.items,
    required this.subtotal,
    required this.paymentMethod,
    required this.buyerName,
    required this.pickupLocation,
    required this.pickupNotes,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final List<ProductModel> items;
  final int subtotal;
  final String paymentMethod;
  final String buyerName;
  final String pickupLocation;
  final String pickupNotes;
  final OrderStatus status;
  final DateTime createdAt;

  bool get isActive =>
      status == OrderStatus.pendingMeetup ||
      status == OrderStatus.readyForPickup;

  OrderRecord copyWith({OrderStatus? status}) => OrderRecord(
    id: id,
    items: items,
    subtotal: subtotal,
    paymentMethod: paymentMethod,
    buyerName: buyerName,
    pickupLocation: pickupLocation,
    pickupNotes: pickupNotes,
    status: status ?? this.status,
    createdAt: createdAt,
  );
}

class OrdersNotifier extends Notifier<List<OrderRecord>> {
  @override
  List<OrderRecord> build() => const <OrderRecord>[];

  Future<OrderRecord> placeOrder({
    required List<ProductModel> items,
    required int subtotal,
    required String paymentMethod,
    required String buyerName,
    required String pickupLocation,
    required String pickupNotes,
  }) async {
    final id = _generateOrderCode();
    final record = OrderRecord(
      id: id,
      items: List.unmodifiable(items),
      subtotal: subtotal,
      paymentMethod: paymentMethod,
      buyerName: buyerName,
      pickupLocation: pickupLocation,
      pickupNotes: pickupNotes,
      status: OrderStatus.pendingMeetup,
      createdAt: DateTime.now(),
    );

    // Best-effort sync to Supabase if optional 005_orders_and_chat.sql is applied
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user != null) {
        await client.from('orders').insert({
          'order_code': id,
          'buyer_id': user.id,
          'buyer_name': buyerName,
          'seller_id': items.isNotEmpty && items.first.sellerId.isNotEmpty
              ? items.first.sellerId
              : null,
          'product_ids': items.map((e) => e.id).toList(),
          'subtotal': subtotal,
          'payment_method': paymentMethod,
          'pickup_location': pickupLocation,
          'pickup_notes': pickupNotes,
          'status': record.status.label,
        });
      }
    } catch (_) {
      // Optional table not provisioned yet; session order state still succeeds cleanly.
    }

    state = List.unmodifiable([record, ...state]);
    return record;
  }

  Future<void> updateStatus(String orderId, OrderStatus nextStatus) async {
    state = List.unmodifiable(
      state.map((o) => o.id == orderId ? o.copyWith(status: nextStatus) : o),
    );
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser != null) {
        await client
            .from('orders')
            .update({'status': nextStatus.label})
            .eq('order_code', orderId);
      }
    } catch (_) {}
  }

  static String _generateOrderCode() {
    final rng = Random();
    final numPart = (100000 + rng.nextInt(900000)).toString();
    return 'TRF-$numPart';
  }
}

final ordersProvider = NotifierProvider<OrdersNotifier, List<OrderRecord>>(
  OrdersNotifier.new,
);
