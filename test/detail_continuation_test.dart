import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  final first = <String, Object?>{
    'album': {'id': 'album'},
    'tracks': [
      {'id': 'first'},
    ],
    'detailRevision': 'snapshot-1',
    'trackTotal': 3,
    'trackMore': true,
  };

  test('host pagination metadata alone does not opt the player in', () {
    expect(AlbumPage.fromJson(first).tracks.single.id, 'first');
    expect(AlbumPage.fromJson(first).trackWindow, isNull);
    expect(
      AlbumPage.fromJson({...first, 'detailPaging': true}).trackWindow?.more,
      isTrue,
    );
  });

  test('a pending page cannot append to a different index revision', () {
    final window = AlbumPage.fromJson({...first, 'detailPaging': true})
        .trackWindow!;
    const stale = DetailWindow(revision: 'snapshot-2', total: 3, more: false);
    const matching = DetailWindow(
      revision: 'snapshot-1',
      total: 3,
      more: false,
    );
    expect(window.accepts(stale, 1, 2, 2), isFalse);
    expect(window.accepts(matching, 1, 2, 2), isTrue);
  });
}
