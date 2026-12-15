import 'browser_notification_stub.dart'
    if (dart.library.js_interop) 'browser_notification_web.dart';

class BrowserNotificationService {
  BrowserNotificationService._();

  static final BrowserNotificationService instance =
      BrowserNotificationService._();

  final BrowserNotificationPlatform _platform =
      const BrowserNotificationPlatform();

  bool get isSupported => _platform.isSupported;

  String get permission => _platform.permission;

  Future<bool> requestPermission() => _platform.requestPermission();

  void show({required String title, required String body}) =>
      _platform.show(title: title, body: body);
}
