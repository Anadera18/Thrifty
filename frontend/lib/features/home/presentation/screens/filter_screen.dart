import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/models/product_model.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/state/user_location_provider.dart';
import '../../../../shared/widgets/osm_location_picker_sheet.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _darkTeal = Color(0xFF0E3436);
const _cyanSoft = Color(0xFFCFF5FA);
const _line = Color(0xFFE5E3EF);

class FilterScreen extends ConsumerStatefulWidget {
  const FilterScreen({
    super.key,
    this.initialCategory = 'All',
    this.initialPriceRange = const RangeValues(0, 300000),
    this.initialCondition = 'All',
    this.initialMaxDistanceKm,
    this.initialQuery = '',
    this.availableProducts = const <ProductModel>[],
  });

  final String initialCategory;
  final RangeValues initialPriceRange;
  final String initialCondition;
  final double? initialMaxDistanceKm;
  final String initialQuery;
  final List<ProductModel> availableProducts;

  @override
  ConsumerState<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends ConsumerState<FilterScreen> {
  static const double _maxSliderPrice = 300000;
  late final TextEditingController _searchController;
  late RangeValues _price;
  late String _category;
  late String _condition;
  double? _maxDistanceKm;
  bool _localPickup = true;
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _category = widget.initialCategory;
    _condition = widget.initialCondition;
    _maxDistanceKm = widget.initialMaxDistanceKm;
    _price = RangeValues(
      widget.initialPriceRange.start.clamp(0.0, _maxSliderPrice),
      widget.initialPriceRange.end.clamp(0.0, _maxSliderPrice),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int? _matchingCount(UserLocationState userLoc) {
    if (widget.availableProducts.isEmpty) return null;
    final query = _searchController.text.trim().toLowerCase();
    return widget.availableProducts.where((p) {
      if (_category != 'All' &&
          p.category.toLowerCase() != _category.toLowerCase()) {
        return false;
      }
      if (p.price < _price.start || p.price > _price.end) {
        return false;
      }
      if (_condition != 'All' &&
          !p.grade.toLowerCase().contains(_condition.toLowerCase())) {
        return false;
      }
      if (query.isNotEmpty) {
        final searchable =
            '${p.name} ${p.brand} ${p.category} ${p.pickupLocation}'
                .toLowerCase();
        if (!searchable.contains(query)) return false;
      }
      if (_maxDistanceKm != null && userLoc.hasLocation) {
        if (p.latitude == null || p.longitude == null) return false;
        final km = LocationService.instance.calculateDistanceKm(
          userLoc.point!.latitude,
          userLoc.point!.longitude,
          p.latitude!,
          p.longitude!,
        );
        if (km > _maxDistanceKm!) return false;
      }
      return true;
    }).length;
  }

  @override
  Widget build(BuildContext context) {
    final userLoc = ref.watch(userLocationProvider);
    final count = _matchingCount(userLoc);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        title: Text(
          'Filter & Refine',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _reset,
            child: Text(
              'Reset',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _darkTeal,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          _buildSearchField(),
          const SizedBox(height: 12),
          _buildRadiusCard(userLoc),
          const SizedBox(height: 12),
          _buildPriceCard(),
          const SizedBox(height: 12),
          _buildCategoryCard(),
          const SizedBox(height: 12),
          _buildConditionCard(),
          const SizedBox(height: 12),
          _buildPreferencesCard(),
        ],
      ),
      bottomSheet: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          color: _bg,
          child: SizedBox(
            height: 50,
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.of(context).pop(
                FilterResult(
                  category: _category,
                  minPrice: _price.start,
                  maxPrice: _price.end,
                  condition: _condition,
                  query: _searchController.text.trim(),
                  maxDistanceKm: _maxDistanceKm,
                ),
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(
                count == null ? 'Apply Filters' : 'Show $count Results',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _darkTeal,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Search by item, brand, or style',
        prefixIcon: const Icon(Icons.search_rounded, color: _muted),
        suffixIcon: IconButton(
          onPressed: () {
            _searchController.clear();
            setState(() {});
          },
          icon: const Icon(Icons.close_rounded, color: _muted),
        ),
        filled: true,
        fillColor: _surface,
        border: _border(),
        enabledBorder: _border(),
        focusedBorder: _border(color: _darkTeal),
      ),
    );
  }

  Widget _buildRadiusCard(UserLocationState userLoc) {
    const radii = <double?>[null, 3, 5, 10, 25];
    return _section(
      title: 'Pickup radius',
      trailing: userLoc.hasLocation ? userLoc.label : 'Set area',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: radii
                .map(
                  (km) => ChoiceChip(
                    label: Text(km == null ? 'Any distance' : '${km.toInt()} km'),
                    selected: _maxDistanceKm == km,
                    selectedColor: _darkTeal,
                    labelStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: _maxDistanceKm == km ? Colors.white : _ink,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _maxDistanceKm = km),
                  ),
                )
                .toList(),
          ),
          if (!userLoc.hasLocation) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Set your location to filter listings by distance.',
                    style: _bodyStyle(),
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await OsmLocationPickerSheet.show(context);
                    if (picked != null && mounted) {
                      ref
                          .read(userLocationProvider.notifier)
                          .setManual(picked.point, picked.address);
                    }
                  },
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Pick map'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPriceCard() {
    return _section(
      title: 'Price range',
      trailing: 'IDR',
      child: Column(
        children: [
          RangeSlider(
            values: _price,
            min: 0,
            max: _maxSliderPrice,
            divisions: 12,
            activeColor: _darkTeal,
            labels: RangeLabels(
              'Rp ${_price.start.round()}',
              'Rp ${_price.end.round()}',
            ),
            onChanged: (value) => setState(() => _price = value),
          ),
          Row(
            children: [
              _pricePill('Minimum', 'Rp ${_price.start.round()}'),
              const SizedBox(width: 8),
              _pricePill('Maximum', 'Rp ${_price.end.round()}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryCard() {
    return _section(
      title: 'Category',
      trailing: _category == 'All' ? 'All items' : '1 selected',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: ['All', 'Shirt', 'T-Shirt', 'Pants', 'Jacket']
            .map(
              (item) => ChoiceChip(
                label: Text(item),
                selected: _category == item,
                selectedColor: _darkTeal,
                labelStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: _category == item ? Colors.white : _ink,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() => _category = item),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildConditionCard() {
    return _section(
      title: 'Condition',
      trailing: 'AI graded',
      child: Wrap(
        spacing: 8,
        children: ['All', 'A', 'B', 'C', 'D']
            .map(
              (item) => ChoiceChip(
                label: Text(item == 'All' ? item : 'Grade $item'),
                selected: _condition == item,
                selectedColor: _cyanSoft,
                labelStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: _darkTeal,
                  fontWeight: FontWeight.w700,
                ),
                onSelected: (_) => setState(() => _condition = item),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildPreferencesCard() {
    return _section(
      title: 'Preferences',
      child: Column(
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Local pickup only', style: _titleStyle()),
            subtitle: Text(
              'Avoid courier transit footprint',
              style: _bodyStyle(),
            ),
            value: _localPickup,
            activeTrackColor: _darkTeal,
            onChanged: (value) => setState(() => _localPickup = value),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Verified collectors', style: _titleStyle()),
            subtitle: Text('Authentic garment guarantee', style: _bodyStyle()),
            value: _verified,
            activeTrackColor: _darkTeal,
            onChanged: (value) => setState(() => _verified = value),
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required Widget child,
    String? trailing,
  }) {
    return Material(
      color: _surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(title, style: _titleStyle()),
                const Spacer(),
                if (trailing != null)
                  Text(
                    trailing,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _darkTeal,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _pricePill(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F0FB),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _captionStyle()),
            Text(value, style: _titleStyle()),
          ],
        ),
      ),
    );
  }

  TextStyle _titleStyle() => GoogleFonts.plusJakartaSans(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: _ink,
  );

  TextStyle _bodyStyle() =>
      GoogleFonts.plusJakartaSans(fontSize: 12, color: _muted);

  TextStyle _captionStyle() =>
      GoogleFonts.plusJakartaSans(fontSize: 10, color: _muted);

  InputBorder _border({Color color = Colors.transparent}) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );

  void _reset() {
    setState(() {
      _searchController.clear();
      _price = const RangeValues(0, _maxSliderPrice);
      _category = 'All';
      _condition = 'All';
      _maxDistanceKm = null;
      _localPickup = true;
      _verified = false;
    });
  }
}

class FilterResult {
  const FilterResult({
    required this.category,
    required this.minPrice,
    required this.maxPrice,
    required this.condition,
    required this.query,
    this.maxDistanceKm,
  });

  final String category;
  final double minPrice;
  final double maxPrice;
  final String condition;
  final String query;
  final double? maxDistanceKm;
}
