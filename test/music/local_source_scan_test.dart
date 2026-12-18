import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/music/local/local_source.dart';

void main() {
  test('a member follows the count-only status to the index without starting a scan', () async {
    final requests = <String>[];
    final source = LocalSource(folders: []);
    final progress = <int>[];
    source.onScanProgress = progress.add;
    var indexed = false;
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path == '/api/library/scan') {
        indexed = true;
        return http.Response(
          jsonEncode({
            'scanId': 1,
            'scanning': false,
            'tracks': 1,
            'outcome': 'complete',
          }),
          200,
        );
      }
      expect(request.url.path, '/api/library');
      return http.Response(
        jsonEncode({
          'scanId': 1,
          'scanning': !indexed,
          'folders': ['/music'],
          'parsed': 0,
          'tracks': indexed
              ? [
                  {'path': '/music/one.wav', 'title': 'One', 'album': 'Demo'},
                ]
              : [],
        }),
        200,
      );
    });
    await http.runWithClient(source.load, () => client);
    expect(requests, [
      'GET /api/library',
      'GET /api/library/scan',
      'GET /api/library',
    ]);
    expect(source.entries.single.title, 'One');
    expect(source.albums.single.name, 'Demo');
    expect(progress, [0, 1]);
  });
}
