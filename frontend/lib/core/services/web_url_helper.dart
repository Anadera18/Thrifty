import 'web_url_helper_stub.dart'
    if (dart.library.js_interop) 'web_url_helper_web.dart';

class WebUrlHelper {
  WebUrlHelper._();

  static const _platform = WebUrlHelperPlatform();

  static String? get currentOrigin => _platform.currentOrigin;

  static void replacePath(String path) => _platform.replacePath(path);

  /// Reloads the browser to [url] on Web and returns true, or returns false
  /// on non-web platforms where Navigator handles routing instead.
  static bool reloadToUrl(String url) => _platform.reloadToUrl(url);
}
