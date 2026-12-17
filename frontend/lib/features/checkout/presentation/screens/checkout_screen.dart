import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/models/product_model.dart';
import '../../../../core/state/cart_provider.dart';
import '../../../../core/state/notifications_provider.dart';
import '../../../../core/state/orders_provider.dart';
import '../../../../core/state/user_location_provider.dart';
import '../../../../shared/widgets/osm_location_picker_sheet.dart';
import '../../../auth/presentation/providers/auth_state_providers.dart';
import '../../../orders/presentation/screens/order_confirmation_screen.dart';
import '../widgets/qris_payment_sheet.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _teal = Color(0xFF0E3436);
const _line = Color(0xFFE5E3EF);
const _cyan = Color(0xFFCFF5FA);

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.subtotal,
    required this.itemCount,
    this.items = const <ProductModel>[],
  });

  final int subtotal;
  final int itemCount;
  final List<ProductModel> items;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String _paymentMethod = 'QRIS';
  bool _placingOrder = false;
  String? _customBuyerName;
  String? _customPickupArea;
  String _pickupNotes = 'Arrange a public meetup with the seller';

  String _resolvedBuyerName() {
    if (_customBuyerName != null && _customBuyerName!.trim().isNotEmpty) {
      return _customBuyerName!.trim();
    }
    final profile = ref.watch(currentSupabaseProfileProvider).value;
    final displayName = profile?['display_name']?.toString().trim();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    final email = ref.watch(currentSupabaseUserProvider)?.email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return 'Thrifty Buyer';
  }

  String _resolvedPickupArea() {
    if (_customPickupArea != null && _customPickupArea!.trim().isNotEmpty) {
      return _customPickupArea!.trim();
    }
    final userLoc = ref.watch(userLocationProvider);
    if (userLoc.hasLocation && userLoc.label.trim().isNotEmpty) {
      return userLoc.label.trim();
    }
    if (widget.items.isNotEmpty &&
        widget.items.first.pickupLocation.trim().isNotEmpty) {
      return widget.items.first.pickupLocation.trim();
    }
    return 'Bandung / Malang Public Meetup';
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.subtotal;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        title: Text('Checkout', style: _titleStyle(21)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          _sectionCard(
            title: 'Pickup details',
            icon: Icons.location_on_outlined,
            trailing: TextButton(
              onPressed: _openMeetupEditor,
              child: Text(
                'Edit',
                style: _bodyStyle(11, color: _teal, weight: FontWeight.w800),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.place_rounded, size: 19, color: _teal),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolvedBuyerName(),
                        style: _bodyStyle(12, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_resolvedPickupArea()} · $_pickupNotes',
                        style: _bodyStyle(10, color: _muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          _sectionCard(
            title: 'Payment method',
            icon: Icons.account_balance_wallet_outlined,
            child: Column(
              children: [
                _paymentOption(
                  'QRIS',
                  'Instant QRIS demo code · Scan & confirm payment',
                  Icons.qr_code_2_rounded,
                ),
                const Divider(height: 1, color: _line),
                _paymentOption(
                  'Bank transfer',
                  'Virtual account transfer',
                  Icons.account_balance_outlined,
                ),
                const Divider(height: 1, color: _line),
                _paymentOption(
                  'Cash at meetup',
                  'Pay the seller when you collect the item',
                  Icons.payments_outlined,
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          _sectionCard(
            title: 'Order summary',
            icon: Icons.receipt_long_outlined,
            child: Column(
              children: [
                _summaryRow(
                  'Items (${widget.itemCount})',
                  _rupiah(widget.subtotal),
                ),
                const SizedBox(height: 9),
                _summaryRow('Pickup', 'Free'),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: _line),
                ),
                _summaryRow('Total', _rupiah(total), emphasized: true),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _cyan.withValues(alpha: .42),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined, size: 18, color: _teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Confirm the item and meetup details with the seller. Payment processing is a demo in this build.',
                    style: _bodyStyle(10, color: _teal),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 11, 18, 12),
          decoration: const BoxDecoration(
            color: _surface,
            border: Border(top: BorderSide(color: _line)),
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'TOTAL',
                    style: _bodyStyle(
                      9,
                      color: _muted,
                      weight: FontWeight.w800,
                    ),
                  ),
                  Text(_rupiah(total), style: _titleStyle(15)),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FilledButton(
                  onPressed: _placingOrder ? null : _placeOrder,
                  style: FilledButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _placingOrder
                        ? 'Placing order…'
                        : (_paymentMethod == 'QRIS'
                            ? 'Pay with QRIS'
                            : 'Place order'),
                    style: _bodyStyle(
                      12,
                      color: Colors.white,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    Widget? trailing,
    required Widget child,
  }) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: _teal),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                title,
                style: _bodyStyle(13, weight: FontWeight.w800),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
        const SizedBox(height: 11),
        child,
      ],
    ),
  );

  Widget _paymentOption(String name, String detail, IconData icon) {
    final selected = _paymentMethod == name;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: _teal),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: _bodyStyle(11, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(detail, style: _bodyStyle(9, color: _muted)),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? _teal : _muted,
              size: 19,
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool emphasized = false}) =>
      Row(
        children: [
          Text(
            label,
            style: _bodyStyle(
              emphasized ? 12 : 10,
              color: emphasized ? _ink : _muted,
              weight: emphasized ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: _bodyStyle(emphasized ? 13 : 10, weight: FontWeight.w800),
          ),
        ],
      );

  Future<void> _openMeetupEditor() async {
    final buyerController = TextEditingController(text: _resolvedBuyerName());
    final areaController = TextEditingController(text: _resolvedPickupArea());
    final notesController = TextEditingController(text: _pickupNotes);

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          18 + MediaQuery.of(sheetCtx).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Edit meetup details', style: _titleStyle(16)),
              const SizedBox(height: 12),
              TextField(
                controller: buyerController,
                decoration: InputDecoration(
                  labelText: 'Buyer name',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: areaController,
                decoration: InputDecoration(
                  labelText: 'Meetup location / area',
                  filled: true,
                  fillColor: _bg,
                  suffixIcon: IconButton(
                    tooltip: 'Pick on map',
                    icon: const Icon(Icons.map_outlined, color: _teal),
                    onPressed: () async {
                      final picked = await OsmLocationPickerSheet.show(
                        sheetCtx,
                        initialPoint: ref.read(userLocationProvider).point,
                        initialAddress: areaController.text,
                      );
                      if (picked != null) {
                        areaController.text = picked.address;
                        ref
                            .read(userLocationProvider.notifier)
                            .setManual(picked.point, picked.address);
                      }
                    },
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Meetup note',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(true),
                  style: FilledButton.styleFrom(backgroundColor: _teal),
                  child: const Text('Save details'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true && mounted) {
      setState(() {
        _customBuyerName = buyerController.text.trim();
        _customPickupArea = areaController.text.trim();
        if (notesController.text.trim().isNotEmpty) {
          _pickupNotes = notesController.text.trim();
        }
      });
    }
    buyerController.dispose();
    areaController.dispose();
    notesController.dispose();
  }

  Future<void> _placeOrder() async {
    final buyer = _resolvedBuyerName();
    if (_paymentMethod == 'QRIS') {
      final firstSeller = widget.items.isNotEmpty
          ? widget.items.first.sellerName.trim()
          : '';
      final merchant = widget.items.length == 1 && firstSeller.isNotEmpty
          ? 'Thrifty · $firstSeller'
          : 'Thrifty Preloved';
      final paid = await QrisPaymentSheet.show(
        context,
        amount: widget.subtotal,
        buyerName: buyer,
        merchantName: merchant,
      );
      if (paid != true || !mounted) return;
    }
    setState(() => _placingOrder = true);
    final pickup = _resolvedPickupArea();
    final order = await ref.read(ordersProvider.notifier).placeOrder(
          items: widget.items,
          subtotal: widget.subtotal,
          paymentMethod: _paymentMethod,
          buyerName: buyer,
          pickupLocation: pickup,
          pickupNotes: _pickupNotes,
        );
    for (final item in widget.items) {
      ref.read(cartProvider.notifier).remove(item);
    }
    if (widget.items.isEmpty) {
      ref.read(cartProvider.notifier).clear();
    }
    ref.read(notificationsProvider.notifier).add(
          title: 'Pending Transaction · Order ${order.id}',
          message:
              'Pembayaran $_paymentMethod untuk ${widget.itemCount} item di $pickup diterima. Menunggu konfirmasi pertemuan seller & penerimaan produk oleh buyer.',
          category: AppNotificationCategory.order,
        );
    if (!mounted) return;
    setState(() => _placingOrder = false);
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => OrderConfirmationScreen(order: order),
      ),
    );
  }
}

String _rupiah(int amount) =>
    'Rp ${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
TextStyle _titleStyle(double size) => GoogleFonts.plusJakartaSans(
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: _ink,
);
TextStyle _bodyStyle(
  double size, {
  Color color = _ink,
  FontWeight weight = FontWeight.w500,
}) => GoogleFonts.plusJakartaSans(
  fontSize: size,
  fontWeight: weight,
  color: color,
);
