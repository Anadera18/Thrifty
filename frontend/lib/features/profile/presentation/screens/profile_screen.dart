import 'package:flutter/material.dart';
import 'package:thrifty/core/state/notifications_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/state/chat_provider.dart';
import '../../../../core/state/orders_provider.dart';
import '../../../../core/state/user_location_provider.dart';
import '../../../../shared/widgets/osm_location_picker_sheet.dart';
import '../../../auth/presentation/providers/auth_state_providers.dart';
import '../../../auth/presentation/widgets/seller_only_gate.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../../chat/presentation/screens/chat_inbox_screen.dart';
import '../../../home/presentation/screens/home_screen.dart';
import '../../../my_listings/presentation/screens/my_listings_screen.dart';
import '../../../onboarding/presentation/screens/welcome_flow.dart';
import '../../../orders/presentation/screens/orders_screen.dart';
import '../../../product_detail/presentation/screens/product_detail.dart';
import '../../../saved_items/presentation/screens/saved_items_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../help_center/presentation/screens/help_center_screen.dart';
import 'edit_profile_screen.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _green = Color(0xFF14532D);
const _darkTeal = Color(0xFF0E3436);
const _cyanSoft = Color(0xFFCFF5FA);
const _line = Color(0xFFE5E3EF);

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();
    SavedProductsStore.items.addListener(_refresh);
  }

  @override
  void dispose() {
    SavedProductsStore.items.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentSupabaseUserProvider);
    final profileState = ref.watch(currentSupabaseProfileProvider);
    final profile = profileState.when(
      data: (row) => row,
      loading: () => null,
      error: (_, __) => null,
    );
    final role = ref.watch(currentSupabaseRoleProvider);
    final isSeller = role == 'seller';
    final displayName = profile?['display_name'] is String
        ? profile!['display_name'] as String
        : user == null
            ? 'Guest'
            : 'Profile unavailable';
    final email = user?.email ?? 'Browsing without an account';
    final roleLabel = user == null
        ? (role == 'seller' ? 'Seller mode' : 'Guest access')
        : profileState.isLoading && role == null
            ? 'Loading account…'
            : role == 'seller'
                ? 'Seller account'
                : 'Buyer account';
    final createdAt = DateTime.tryParse(profile?['created_at']?.toString() ?? '');
    final memberLabel = createdAt == null
        ? (user == null ? 'Browsing as a guest' : 'THRIFTY member')
        : 'Member since ${createdAt.year}';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => _goHome(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        actions: [
          IconButton(
            tooltip: 'Home',
            onPressed: () => _goHome(context),
            icon: const Icon(Icons.home_outlined, color: _ink),
          ),
        ],
        title: Text(
          'Profile',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        child: Column(
          children: [
            _buildIdentityCard(
              context,
              isSeller,
              displayName,
              email,
              roleLabel,
              memberLabel,
            ),
            const SizedBox(height: 14),
            _buildStatsRow(isSeller),
            const SizedBox(height: 14),
            _buildRoleCard(
              context,
              ref,
              isSeller: isSeller,
              roleLabel: roleLabel,
              isSignedIn: user != null,
            ),
            const SizedBox(height: 14),
            _buildMenuCard(context, isSeller),
            const SizedBox(height: 16),
            _buildLogoutButton(context, user != null),
          ],
        ),
      ),
    );
  }

  Widget _buildIdentityCard(
    BuildContext context,
    bool isSeller,
    String displayName,
    String email,
    String roleLabel,
    String memberLabel,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  color: _darkTeal,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(displayName),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _cyanSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        roleLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _darkTeal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () {
                  final signedIn =
                      ref.read(currentSupabaseUserProvider) != null;
                  if (!signedIn) {
                    _openLogin(context);
                    return;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const EditProfileScreen(),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(24),
                child: const CircleAvatar(
                  radius: 20,
                  backgroundColor: Color(0xFFF2F0FB),
                  child: Icon(Icons.edit_outlined, color: _darkTeal),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                memberLabel,
                style: GoogleFonts.plusJakartaSans(fontSize: 13, color: _muted),
              ),
              if (isSeller) ...[
                const Spacer(),
                const Icon(Icons.verified_user_outlined, color: _green, size: 18),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(bool isSeller) {
    final loc = ref.watch(userLocationProvider);
    final orders = ref.watch(ordersProvider);
    final radiusValue = loc.radiusKm == null
        ? 'ALL'
        : '${loc.radiusKm!.toInt()} KM';
    if (!isSeller) {
      return Row(
        children: [
          Expanded(
            child: _StatCard(
              value: '${SavedProductsStore.items.value.length}',
              label: 'SAVED ITEMS',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(value: radiusValue, label: 'RADIUS'),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: _StatCard(value: '${orders.length}', label: 'ORDERS'),
        ),
        const SizedBox(width: 10),
        Expanded(child: _StatCard(value: radiusValue, label: 'RADIUS')),
      ],
    );
  }

  Future<void> _switchAccountMode(
    BuildContext context,
    WidgetRef ref,
    String targetRole,
    bool currentlySeller,
  ) async {
    final currentRole = currentlySeller ? 'seller' : 'buyer';
    if (currentRole == targetRole) return;

    final persisted = await ref
        .read(accountModeOverrideProvider.notifier)
        .switchMode(targetRole);

    if (targetRole == 'seller') {
      ref.read(notificationsProvider.notifier).add(
        title: 'Switched to Seller Mode',
        message:
            'You can now upload items, view payment alerts, and process buyer orders.',
        category: AppNotificationCategory.listing,
      );
    } else {
      ref.read(notificationsProvider.notifier).add(
        title: 'Switched to Buyer Mode',
        message: 'Enjoy casual browsing, scrolling, and shopping on Thrifty.',
        category: AppNotificationCategory.safety,
      );
    }

    if (!persisted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Account mode switched for this session. Run 006_allow_role_switch.sql in Supabase to save it permanently.',
          ),
        ),
      );
    }
  }

  Widget _buildRoleCard(
    BuildContext context,
    WidgetRef ref, {
    required bool isSeller,
    required String roleLabel,
    required bool isSignedIn,
  }) =>
      Container(
        width: double.infinity,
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
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isSeller ? const Color(0xFFEAF3EC) : _cyanSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    roleLabel == 'Guest access'
                        ? Icons.person_outline_rounded
                        : isSeller
                            ? Icons.storefront_outlined
                            : Icons.shopping_bag_outlined,
                    color: isSeller ? _green : _darkTeal,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSignedIn || isSeller
                            ? (isSeller
                                ? 'Account mode · Seller'
                                : 'Account mode · Buyer')
                            : 'Account mode',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        !isSignedIn && !isSeller
                            ? 'Sign in to switch between Buyer & Seller modes.'
                            : isSeller
                                ? 'Upload listings, see payment alerts, and process orders.'
                                : 'Casual browsing & scrolling. Switch to Seller anytime to sell.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          color: _muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isSignedIn) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _switchAccountMode(context, ref, 'buyer', isSeller),
                      icon: Icon(
                        Icons.shopping_bag_outlined,
                        size: 16,
                        color: !isSeller ? Colors.white : _ink,
                      ),
                      label: Text(
                        'Buyer',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: !isSeller ? Colors.white : _ink,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor:
                            !isSeller ? _darkTeal : Colors.transparent,
                        side: BorderSide(
                          color: !isSeller ? _darkTeal : _line,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _switchAccountMode(context, ref, 'seller', isSeller),
                      icon: Icon(
                        Icons.storefront_outlined,
                        size: 16,
                        color: isSeller ? Colors.white : _ink,
                      ),
                      label: Text(
                        'Seller',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isSeller ? Colors.white : _ink,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor:
                            isSeller ? _green : Colors.transparent,
                        side: BorderSide(
                          color: isSeller ? _green : _line,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );

  Widget _buildMenuCard(BuildContext context, bool isSeller) {
    final loc = ref.watch(userLocationProvider);
    final orders = ref.watch(ordersProvider);
    final threads = ref.watch(chatInboxProvider);
    final radiusLabel = loc.radiusKm == null
        ? 'Any distance'
        : '${loc.radiusKm!.toInt()} km radius';
    final areaText = loc.hasLocation ? loc.label : 'Area not set';

    return Material(
      color: _surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          children: [
          if (isSeller) ...[
            _MenuTile(
              icon: Icons.inventory_2_outlined,
              title: 'My listings',
              subtitle: 'Manage your seller listings',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SellerOnlyGate(
                    child: MyListingsScreen(),
                  ),
                ),
              ),
            ),
            const _MenuDivider(),
          ],
          _MenuTile(
            icon: Icons.receipt_long_outlined,
            title: isSeller ? 'Seller orders & payments' : 'My orders',
            subtitle: orders.isEmpty
                ? (isSeller
                    ? 'Manage incoming payments & pickup status'
                    : 'Track your local meetup purchases')
                : '${orders.length} ${orders.length == 1 ? 'order' : 'orders'} in your history',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const OrdersScreen()),
            ),
          ),
          const _MenuDivider(),
          _MenuTile(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Messages',
            subtitle: threads.isEmpty
                ? 'Chat with local sellers'
                : '${threads.length} ${threads.length == 1 ? 'conversation' : 'conversations'}',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ChatInboxScreen()),
            ),
          ),
          const _MenuDivider(),
          _MenuTile(
            icon: Icons.bookmark_outline_rounded,
            title: 'Saved items',
            subtitle: 'Your favorite thrift finds',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SavedItemsScreen())),
          ),
          const _MenuDivider(),
          _MenuTile(
            icon: Icons.location_on_outlined,
            title: 'Location & radius',
            subtitle: '$areaText • $radiusLabel',
            onTap: () => _openLocationRadiusSheet(context),
          ),
          const _MenuDivider(),
          _MenuTile(
            icon: Icons.settings_outlined,
            title: 'Account settings',
            subtitle: 'Notifications, security & password',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
          const _MenuDivider(),
          _MenuTile(
            icon: Icons.help_outline_rounded,
            title: 'Help center',
            subtitle: 'Authentication rules & buyer protection',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const HelpCenterScreen())),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context, bool isSignedIn) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: _isSigningOut
            ? null
            : isSignedIn
                ? _handleLogout
                : () => _openLogin(context),
        icon: Icon(
          isSignedIn ? Icons.logout_rounded : Icons.login_rounded,
          color: const Color(0xFFB91C1C),
        ),
        label: Text(
          _isSigningOut ? 'Signing out…' : isSignedIn ? 'Logout' : 'Log in',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFB91C1C),
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFF3D4D4)),
          backgroundColor: const Color(0xFFFFF4F4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    );
  }

  Future<void> _handleLogout() async {
    setState(() => _isSigningOut = true);
    try {
      await ref.read(supabaseAuthServiceProvider).signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const ThriftySplashScreen()),
        (route) => false,
      );
    } on AuthException {
      if (mounted) _showMessage(context, 'Could not log out. Please try again.');
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not log out. Please try again.');
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  void _openLogin(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _openLocationRadiusSheet(BuildContext context) async {
    const radii = <double?>[null, 3, 5, 10, 25];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => Consumer(
        builder: (sheetCtx, sheetRef, _) {
          final loc = sheetRef.watch(userLocationProvider);
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Location & discovery radius',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  loc.hasLocation
                      ? 'Current area: ${loc.label}'
                      : 'Location not set yet. Detect GPS or pick your neighborhood on the map.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: _muted,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: loc.isLocating
                            ? null
                            : () => sheetRef
                                  .read(userLocationProvider.notifier)
                                  .detect(),
                        icon: loc.isLocating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.my_location_rounded, size: 17),
                        label: const Text('Detect GPS'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final picked = await OsmLocationPickerSheet.show(
                            sheetCtx,
                            initialPoint: loc.point,
                            initialAddress: loc.hasLocation ? loc.label : null,
                          );
                          if (picked != null) {
                            sheetRef
                                .read(userLocationProvider.notifier)
                                .setManual(picked.point, picked.address);
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: _darkTeal,
                        ),
                        icon: const Icon(Icons.map_outlined, size: 17),
                        label: const Text('Pick map'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Nearby distance filter',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: radii
                      .map(
                        (km) => ChoiceChip(
                          label: Text(km == null ? 'All' : '${km.toInt()} km'),
                          selected: loc.radiusKm == km,
                          selectedColor: _darkTeal,
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: loc.radiusKm == km ? Colors.white : _ink,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => sheetRef
                              .read(userLocationProvider.notifier)
                              .setRadius(km),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    return parts.take(2).map((part) => part[0].toUpperCase()).join();
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _goHome(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: _darkTeal,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _muted,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: Color(0xFFF2F0FB),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: _darkTeal),
      ),
      title: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: _ink,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: _muted),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 24, color: _muted),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}

class _MenuDivider extends StatelessWidget {
  const _MenuDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, color: _line);
  }
}
