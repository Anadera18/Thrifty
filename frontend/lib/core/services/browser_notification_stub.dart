class BrowserNotificationPlatform {
  const BrowserNotificationPlatform();

  bool get isSupported => false;

  String get permission => 'unsupported';

  Future<bool> requestPermission() async => false;

  void show({required String title, required String body}) {}
}
