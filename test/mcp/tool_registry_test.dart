import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:yesplaymusic/mcp/tool_registry.dart';
import 'package:yesplaymusic/mcp/tools_core.dart';
import 'package:yesplaymusic/mcp/tools_source.dart';
import 'package:yesplaymusic/data.dart' as app_data;

void main() {
  final tools = [...buildCoreTools(), ...buildLazyTools()];
  final byName = {for (final tool in tools) tool.name: tool};

  test('validates required fields, types, enums, bounds and array items', () {
    final queue = byName['manage_queue']!;
    expect(
      validateMcpToolArguments(queue, {'action': 'list', 'limit': 30}),
      isNull,
    );
    expect(
      validateMcpToolArguments(queue, {'action': 'not-an-action'}),
      isNotNull,
    );
    expect(
      validateMcpToolArguments(queue, {'action': 'list', 'limit': 101}),
      isNotNull,
    );
    expect(
      validateMcpToolArguments(queue, {'action': 'list', 'unexpected': true}),
      isNotNull,
    );

    final add = byName['add_to_playlist']!;
    expect(
      validateMcpToolArguments(add, {
        'playlistId': 'p1',
        'trackIds': ['t1', 't2'],
      }),
      isNull,
    );
    expect(
      validateMcpToolArguments(add, {
        'playlistId': 'p1',
        'trackIds': ['t1', 2],
      }),
      isNotNull,
    );
    expect(
      validateMcpToolArguments(add, {'playlistId': 'p1'}),
      isNotNull,
    );
  });

  test('read-only mode blocks every persistent data mutation', () {
    const expected = {
      'create_playlist',
      'add_to_playlist',
      'remove_from_playlist',
      'delete_playlist',
      'like_track',
      'dislike_track',
      'post_comment',
      'like_comment',
    };
    final mutating = tools
        .where((tool) => tool.mutatesData)
        .map((tool) => tool.name)
        .toSet();
    expect(mutating, expected);

    const readOnly = McpConfig(readOnly: true);
    for (final tool in tools) {
      expect(
        isBlockedByReadOnly(tool, readOnly),
        tool.mutatesData,
        reason: tool.name,
      );
    }
    expect(isBlockedByReadOnly(byName['control_playback']!, readOnly), isFalse);
    expect(isBlockedByReadOnly(byName['ypm_call_tool']!, readOnly), isFalse);
  });

  test('serializes optional artwork for now-playing consumers', () {
    final track = app_data.Track(
      title: 'Artwork song',
      artist: 'Artist',
      cover: 'https://music.example.test/api/img?u=https%3A%2F%2Fcdn.example.test%2Fcover.jpg',
      seconds: 180,
    );
    final encoded = serializeTrack(track);
    expect(encoded['hasArtwork'], isTrue);
    expect(encoded.values, isNot(contains(track.cover)));
    expect(encoded.containsKey('image_url'), isFalse);
  });

}
