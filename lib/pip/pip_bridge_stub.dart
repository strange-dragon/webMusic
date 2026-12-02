// Non-web implementation of the browser Picture-in-Picture bridge.
class PipBridge {
  bool get available => false;

  bool get isOpen => false;

  void setHandler(void Function(String message) handler) {}

  void open() {}

  void close() {}

  void update(String json) {}

  void preview() {}
}
