import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppSettingsState {
  const AppSettingsState({
    this.pushNotifications = true,
    this.nearbyDrops = true,
    this.priceAlerts = false,
    this.pickupPreference = 'Meet in public',
  });

  final bool pushNotifications;
  final bool nearbyDrops;
  final bool priceAlerts;
  final String pickupPreference;

  AppSettingsState copyWith({
    bool? pushNotifications,
    bool? nearbyDrops,
    bool? priceAlerts,
    String? pickupPreference,
  }) => AppSettingsState(
    pushNotifications: pushNotifications ?? this.pushNotifications,
    nearbyDrops: nearbyDrops ?? this.nearbyDrops,
    priceAlerts: priceAlerts ?? this.priceAlerts,
    pickupPreference: pickupPreference ?? this.pickupPreference,
  );
}

class AppSettingsNotifier extends Notifier<AppSettingsState> {
  @override
  AppSettingsState build() => const AppSettingsState();

  void setPushNotifications(bool value) =>
      state = state.copyWith(pushNotifications: value);

  void setNearbyDrops(bool value) => state = state.copyWith(nearbyDrops: value);

  void setPriceAlerts(bool value) => state = state.copyWith(priceAlerts: value);

  void setPickupPreference(String value) =>
      state = state.copyWith(pickupPreference: value);
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsState>(
  AppSettingsNotifier.new,
);
