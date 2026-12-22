import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/backend/local_storage_stub.dart';
import 'package:yesplaymusic/backend/store.dart';

class _Disk extends LocalStorage {
  final entries = <String, String>{};
  @override
  bool get available => true;
  @override
  int get length => entries.length;
  @override
  String? key(int index) => entries.keys.elementAt(index);
  @override
  String? getItem(String key) => entries[key];
  @override
  void removeItem(String key) {
    entries.remove(key);
  }

  @override
  void setItem(String key, String value) {
    entries[key] = value;
  }
}

class _Api implements Api {
  var account = 1;
  var online = true;
  var writes = 0;
  final documents = <int, StateDocument>{};
  @override
  ApiUser get user => ApiUser(id: account, name: 'listener', isAdmin: false);
  @override
  int get sessionVersion => account;
  @override
  Future<StateDocument> readStateDocument(int owner, String key) async {
    if (!online) throw ApiException(0, 'offline');
    return documents[owner] ?? const StateDocument(0, false, null);
  }

  @override
  Future<StateDocument> saveStateDocument(
    int owner,
    String key,
    int expectedRevision, {
    required String? draft,
    ({String device, String instance})? playback,
  }) async {
    writes++;
    return documents[owner] = StateDocument(
      expectedRevision + 1,
      draft != null,
      draft == null ? null : jsonDecode(draft),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const key = Store.playerKey;
  const stale = {'name': 'stale', 'position': 1};
  const current = {'name': 'current', 'position': 12};
  test('verified projection beats legacy drafts across tabs, reload, offline and account changes', () async {
    final api = _Api();
    final disk = _Disk();
    final store = Store(api: api, storage: disk);
    addTearDown(store.deactivate);
    // Simulate an old offline tab before migration: do not drop its pending
    // draft until the server confirms this account has actually migrated.
    expect(await store.restoreDocuments(1, [key]), isTrue);
    store.write(key, jsonEncode(stale));
    final legacy = Map<String, String>.of(disk.entries);
    final projected = StateDocument.fromJson({
      'revision': 7,
      'present': true,
      'value': current,
      'playbackManaged': true,
    });
    api.documents[1] = projected;
    expect(await store.restoreDocuments(1, [key]), isTrue);
    expect(store.read(key), jsonEncode(current));

    // A still-open old browser tab writes the legacy draft back after upgrade.
    disk.entries.addAll(legacy);
    store.playerAuthority = () => (device: 'device', instance: 'instance');
    store.write(key, jsonEncode(stale));
    store.remove(key);
    await store.flush();
    expect(api.writes, 0);
    expect(store.read(key), jsonEncode(current));
    api.online = false;
    expect(await store.restoreDocuments(1, [key]), isTrue);
    expect(store.read(key), jsonEncode(current));
    // Switching accounts cannot replay either the late projection or draft.
    api.account = 2;
    api.online = true;
    expect(await store.restoreDocuments(2, [key]), isTrue);
    store.adoptPlaybackProjection(1, current);
    expect(store.read(key), isNull);
    store.write(key, jsonEncode(stale));
    store.playerAuthority = () => (device: 'device', instance: 'instance');
    await store.flush();
    expect(api.writes, 1);
    expect(api.documents[2]?.value, stale);
    expect(api.documents[1]?.value, current);
  });

  test('activation updates only local resume cache, including canonical empty queues', () async {
    final api = _Api();
    final disk = _Disk();
    final store = Store(api: api, storage: disk);
    addTearDown(store.deactivate);
    await store.restoreDocuments(1, [key]);
    store.playerAuthority = () => (device: 'device', instance: 'instance');
    store.write(key, jsonEncode(stale));
    store.adoptPlaybackProjection(1, current);
    store.adoptPlaybackProjection(1, {'tracks': []});
    store.write(key, jsonEncode(stale));
    await store.flush();
    expect(jsonDecode(store.read(key)!), {'tracks': []});
    expect(api.writes, 0);
  });
}
