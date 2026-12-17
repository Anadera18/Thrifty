import 'dart:js_interop';
import 'dart:js_interop_unsafe';

class WebUrlHelperPlatform {
  const WebUrlHelperPlatform();

  JSObject? get _window {
    try {
      return globalContext.getProperty<JSObject?>('window'.toJS);
    } catch (_) {
      return null;
    }
  }

  String? get currentOrigin {
    try {
      final loc = _window?.getProperty<JSObject?>('location'.toJS);
      final origin = loc?.getProperty<JSString?>('origin'.toJS)?.toDart;
      if (origin != null && origin.isNotEmpty && origin != 'null') {
        return origin;
      }
    } catch (_) {}
    return null;
  }

  void replacePath(String path) {
    try {
      final hist = _window?.getProperty<JSObject?>('history'.toJS);
      hist?.callMethodVarArgs<JSAny?>(
        'replaceState'.toJS,
        [null, ''.toJS, path.toJS],
      );
    } catch (_) {}
  }

  bool reloadToUrl(String url) {
    try {
      final loc = _window?.getProperty<JSObject?>('location'.toJS);
      if (loc == null) return false;
      loc.callMethodVarArgs<JSAny?>('replace'.toJS, [url.toJS]);
      return true;
    } catch (_) {
      return false;
    }
  }
}
