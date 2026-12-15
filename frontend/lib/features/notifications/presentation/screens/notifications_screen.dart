import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/browser_notification_service.dart';
import '../../../../core/state/notifications_provider.dart';

const _bg = Color(0xFFFBF9FF);
const _surface = Colors.white;
const _ink = Color(0xFF111827);
const _muted = Color(0xFF5B6270);
const _teal = Color(0xFF0E3436);
const _line = Color(0xFFE5E3EF);
const _cyan = Color(0xFFCFF5FA);

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final allItems = ref.watch(notificationsProvider);
    final visible = _filter == 'Unread'
        ? allItems.where((item) => !item.read).toList()
        : allItems;
    final unread = allItems.where((item) => !item.read).length;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        title: Text('Notifications', style: _titleStyle(21)),
        actions: [
          IconButton(
            tooltip: 'Test popup notification',
            onPressed: () async {
              if (BrowserNotificationService.instance.isSupported) {
                await BrowserNotificationService.instance.requestPermission();
              }
              if (!context.mounted) return;
              ref.read(notificationsProvider.notifier).add(
                title: 'Thrifty Live Alert',
                message: 'Notifications are active and working on your device.',
                category: AppNotificationCategory.listing,
              );
            },
            icon: const Icon(
              Icons.notifications_active_outlined,
              color: _teal,
              size: 21,
            ),
          ),
          if (unread > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: Text(
                'Mark all read',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _teal,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (BrowserNotificationService.instance.isSupported &&
              BrowserNotificationService.instance.permission != 'granted')
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _cyan.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _teal.withValues(alpha: .2)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: _teal,
                      size: 19,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        BrowserNotificationService.instance.permission == 'denied'
                            ? 'Chrome popups blocked in browser site settings; in-app banners remain active.'
                            : 'Allow Chrome browser popups so Thrifty alerts appear directly.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _teal,
                        ),
                      ),
                    ),
                    if (BrowserNotificationService.instance.permission != 'denied')
                      TextButton(
                        onPressed: () async {
                          final granted = await BrowserNotificationService
                              .instance
                              .requestPermission();
                          if (!context.mounted) return;
                          setState(() {});
                          if (granted) {
                            ref.read(notificationsProvider.notifier).add(
                              title: 'Chrome alerts enabled',
                              message:
                                  'You will now see Thrifty popup notifications in Chrome.',
                              category: AppNotificationCategory.safety,
                            );
                          }
                        },
                        child: Text(
                          'Enable',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _teal,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: Row(
              children: [
                Expanded(
                  child: _summaryCard(
                    'ALL UPDATES',
                    '${allItems.length}',
                    Icons.notifications_none_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryCard(
                    'UNREAD',
                    '$unread',
                    Icons.mark_email_unread_outlined,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                for (final label in ['All', 'Unread']) _filterChip(label),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: visible.isEmpty
                ? _emptyState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, index) =>
                        _noticeCard(visible[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: Row(
      children: [
        Container(
          width: 35,
          height: 35,
          decoration: BoxDecoration(
            color: _cyan.withValues(alpha: .6),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 18, color: _teal),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: _titleStyle(17)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                  color: _muted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _filterChip(String label) {
    final selected = _filter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _filter = label),
        backgroundColor: _surface,
        selectedColor: _cyan,
        side: BorderSide(color: selected ? _cyan : _line),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: _teal,
        ),
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    );
  }

  Widget _noticeCard(AppNotification item) => Material(
    color: item.read ? _surface : const Color(0xFFF1FAFB),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      onTap: () => ref.read(notificationsProvider.notifier).markRead(item.id),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: item.color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(item.icon, color: item.color, size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      if (!item.read)
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _teal,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.message,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      height: 1.45,
                      color: _muted,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _relativeTime(item.createdAt),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _emptyState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: _cyan,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.done_all_rounded, size: 34, color: _teal),
          ),
          const SizedBox(height: 14),
          Text('You’re all caught up', style: _titleStyle(16)),
          const SizedBox(height: 5),
          Text(
            'No unread notifications right now.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: _muted),
          ),
        ],
      ),
    ),
  );

  String _relativeTime(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }
}

TextStyle _titleStyle(double size) => GoogleFonts.plusJakartaSans(
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: _ink,
);
