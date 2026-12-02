// Non-web fallback for browser localStorage.
class LocalStorage {
  bool get available => false;

  int get length => 0;

  String? getItem(String key) => null;

  void setItem(String key, String value) {}

  void removeItem(String key) {}

  String? key(int index) => null;
}
