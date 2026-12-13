import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/plugin/store_status.dart';

StoreStatus status({
  String? have = '1.0.0',
  String? origin,
  String link = 'https://github.com/alice/ypm-plugin-netease',
  String version = '1.0.0',
}) => storeStatus(
  installedVersion: have,
  installedOrigin: origin,
  link: link,
  version: version,
);

void main() {
  test('not installed', () {
    expect(status(have: null), StoreStatus.available);
  });

  test('same place and version: installed; newer in the store: updatable', () {
    const origin = 'https://github.com/alice/ypm-plugin-netease';
    expect(status(origin: origin), StoreStatus.installed);
    expect(status(origin: origin, version: '1.1.0'), StoreStatus.updatable);
    // A store entry older than what is installed is not an update.
    expect(status(origin: origin, have: '2.0.0'), StoreStatus.installed);
  });

  test('the same repository counts, however the link is written', () {
    expect(
      status(origin: 'alice/Ypm-Plugin-NetEase.git', version: '1.2.0'),
      StoreStatus.updatable,
    );
    expect(
      status(origin: 'https://github.com/alice/ypm-plugin-netease/releases/tag/v1.0.0'),
      StoreStatus.installed,
    );
  });

  test('plugins sharing an id are told apart by where they came from', () {
    const installedFrom = 'https://github.com/alice/ypm-plugin-netease';
    expect(
      status(origin: installedFrom, link: 'https://github.com/bob/ypm-plugin-netease'),
      StoreStatus.otherSource,
    );
    expect(
      status(origin: installedFrom, link: 'https://github.com/carol/ypm-plugin-netease'),
      StoreStatus.otherSource,
    );
  });

  test('an unknown origin is not assumed to be the store plugin', () {
    expect(status(origin: null), StoreStatus.otherSource);
    expect(status(origin: ''), StoreStatus.otherSource);
  });
}
