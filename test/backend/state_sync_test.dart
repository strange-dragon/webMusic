import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/backend/local_storage_stub.dart';
import 'package:yesplaymusic/backend/store.dart';

class _Disk implements LocalStorage {
  final items = <String, String>{};
  @override
  bool get available => true;
  @override
  int get length => items.length;
  @override
  String? key(int index) => items.keys.elementAt(index);
  @override
  String? getItem(String key) => items[key];
  @override
  void removeItem(String key) => items.remove(key);
  @override
  void setItem(String key, String value) => items[key] = value;
}

void main() {
  test('offline draft survives reload, conflicts are explicit, and late reads stay in their account', () async {
    const key = 'doc:prefs.json';
    final disk = _Disk();
    final values = <int, ({int rev, Object? value, bool present})>{
      1: (rev: 1, value: {'volume': 10}, present: true),
      2: (rev: 1, value: {'volume': 70}, present: true),
    };
    var online = true;
    var authenticated = 1;
    Completer<void>? lateRead;
    Completer<void>? getStarted;
    var successfulSaves = 0;

    http.Response reply(Object? body, [int status = 200]) =>
        http.Response(jsonEncode(body), status);
    final client = MockClient((request) async {
      if (request.url.path == '/api/login') {
        authenticated = (jsonDecode(request.body)['name'] == 'one') ? 1 : 2;
        return reply({
          'user': {'id': authenticated, 'name': '$authenticated'},
        });
      }
      if (!online) throw ApiException(0, 'offline');
      expect(request.url.pathSegments, ['api', 'state', key]);
      expect(request.url.queryParameters['versioned'], '1');
      final account = int.parse(request.headers['x-ypm-account']!);
      if (account != authenticated) {
        return reply({'code': 'account_changed'}, 409);
      }
      final original = values[account]!;
      if (request.method == 'GET') {
        if (account == 1 && lateRead != null) {
          getStarted!.complete();
          await lateRead!.future;
        }
        return reply({
          'revision': original.rev,
          'value': original.value,
          'present': original.present,
        });
      }
      if (request.headers['x-ypm-state-revision'] != '${original.rev}') {
        return reply({'code': 'state_conflict'}, 409);
      }
      final present = request.method != 'DELETE';
      final value = present ? jsonDecode(request.body)['value'] : null;
      final revision = original.rev + 1;
      values[account] = (rev: revision, value: value, present: present);
      successfulSaves++;
      return reply({'revision': revision, 'value': value, 'present': present});
    });

    await http.runWithClient(() async {
      final api = Api.instance;
      Future<void> login(String name) async {
        await api.login(name, 'password');
      }

      await login('one');
      final first = Store(api: api, storage: disk);
      addTearDown(first.deactivate);
      expect(await first.restoreDocuments(1, [key]), isTrue);
      expect(first.read(key), '{"volume":10}');

      online = false;
      first.write(key, '{"volume":20}');
      await first.flush();
      first.deactivate();
      final reloaded = Store(api: api, storage: disk);
      addTearDown(reloaded.deactivate);
      expect(await reloaded.restoreDocuments(1, [key]), isTrue);
      expect(reloaded.read(key), '{"volume":20}');
      expect(successfulSaves, 0);
      online = true;
      final deadline = DateTime.now().add(const Duration(seconds: 6));
      while (successfulSaves == 0 && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(values[1]!.value, {'volume': 20});
      expect(successfulSaves, 1);

      reloaded.write(key, '{"volume":25}');
      values[1] = (rev: 3, value: {'volume': 30}, present: true);
      await reloaded.flush();
      expect(reloaded.conflicts, [key]);
      expect(reloaded.read(key), '{"volume":25}');
      expect(values[1]!.value, {'volume': 30});
      await reloaded.keepLocal(key);
      expect(reloaded.conflicts, isEmpty);
      expect(values[1]!.value, {'volume': 25});

      reloaded.remove(key);
      await reloaded.flush();
      expect(values[1]!.present, isFalse);

      final oldRead = lateRead = Completer<void>();
      final started = getStarted = Completer<void>();
      final oldRestore = reloaded.restoreDocuments(1, [key]);
      await started.future;
      await login('two');
      expect(await reloaded.restoreDocuments(2, [key]), isTrue);
      oldRead.complete();
      expect(await oldRestore, isFalse);
      expect(reloaded.userId, 2);
      expect(reloaded.read(key), '{"volume":70}');
      expect(values[2]!.value, {'volume': 70});
    }, () => client);
  });
}
