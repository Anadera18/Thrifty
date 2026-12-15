import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:thrifty/features/auth/presentation/providers/auth_state_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/state/notifications_provider.dart';
import '../../../../core/state/orders_provider.dart';
import '../../../chat/presentation/screens/chat_with_seller_screen.dart';
import '../../../product_detail/presentation/screens/product_detail.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _darkTeal = Color(0xFF0E3436);
const _green = Color(0xFF14532D);
const _cyanSoft = Color(0xFFCFF5FA);
const _line = Color(0xFFE5E3EF);

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  int _tab = 0; // 0: Active, 1: History

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(ordersProvider.notifier).refreshFromSupabase();
    });
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(ordersProvider);
    final filtered = orders
        .where((o) => _tab == 0 ? o.isActive : !o.isActive)
        .toList();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh orders',
            onPressed: () =>
                ref.read(ordersProvider.notifier).refreshFromSupabase(),
            icon: const Icon(Icons.refresh_rounded, color: _darkTeal),
          ),
        ],
        title: Text(
          ref.watch(currentSupabaseRoleProvider) == 'seller'
              ? 'Seller Orders & Payments'
              : 'My Orders',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF0F2),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  _tabButton(
                    'Active (${orders.where((o) => o.isActive).length})',
                    0,
                  ),
                  _tabButton(
                    'History (${orders.where((o) => !o.isActive).length})',
                    1,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(
                              color: _cyanSoft,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.receipt_long_outlined,
                              size: 34,
                              color: _darkTeal,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _tab == 0
                                ? 'No active orders yet'
                                : 'No completed or cancelled orders',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Items you check out for local meetup will appear here.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _orderCard(filtered[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? _darkTeal : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : _ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _orderCard(OrderRecord order) {
    final first = order.items.isNotEmpty ? order.items.first : null;
    final badgeColor = order.status == OrderStatus.completed
        ? const Color(0xFFE6F3E8)
        : order.status == OrderStatus.cancelled
            ? const Color(0xFFFEE2E2)
            : _cyanSoft;
    final badgeText = order.status == OrderStatus.completed
        ? _green
        : order.status == OrderStatus.cancelled
            ? const Color(0xFFB91C1C)
            : _darkTeal;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                order.id,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  order.status.label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: badgeText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (first != null)
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: first.imageUrls.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: first.imageUrls.first,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => _thumbFallback(),
                          )
                        : _thumbFallback(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.items.length == 1
                            ? first.name
                            : '${first.name} + ${order.items.length - 1} more',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${order.paymentMethod} · ${order.pickupLocation}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(fontSize: 11, color: _muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _rupiah(order.subtotal),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _darkTeal,
                        ),
                      ),
                      if (ref.watch(currentSupabaseRoleProvider) == 'seller') ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: order.status == OrderStatus.cancelled
                                ? const Color(0xFFFFEFEF)
                                : const Color(0xFFEAF3EC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                order.status == OrderStatus.cancelled
                                    ? Icons.cancel_outlined
                                    : Icons.payments_outlined,
                                size: 13,
                                color: order.status == OrderStatus.cancelled
                                    ? const Color(0xFFC23B3B)
                                    : _green,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  order.status == OrderStatus.cancelled
                                      ? 'Order cancelled'
                                      : order.status == OrderStatus.completed
                                          ? 'Payment confirmed (${order.paymentMethod})'
                                          : order.status == OrderStatus.readyForPickup
                                              ? 'Processed · Ready for pickup'
                                              : order.paymentMethod
                                                      .toLowerCase()
                                                      .contains('cash')
                                                  ? 'Meetup payment (COD) · Needs processing'
                                                  : 'Payment received via ${order.paymentMethod}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: order.status == OrderStatus.cancelled
                                        ? const Color(0xFFC23B3B)
                                        : _green,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          if (order.isActive) ...[
            const SizedBox(height: 12),
            if (ref.watch(currentSupabaseRoleProvider) == 'seller')
              Row(
                children: [
                  if (order.status == OrderStatus.pendingMeetup) ...[
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          ref
                              .read(ordersProvider.notifier)
                              .updateStatus(order.id, OrderStatus.readyForPickup);
                          ref.read(notificationsProvider.notifier).add(
                            title: 'Order ${order.id} processed',
                            message:
                                '${order.items.isNotEmpty ? order.items.first.name : 'Order item'} is ready for pickup (${order.paymentMethod}).',
                            category: AppNotificationCategory.order,
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: _darkTeal,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Mark Processed'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        ref
                            .read(ordersProvider.notifier)
                            .updateStatus(order.id, OrderStatus.completed);
                        ref.read(notificationsProvider.notifier).add(
                          title: 'Payment confirmed · ${order.id}',
                          message:
                              '${_rupiah(order.subtotal)} settled via ${order.paymentMethod}. Order completed.',
                          category: AppNotificationCategory.order,
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Confirm Payment'),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  if (first != null)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChatWithSellerScreen(
                                product: ProductDetailsData.fromModel(first),
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _line),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Chat Seller'),
                      ),
                    ),
                  if (first != null) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        ref
                            .read(ordersProvider.notifier)
                            .updateStatus(order.id, OrderStatus.completed);
                        ref.read(notificationsProvider.notifier).add(
                          title: 'Order ${order.id} completed',
                          message:
                              'Thanks for confirming meetup pickup for ${order.items.isNotEmpty ? order.items.first.name : 'your order'}.',
                          category: AppNotificationCategory.order,
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Mark Received'),
                    ),
                  ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Cancel order',
                  onPressed: () {
                    ref
                        .read(ordersProvider.notifier)
                        .updateStatus(order.id, OrderStatus.cancelled);
                    ref.read(notificationsProvider.notifier).add(
                      title: 'Order ${order.id} cancelled',
                      message: 'This reservation has been moved to your order history.',
                      category: AppNotificationCategory.order,
                    );
                  },
                  icon: const Icon(Icons.close_rounded, color: Color(0xFFB91C1C)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _thumbFallback() => Container(
    color: const Color(0xFFD9E8EA),
    child: const Icon(Icons.checkroom_rounded, color: Color(0xFF4F7880)),
  );

  String _rupiah(int amount) =>
      'Rp ${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
}
