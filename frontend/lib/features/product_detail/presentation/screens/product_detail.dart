import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/models/product_model.dart';
import '../../../../core/state/cart_provider.dart';
import '../../../../core/state/chat_provider.dart';
import '../../../../shared/config/map_config.dart';
import '../../../../shared/widgets/app_network_image.dart';
import '../../../../shared/widgets/osm_map_view.dart';
import '../../../chat/presentation/screens/chat_with_seller_screen.dart';
import '../../../checkout/presentation/screens/cart_screen.dart';
import '../../../profile/presentation/screens/seller_store_screen.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _teal = Color(0xFF0E3436);
const _green = Color(0xFF14532D);
const _line = Color(0xFFE5E3EF);
const _cyan = Color(0xFFCFF5FA);

class ProductDetailsData {
  const ProductDetailsData({
    this.id = '',
    required this.name,
    required this.brand,
    required this.price,
    this.rawPrice = 0,
    this.category = 'T-Shirt',
    required this.distance,
    required this.rating,
    required this.grade,
    required this.placeholderColor,
    required this.iconColor,
    required this.icon,
    this.imageUrl,
    this.imageUrls = const [],
    this.description,
    this.sellerId = '',
    this.sellerName = 'Seller',
    this.sellerAvatar = 'S',
    this.size = 'L',
    this.pickupLocation = 'Lowokwaru, Malang',
    this.latitude,
    this.longitude,
  });

  final String id;
  final String name;
  final String brand;
  final String price;
  final int rawPrice;
  final String category;
  final String distance;
  final String rating;
  final String grade;
  final Color placeholderColor;
  final Color iconColor;
  final IconData icon;
  final String? imageUrl;
  final List<String> imageUrls;
  final String? description;
  final String sellerId;
  final String sellerName;
  final String sellerAvatar;
  final String size;
  final String pickupLocation;
  final double? latitude;
  final double? longitude;

  int get resolvedPrice => rawPrice > 0
      ? rawPrice
      : int.tryParse(price.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  ProductModel toModel() => ProductModel(
    id: id.isNotEmpty ? id : 'local_${name.hashCode}',
    name: name,
    brand: brand,
    price: resolvedPrice,
    category: category,
    grade: grade,
    description: description ?? '',
    imageUrls: imageUrls.isNotEmpty
        ? imageUrls
        : (imageUrl != null && imageUrl!.isNotEmpty ? [imageUrl!] : const []),
    distance: distance,
    rating: rating,
    sellerId: sellerId,
    sellerName: sellerName,
    sellerAvatar: sellerAvatar,
    pickupLocation: pickupLocation,
    latitude: latitude,
    longitude: longitude,
    size: size,
    status: 'active',
  );

  factory ProductDetailsData.fromModel(ProductModel model) {
    return ProductDetailsData(
      id: model.id,
      name: model.name,
      brand: model.brand,
      price: model.formattedPrice,
      rawPrice: model.price,
      category: model.category,
      distance: model.distance,
      rating: model.rating,
      grade: model.grade,
      imageUrl: model.imageUrls.isEmpty ? null : model.imageUrls.first,
      imageUrls: model.imageUrls,
      description: model.description,
      sellerId: model.sellerId,
      sellerName: model.sellerName,
      sellerAvatar: model.sellerAvatar,
      size: model.size,
      pickupLocation: model.pickupLocation,
      latitude: model.latitude,
      longitude: model.longitude,
      placeholderColor: const Color(0xFFD9E8EA),
      iconColor: const Color(0xFF4F7880),
      icon: Icons.checkroom_rounded,
    );
  }
}

class SavedProductsStore {
  SavedProductsStore._();

  static final ValueNotifier<List<ProductDetailsData>> items =
      ValueNotifier<List<ProductDetailsData>>(<ProductDetailsData>[]);

  static bool contains(ProductDetailsData product) =>
      items.value.any((item) => item.name == product.name);

