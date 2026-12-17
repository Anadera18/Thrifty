import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product_model.dart';
import 'notifications_provider.dart';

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
    this.sellerConfirmed = false,
    this.buyerConfirmed = false,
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
  final bool sellerConfirmed;
  final bool buyerConfirmed;

  bool get isActive =>
      status == OrderStatus.pendingMeetup ||
      status == OrderStatus.readyForPickup;

  bool get isFullyConfirmed => sellerConfirmed && buyerConfirmed;

  OrderRecord copyWith({
    OrderStatus? status,
    bool? sellerConfirmed,
    bool? buyerConfirmed,
  }) => OrderRecord(
    id: id,
    items: items,
    subtotal: subtotal,
    paymentMethod: paymentMethod,
    buyerName: buyerName,
    pickupLocation: pickupLocation,
    pickupNotes: pickupNotes,
    status: status ?? this.status,
    createdAt: createdAt,
    sellerConfirmed: sellerConfirmed ?? this.sellerConfirmed,
    buyerConfirmed: buyerConfirmed ?? this.buyerConfirmed,
  );
}

class OrdersNotifier extends Notifier<List<OrderRecord>> {
  RealtimeChannel? _channel;
  String? _subscribedUserId;

  @override
  List<OrderRecord> build() {
    ref.onDispose(_unsubscribeRealtime);
    return const <OrderRecord>[];
  }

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
          'seller_confirmed': false,
          'buyer_confirmed': false,
        });
      }
    } catch (_) {
      // Optional table not provisioned yet; session order state still succeeds cleanly.
    }

    state = List.unmodifiable([record, ...state]);
    return record;
  }

  Future<OrderRecord?> confirmSellerMeetup(
    String orderId, {
    required bool confirmed,
  }) async {
    OrderRecord? updated;
    state = List.unmodifiable(
      state.map((o) {
        if (o.id != orderId) return o;
        final nextSeller = confirmed;
        final nextStatus = (nextSeller && o.buyerConfirmed)
            ? OrderStatus.completed
            : (nextSeller
                ? OrderStatus.readyForPickup
                : OrderStatus.pendingMeetup);
        updated = o.copyWith(
          sellerConfirmed: nextSeller,
          status: nextStatus,
        );
        return updated!;
      }),
    );
    if (updated != null) {
      await _syncOrderConfirmation(updated!);
    }
    return updated;
  }

  Future<OrderRecord?> confirmBuyerReceived(
    String orderId, {
    required bool confirmed,
  }) async {
    OrderRecord? updated;
    state = List.unmodifiable(
      state.map((o) {
        if (o.id != orderId) return o;
        final nextBuyer = confirmed;
        final nextStatus = (o.sellerConfirmed && nextBuyer)
            ? OrderStatus.completed
            : (o.sellerConfirmed || nextBuyer
                ? OrderStatus.readyForPickup
                : OrderStatus.pendingMeetup);
        updated = o.copyWith(
          buyerConfirmed: nextBuyer,
          status: nextStatus,
        );
        return updated!;
      }),
    );
    if (updated != null) {
      await _syncOrderConfirmation(updated!);
    }
    return updated;
  }

  Future<void> _syncOrderConfirmation(OrderRecord order) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser != null) {
        await client
            .from('orders')
            .update({
              'status': order.status.label,
              'seller_confirmed': order.sellerConfirmed,
              'buyer_confirmed': order.buyerConfirmed,
            })
            .eq('order_code', order.id);
      }
    } catch (_) {}
  }

  Future<void> updateStatus(String orderId, OrderStatus nextStatus) async {
    state = List.unmodifiable(
      state.map(
        (o) => o.id == orderId
            ? o.copyWith(
                status: nextStatus,
                sellerConfirmed: nextStatus == OrderStatus.completed
                    ? true
                    : o.sellerConfirmed,
                buyerConfirmed: nextStatus == OrderStatus.completed
                    ? true
                    : o.buyerConfirmed,
              )
            : o,
      ),
    );
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser != null) {
        await client
            .from('orders')
            .update({
              'status': nextStatus.label,
              if (nextStatus == OrderStatus.completed) 'seller_confirmed': true,
              if (nextStatus == OrderStatus.completed) 'buyer_confirmed': true,
            })
            .eq('order_code', orderId);
      }
    } catch (_) {}
  }

  void startRealtime() {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      if (_channel != null && _subscribedUserId == user.id) return;

      _unsubscribeRealtime();
      _subscribedUserId = user.id;

      _channel = client
          .channel('public:orders:${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'orders',
            callback: (payload) {
              final row = payload.newRecord;
              final buyerId = row['buyer_id']?.toString() ?? '';
              final sellerId = row['seller_id']?.toString() ?? '';
              if (buyerId != user.id && sellerId != user.id) return;

              final code = row['order_code']?.toString() ?? '';
              final alreadyKnown = state.any((o) => o.id == code);
              if (!alreadyKnown && sellerId == user.id && code.isNotEmpty) {
                final buyerName = row['buyer_name']?.toString() ?? 'Buyer';
                final method = row['payment_method']?.toString() ?? 'QRIS';
                ref.read(notificationsProvider.notifier).add(
                  title: 'Pending Transaction · $code',
                  message:
                      'Pesanan baru masuk dari $buyerName ($method). Silakan temui pelanggan dan konfirmasi transaksi.',
                  category: AppNotificationCategory.order,
                );
              }
              refreshFromSupabase();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'orders',
            callback: (payload) {
              final row = payload.newRecord;
              final buyerId = row['buyer_id']?.toString() ?? '';
              final sellerId = row['seller_id']?.toString() ?? '';
              if (buyerId != user.id && sellerId != user.id) return;

              final code = row['order_code']?.toString() ?? '';
              OrderRecord? prev;
              for (final o in state) {
                if (o.id == code) {
                  prev = o;
                  break;
                }
              }
              if (prev != null) {
                final nextSeller = row['seller_confirmed'] == true;
                final nextBuyer = row['buyer_confirmed'] == true;
                final nextStatus =
                    OrderStatus.fromString(row['status']?.toString());
                if (nextStatus == OrderStatus.completed &&
                    prev.status != OrderStatus.completed) {
                  ref.read(notificationsProvider.notifier).add(
                    title: 'Transaksi Selesai · $code',
                    message:
                        'Kedua pihak telah mengonfirmasi Order $code. Transaksi selesai!',
                    category: AppNotificationCategory.order,
                  );
                } else if (nextSeller && !prev.sellerConfirmed && buyerId == user.id) {
                  ref.read(notificationsProvider.notifier).add(
                    title: 'Pending Transaction · $code',
                    message:
                        'Seller sudah konfirmasi pertemuan & transaksi. Segera tekan Selesaikan Transaksi jika produk sudah diterima.',
                    category: AppNotificationCategory.order,
                  );
                } else if (nextBuyer && !prev.buyerConfirmed && sellerId == user.id) {
                  ref.read(notificationsProvider.notifier).add(
                    title: 'Pending Transaction · $code',
                    message:
                        'Buyer sudah konfirmasi menerima produk. Silakan konfirmasi pertemuan & transaksi.',
                    category: AppNotificationCategory.order,
                  );
                }
              }
              refreshFromSupabase();
            },
          )
          .subscribe();
    } catch (_) {
      // Supabase not initialized in widget tests.
    }
  }

  void _unsubscribeRealtime() {
    try {
      if (_channel != null) {
        Supabase.instance.client.removeChannel(_channel!);
      }
    } catch (_) {}
    _channel = null;
    _subscribedUserId = null;
  }

  Future<void> refreshFromSupabase() async {
    startRealtime();
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      final rows = await client
          .from('orders')
          .select()
          .order('created_at', ascending: false);

      final allIds = <String>{};
      for (final row in rows) {
        final ids = row['product_ids'];
        if (ids is List) {
          for (final id in ids) {
            if (id != null && id.toString().isNotEmpty) {
              allIds.add(id.toString());
            }
          }
        }
      }

      final productsById = <String, ProductModel>{};
      if (allIds.isNotEmpty) {
        final prodRows = await client
            .from('products')
            .select()
            .inFilter('id', allIds.toList());
        for (final row in prodRows) {
          final model = ProductModel.fromSupabase(Map<String, dynamic>.from(row));
          productsById[model.id] = model;
        }
      }

      final remoteOrders = rows.map((row) {
        final idsRaw = row['product_ids'];
        final items = <ProductModel>[];
        if (idsRaw is List) {
          for (final id in idsRaw) {
            final matched = productsById[id?.toString() ?? ''];
            if (matched != null) items.add(matched);
          }
        }
        return OrderRecord(
          id: row['order_code']?.toString() ?? row['id']?.toString() ?? '',
          items: List.unmodifiable(items),
          subtotal: (row['subtotal'] as num?)?.toInt() ?? 0,
          paymentMethod: row['payment_method']?.toString() ?? 'QRIS',
          buyerName: row['buyer_name']?.toString() ?? 'Buyer',
          pickupLocation: row['pickup_location']?.toString() ?? '',
          pickupNotes: row['pickup_notes']?.toString() ?? '',
          status: OrderStatus.fromString(row['status']?.toString()),
          createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
              DateTime.now(),
          sellerConfirmed: row['seller_confirmed'] == true ||
              OrderStatus.fromString(row['status']?.toString()) ==
                  OrderStatus.completed,
          buyerConfirmed: row['buyer_confirmed'] == true ||
              OrderStatus.fromString(row['status']?.toString()) ==
                  OrderStatus.completed,
        );
      }).toList();

      final remoteCodes = remoteOrders.map((e) => e.id).toSet();
      final localOnly = state.where((e) => !remoteCodes.contains(e.id));
      state = List.unmodifiable([...remoteOrders, ...localOnly]);
    } catch (_) {
      // Optional 005_orders_and_chat.sql table not provisioned yet or offline.
    }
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
