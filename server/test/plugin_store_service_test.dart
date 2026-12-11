import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:ypm_server/services/plugin_store_service.dart';

Map<String, Object?> manifest(String id, String name, {String min = '3.0.0', String? icon}) => {
  'id': id,
  'name': name,
  'version': '1.2.0',
  'author': 'someone',
  'description': '$name 的说明',
  'minAppVersion': min,
  if (icon != null) 'icon': icon,
};

void main() {
  late int searchCalls;
  late int manifestCalls;
  late bool searchFails;
  late DateTime clock;
  late Map<String, Map<String, Object?>> manifests; // repo -> plugin.json

  PluginStoreService service() => PluginStoreService(
    now: () => clock,
    client: MockClient((req) async {
      if (req.url.host == 'api.github.com') {
        searchCalls++;
        if (searchFails) return http.Response('rate limited', 403);
        return http.Response(
          jsonEncode({
            'items': [
              {'full_name': 'alice/ypm-plugin-neteasefan', 'stargazers_count': 89, 'pushed_at': '2026-12-09T10:00:00Z', 'default_branch': 'main', 'archived': false},
              {'full_name': 'bob/ypm-plugin-small', 'stargazers_count': 3, 'pushed_at': '2026-11-01T10:00:00Z', 'default_branch': 'main', 'archived': false},
              {'full_name': 'carol/ypm-plugin-old', 'stargazers_count': 50, 'pushed_at': '2025-01-01T10:00:00Z', 'default_branch': 'main', 'archived': true},
              {'full_name': 'qier222/YesPlayMusic', 'stargazers_count': 34000, 'pushed_at': '2026-12-06T10:00:00Z', 'default_branch': 'main', 'archived': false},
              {'full_name': 'evil/..', 'stargazers_count': 1000, 'pushed_at': '2026-12-06T10:00:00Z', 'default_branch': 'main', 'archived': false},
              {'full_name': 'evil/../etc', 'stargazers_count': 1000, 'pushed_at': '2026-12-06T10:00:00Z', 'default_branch': 'main', 'archived': false},
              {'full_name': 'qier222/ypm-plugin-jellyfin', 'stargazers_count': 2, 'pushed_at': '2026-11-23T10:00:00Z', 'default_branch': 'main', 'archived': false},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      manifestCalls++;
      // /owner/repo/branch/plugin.json
      final parts = req.url.pathSegments;
      final repo = '${parts[0]}/${parts[1]}';
      final m = manifests[repo];
      if (m == null || parts.last != 'plugin.json') return http.Response('not found', 404);
      return http.Response(jsonEncode(m), 200, headers: {'content-type': 'text/plain; charset=utf-8'});
    }),
  );

  setUp(() {
    searchCalls = 0;
    manifestCalls = 0;
    searchFails = false;
    clock = DateTime.utc(2026, 12, 11, 12);
    manifests = {
      'qier222/ypm-plugin-jellyfin': manifest('jellyfin', 'Jellyfin'),
      'qier222/ypm-plugin-webdav': manifest('yesplaymusic.webdav', 'WebDAV', min: '3.1.0'),
      'alice/ypm-plugin-neteasefan': manifest('alice.netease', '网易云', icon: 'icon.png'),
      'bob/ypm-plugin-small': manifest('bob.small', 'Small', min: '9.9.9', icon: '../../secret'),
      'carol/ypm-plugin-old': manifest('carol.old', 'Old'),
    };
  });

  test('official plugins come first, then community by stars; junk is dropped', () async {
    final r = await service().load();
    expect(r.error, isEmpty);
    expect(r.plugins.map((p) => p.id), [
      'jellyfin', // official, in the official order
      'yesplaymusic.webdav',
      'alice.netease', // 89 stars
      'bob.small', // 3 stars
    ]);
    // Archived, no manifest (the app itself) and a malformed name are not listed.
    expect(r.plugins.any((p) => p.repo.contains('old')), isFalse);
    expect(r.plugins.any((p) => p.repo == 'qier222/YesPlayMusic'), isFalse);
    expect(r.plugins.any((p) => p.repo.contains('..')), isFalse);
    final byId = {for (final p in r.plugins) p.id: p};
    expect(byId['jellyfin']!.official, isTrue);
    expect(byId['alice.netease']!.official, isFalse);
    expect(byId['alice.netease']!.stars, 89);
    expect(byId['alice.netease']!.updatedAt, '2026-12-09');
    expect(byId['alice.netease']!.link, 'https://github.com/alice/ypm-plugin-neteasefan');
  });

  test('compatibility follows minAppVersion; icon addresses are checked', () async {
    final byId = {for (final p in (await service().load()).plugins) p.id: p};
    expect(byId['jellyfin']!.compatible, isTrue);
    expect(byId['yesplaymusic.webdav']!.compatible, isTrue); // needs 3.1.0, app is 3.1.1
    expect(byId['bob.small']!.compatible, isFalse); // needs 9.9.9
    expect(byId['alice.netease']!.iconUrl, 'https://raw.githubusercontent.com/alice/ypm-plugin-neteasefan/main/icon.png');
    expect(byId['bob.small']!.iconUrl, isEmpty, reason: 'a path with .. is not a safe icon');
  });

  test('the answer is cached; a refresh is rate-limited', () async {
    final s = service();
    await s.load();
    final firstManifests = manifestCalls;
    await s.load();
    await s.load(refresh: true); // too soon after the last fetch
    expect(searchCalls, 1);
    expect(manifestCalls, firstManifests);

    clock = clock.add(const Duration(minutes: 2));
    await s.load(refresh: true);
    expect(searchCalls, 2);

    clock = clock.add(const Duration(minutes: 20));
    await s.load(); // older than the 15 minutes
    expect(searchCalls, 3);
  });

  test('when GitHub search fails the official plugins are still listed', () async {
    searchFails = true;
    final r = await service().load();
    expect(r.error, isNotEmpty);
    expect(r.plugins.map((p) => p.id), ['jellyfin', 'yesplaymusic.webdav']);
  });

  test('a failed refresh keeps the earlier, fuller list', () async {
    final s = service();
    final good = await s.load();
    expect(good.plugins, hasLength(4));
    searchFails = true;
    clock = clock.add(const Duration(minutes: 30));
    final after = await s.load();
    expect(after.error, isNotEmpty);
    expect(after.plugins, hasLength(4));
  });

  test('parseManifest: localized descriptions, invalid ids and missing fields', () {
    final p = PluginStoreService.parseManifest('a/b', {
      'id': 'x.y',
      'name': 'X',
      'version': '1.0.0',
      'description': {'en': 'English', 'zh': '中文'},
    });
    expect(p, isNotNull);
    expect(p!.description, '中文');
    expect(p.author, 'a');
    expect(PluginStoreService.parseManifest('a/b', {'id': 'bad id!', 'name': 'X', 'version': '1'}), isNull);
    expect(PluginStoreService.parseManifest('a/b', {'id': 'ok', 'name': '', 'version': '1'}), isNull);
    expect(PluginStoreService.parseManifest('a/b', {'id': 'ok', 'name': 'X'}), isNull);
  });
}