  static void toggle(ProductDetailsData product) {
    final next = List<ProductDetailsData>.of(items.value);
    if (contains(product)) {
      next.removeWhere((item) => item.name == product.name);
    } else {
      next.add(product);
    }
    items.value = List.unmodifiable(next);
  }
}

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.product,
    this.onAddToCart,
  });

  final ProductDetailsData product;
  final VoidCallback? onAddToCart;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  late bool _saved;
  int _heroPage = 0;

  @override
  void initState() {
    super.initState();
    _saved = SavedProductsStore.contains(widget.product);
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final galleryUrls = product.imageUrls.isNotEmpty
        ? product.imageUrls
        : (product.imageUrl != null && product.imageUrl!.isNotEmpty
              ? [product.imageUrl!]
              : const <String>[]);

    return Scaffold(
      backgroundColor: _bg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 320,
            backgroundColor: _bg,
            elevation: 0,
            leading: _roundAction(
              Icons.arrow_back_rounded,
              () => Navigator.pop(context),
            ),
            actions: [
              _roundAction(
                _saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                _toggleSaved,
                color: _saved ? const Color(0xFFDC2626) : _teal,
              ),
              const SizedBox(width: 10),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (galleryUrls.isNotEmpty)
                    PageView.builder(
                      itemCount: galleryUrls.length,
                      onPageChanged: (index) =>
                          setState(() => _heroPage = index),
                      itemBuilder: (context, index) => AppNetworkImage(
                        imageUrl: galleryUrls[index],
                        fit: BoxFit.cover,
                        fallback: _fallbackHero(product),
                      ),
                    )
                  else
                    _fallbackHero(product),
                  Positioned(
                    left: 18,
                    bottom: 18,
                    child: _pill(
                      Icons.verified_rounded,
                      'CONDITION CHECKED',
                      _teal,
                      Colors.white,
                    ),
                  ),
                  if (galleryUrls.length > 1)
                    Positioned(
                      right: 18,
                      bottom: 52,
                      child: _pill(
                        Icons.photo_library_outlined,
                        '${_heroPage + 1} / ${galleryUrls.length}',
                        Colors.black54,
                        Colors.white,
                      ),
                    ),
                  if (!product.distance.startsWith('Location not set'))
                    Positioned(
                      right: 18,
                      bottom: 18,
                      child: _pill(
                        Icons.location_on_outlined,
                        product.distance,
                        Colors.white,
                        _teal,
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 18, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.brand.toUpperCase(),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .7,
                            color: _teal,
                          ),
                        ),
                      ),
                      const Icon(Icons.star_rounded, size: 16, color: _green),
                      const SizedBox(width: 3),
                      Text(
                        product.rating,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(product.name, style: _titleStyle(22)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        product.price,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F3E8),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Preloved • Size ${product.size}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _green,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _gradeCard(product.grade),
                  const SizedBox(height: 17),
                  _sectionTitle('About this item'),
                  const SizedBox(height: 7),
                  Text(
                    product.description != null && product.description!.isNotEmpty
                        ? product.description!
                        : 'No description provided.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      height: 1.6,
                      color: _muted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _infoCard([
                    _infoRow(
                      Icons.checkroom_outlined,
                      'Condition',
                      product.grade,
                    ),
                    const Divider(height: 18, color: _line),
                    _infoRow(
                      Icons.straighten_outlined,
                      'Size',
                      product.size,
                    ),
                    const Divider(height: 18, color: _line),
                    _infoRow(
                      Icons.local_shipping_outlined,
                      'Delivery',
                      'Local pickup available',
                    ),
                    const Divider(height: 18, color: _line),
                    _infoRow(
                      Icons.location_on_outlined,
                      'Pickup point',
                      product.pickupLocation,
                    ),
                    if (!product.distance.startsWith('Location not set')) ...[
                      const Divider(height: 18, color: _line),
                      _infoRow(
                        Icons.navigation_outlined,
                        'Distance',
                        product.distance,
                      ),
                    ],
                  ]),
                  const SizedBox(height: 16),
                  _buildPickupMapCard(product),
                  const SizedBox(height: 16),
                  _sellerCard(product.sellerName, product.sellerAvatar),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E8),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFF4E6C3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          color: Color(0xFF9A6700),
                          size: 19,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Keep your chat and payment on Thrifty. Meet in a public place and inspect the item before completing the transaction.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              height: 1.5,
                              color: const Color(0xFF775719),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
            boxShadow: [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 12,
                offset: Offset(0, -3),
              ),
            ],
          ),
          child: ref.read(chatInboxProvider.notifier).isOwnProduct(product)
              ? Container(
                  width: double.infinity,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _cyan.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _line),
                  ),
                  child: Text(
                    'Your Listing · You cannot chat or buy your own item',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                )
              : Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            widget.onAddToCart ??
                            () {
                              final added = ref
                                  .read(cartProvider.notifier)
                                  .add(product.toModel());
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? '${product.name} added to your cart.'
                                        : 'This item is already in your cart.',
                                  ),
                                  action: SnackBarAction(
                                    label: 'Cart',
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const CartScreen(),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                        icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                        label: Text(
                          'Add to cart',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _teal,
                          side: const BorderSide(color: _teal),
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatWithSellerScreen(product: product),
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'Chat with seller',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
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

  Widget _fallbackHero(ProductDetailsData product) {
    return ColoredBox(
      color: product.placeholderColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(product.icon, size: 88, color: product.iconColor),
            const SizedBox(height: 8),
            const Text('No photo'),
          ],
        ),
      ),
    );
  }

  void _toggleSaved() {
    SavedProductsStore.toggle(widget.product);
    setState(() => _saved = SavedProductsStore.contains(widget.product));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _saved ? 'Saved to your items.' : 'Removed from saved items.',
        ),
      ),
    );
  }

  Widget _roundAction(
    IconData icon,
    VoidCallback onTap, {
    Color color = _teal,
  }) => Padding(
    padding: const EdgeInsets.only(left: 10),
    child: Material(
      color: Colors.white.withValues(alpha: .95),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: color, size: 20),
        visualDensity: VisualDensity.compact,
      ),
    ),
  );

  Widget _pill(
    IconData icon,
    String label,
    Color background,
    Color foreground,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: foreground),
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: foreground,
          ),
        ),
      ],
    ),
  );

  Widget _gradeCard(String grade) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _cyan.withValues(alpha: .38),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _cyan),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_rounded, color: _teal, size: 18),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'AI Condition Grade',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _teal,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: _teal,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                grade,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Condition verified based on front, back, and detail photo analysis. Inspect at pickup to confirm.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            height: 1.5,
            color: _muted,
          ),
        ),
      ],
    ),
  );

  Widget _buildPickupMapCard(ProductDetailsData product) {
    final hasCoordinates =
        product.latitude != null && product.longitude != null;
    final point = hasCoordinates
        ? LatLng(product.latitude!, product.longitude!)
        : null;

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                const Icon(Icons.explore_outlined, color: _teal, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'P2P Meetup Zone (OpenStreetMap)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                if (!product.distance.startsWith('Location not set'))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _cyan,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      product.distance,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _teal,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 160,
            child: Stack(
              children: [
                OsmMapView(
                  point: point,
                  zoom: MapConfig.pinZoom,
                  interactive: true,
                  layers: point == null
                      ? const []
                      : [
                          CircleLayer(
                            circles: [
                              CircleMarker(
                                point: point,
                                radius: 40,
                                useRadiusInMeter: false,
                                color: _green.withValues(alpha: 0.18),
                                borderColor: _green,
                                borderStrokeWidth: 2,
                              ),
                            ],
                          ),
                        ],
                ),
                if (hasCoordinates)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 4),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.shield_outlined, size: 14, color: _green),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Approximate safe pickup area for person-to-person meetup',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Text(
    title,
    style: GoogleFonts.plusJakartaSans(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: _ink,
    ),
  );

  Widget _infoCard(List<Widget> children) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: Column(children: children),
  );

  Widget _infoRow(IconData icon, String label, String value) => Row(
    children: [
      Icon(icon, size: 17, color: _teal),
      const SizedBox(width: 9),
      Text(
        label,
        style: GoogleFonts.plusJakartaSans(fontSize: 11, color: _muted),
      ),
      const Spacer(),
      Text(
        value,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: _ink,
        ),
      ),
    ],
  );

  Widget _sellerCard(String sellerName, String sellerAvatar) => Material(
    color: _surface,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SellerStoreScreen(
            sellerId: widget.product.sellerId,
            sellerName: sellerName,
            sellerAvatar: sellerAvatar,
            pickupLocation: widget.product.pickupLocation,
          ),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _line),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: _teal,
              child: Text(
                sellerAvatar,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          sellerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        color: _green,
                        size: 16,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'View seller wardrobe • ${widget.product.pickupLocation}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: _muted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _muted, size: 20),
          ],
        ),
      ),
    ),
  );
}

TextStyle _titleStyle(double size) => GoogleFonts.plusJakartaSans(
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: _ink,
);
