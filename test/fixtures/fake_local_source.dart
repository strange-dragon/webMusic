import 'package:ypm_core/ypm_core.dart';
import 'package:yesplaymusic/music/local/local_source.dart';

/// Deterministic local-library source for Flutter VM tests.
///
/// The browser delegates filesystem scanning to the NAS server, so widget
/// tests should seed the decoded index instead of attempting a real API call.
class FakeLocalSource extends LocalSource {
  FakeLocalSource({
    required List<LocalEntry> entries,
    List<String> folders = const [],
  }) : super(folders: folders) {
    hydrate(entries);
  }

  @override
  Future<void> load() async {}
}
