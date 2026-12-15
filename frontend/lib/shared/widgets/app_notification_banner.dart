import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/state/notifications_provider.dart';

class AppNotificationBannerHost extends ConsumerStatefulWidget {
  const AppNotificationBannerHost({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<AppNotificationBannerHost> createState() =>
      _AppNotificationBannerHostState();
}

class _AppNotificationBannerHostState
    extends ConsumerState<AppNotificationBannerHost> {
  Timer? _dismissTimer;

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  void _scheduleDismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        ref.read(activeBannerNotificationProvider.notifier).dismiss();
      }
    });
  }

  void _openNotifications(AppNotification active) {
    _dismissTimer?.cancel();
    ref.read(notificationsProvider.notifier).markRead(active.id);
    ref.read(activeBannerNotificationProvider.notifier).dismiss();
    widget.navigatorKey.currentState?.pushNamed('/notifications');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppNotification?>(activeBannerNotificationProvider, (prev, next) {
      if (next != null && next.id != prev?.id) {
        _scheduleDismiss();
      } else if (next == null) {
        _dismissTimer?.cancel();
      }
    });

    final active = ref.watch(activeBannerNotificationProvider);

    return Stack(
      children: [
        widget.child,
        if (active != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Material(
                      elevation: 8,
                      shadowColor: Colors.black26,
                      color: const Color(0xFF0E3436),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _openNotifications(active),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  active.icon,
                                  color: const Color(0xFFCFF5FA),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      active.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      active.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11.5,
                                        height: 1.3,
                                        color: Colors.white.withValues(
                                          alpha: 0.85,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  _dismissTimer?.cancel();
                                  ref
                                      .read(
                                        activeBannerNotificationProvider
                                            .notifier,
                                      )
                                      .dismiss();
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(6),
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: Colors.white70,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
