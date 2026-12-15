import 'dart:js_interop';
import 'dart:js_interop_unsafe';

class BrowserNotificationPlatform {
  const BrowserNotificationPlatform();

  JSFunction? get _notificationCtor {
    try {
      if (!globalContext.has('Notification')) return null;
      final prop = globalContext.getProperty<JSAny?>('Notification'.toJS);
      return prop as JSFunction?;
    } catch (_) {
      return null;
    }
  }

  bool get isSupported => _notificationCtor != null;

  String get permission {
    final ctor = _notificationCtor;
    if (ctor == null) return 'unsupported';
    try {
      final perm = ctor.getProperty<JSString?>('permission'.toJS);
      return perm?.toDart ?? 'default';
    } catch (_) {
      return 'unsupported';
    }
  }

  Future<bool> requestPermission() async {
    final ctor = _notificationCtor;
    if (ctor == null) return false;
    try {
      final current = permission;
      if (current == 'granted') return true;
      if (current == 'denied') return false;
      final promise = ctor.callMethod<JSPromise<JSString>>(
        'requestPermission'.toJS,
      );
      final res = await promise.toDart;
      return res.toDart == 'granted';
    } catch (_) {
      return false;
    }
  }

  void show({required String title, required String body}) {
    final ctor = _notificationCtor;
    if (ctor == null || permission != 'granted') return;
    try {
      final options = JSObject()..setProperty('body'.toJS, body.toJS);
      ctor.callAsConstructor<JSObject>(title.toJS, options);
    } catch (_) {}
  }
}
