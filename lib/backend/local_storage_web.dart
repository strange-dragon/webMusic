// Browser localStorage adapter.
import 'package:web/web.dart' as web;

class LocalStorage {
  bool get available {
    try {
      return web.window.localStorage.length >= 0;
    } catch (_) {
      return false;
    }
  }

  int get length => web.window.localStorage.length;

  String? getItem(String key) => web.window.localStorage.getItem(key);

  void setItem(String key, String value) =>
      web.window.localStorage.setItem(key, value);

  void removeItem(String key) => web.window.localStorage.removeItem(key);

  String? key(int index) => web.window.localStorage.key(index);
}
