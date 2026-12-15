import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/browser_notification_service.dart';
import 'settings_provider.dart';

enum AppNotificationCategory { order, listing, chat, safety }

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.category,
    this.read = false,
  });

  final String id;
  final String title;
  final String message;
  final DateTime createdAt;
  final AppNotificationCategory category;
  final bool read;

  IconData get icon {
    switch (category) {
      case AppNotificationCategory.order:
        return Icons.receipt_long_outlined;
      case AppNotificationCategory.listing:
        return Icons.verified_outlined;
      case AppNotificationCategory.chat:
        return Icons.chat_bubble_outline_rounded;
      case AppNotificationCategory.safety:
        return Icons.security_outlined;
    }
  }

  Color get color {
    switch (category) {
      case AppNotificationCategory.order:
        return const Color(0xFF0E3436);
      case AppNotificationCategory.listing:
        return const Color(0xFF14532D);
      case AppNotificationCategory.chat:
        return const Color(0xFF0E7490);
      case AppNotificationCategory.safety:
        return const Color(0xFF5B6270);
    }
  }

  AppNotification copyWith({bool? read}) => AppNotification(
    id: id,
    title: title,
    message: message,
    createdAt: createdAt,
    category: category,
    read: read ?? this.read,
  );
}

class ActiveBannerNotificationNotifier extends Notifier<AppNotification?> {
  @override
  AppNotification? build() => null;

  void show(AppNotification notification) {
    state = notification;
  }

  void dismiss() {
    state = null;
  }
}

final activeBannerNotificationProvider =
    NotifierProvider<ActiveBannerNotificationNotifier, AppNotification?>(
  ActiveBannerNotificationNotifier.new,
);

class NotificationsNotifier extends Notifier<List<AppNotification>> {
  @override
  List<AppNotification> build() => [
    AppNotification(
      id: 'welcome_ai',
      title: 'AI Condition Grading ready',
      message:
          'Every active listing shows verified A–D condition grades before you meet.',
      createdAt: DateTime.now().subtract(const Duration(minutes: 18)),
      category: AppNotificationCategory.listing,
    ),
    AppNotification(
      id: 'safety_tip',
      title: 'Safe local meetup reminder',
      message:
          'Keep conversations on Thrifty and inspect garments in a public meetup spot.',
      createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      category: AppNotificationCategory.safety,
      read: true,
    ),
  ];

  void add({
    required String title,
    required String message,
    required AppNotificationCategory category,
    bool showPopup = true,
  }) {
    final item = AppNotification(
      id: 'n_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      message: message,
      createdAt: DateTime.now(),
      category: category,
      read: false,
    );
    state = List.unmodifiable([item, ...state]);

    final alertsEnabled = ref.read(appSettingsProvider).pushNotifications;
    if (showPopup && alertsEnabled) {
      ref.read(activeBannerNotificationProvider.notifier).show(item);
      BrowserNotificationService.instance.show(title: title, body: message);
    }
  }

  void markRead(String id) {
    state = List.unmodifiable(
      state.map((n) => n.id == id ? n.copyWith(read: true) : n),
    );
  }

  void markAllRead() {
    state = List.unmodifiable(
      state.map((n) => n.copyWith(read: true)),
    );
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<AppNotification>>(
  NotificationsNotifier.new,
);

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsProvider);
  return items.where((n) => !n.read).length;
});
