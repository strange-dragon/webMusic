// Scrape dialog: search NetEase, QQ Music and MusicBrainz, and apply metadata.
//
// Uses the app's custom dialog system (showDialogCard) and its own widgets,
// not Flutter's material library.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ypm_core/ypm_core.dart' show coverArtArchiveThumbnailUrl;

import '../backend/api.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../ui.dart';

/// Opens a scrape dialog for a track.
/// [initialArtist] and [initialTitle] pre-fill the search fields.
/// [onApplied] is called with the chosen metadata when the user confirms, and
/// whether the song is to stay out of albums ("as a single"). Otherwise the
/// album in the result is used: joined if the library has it, created if not.
Future<void> showScrapeTrackDialog(
  BuildContext context, {
  required String initialArtist,
  required String initialTitle,
  required String? filePath,
  required void Function(ScrapedTrack metadata, bool asSingle) onApplied,
}) async {
  final l = context.l10n;
  final asSingle = ValueNotifier<bool>(false);
  final result = await _showScrapeDialog<ScrapedTrack>(
    asSingle: asSingle,
    context: context,
    title: l.actionScrapeTrack,
    initialArtist: initialArtist,
    initialTitle: initialTitle,
    search: (artist, title) =>
        Api.instance.searchMusicBrainzTrack(artist, title),
    // For files with missing or wrong tags that no text search can find.
    fingerprint: filePath == null
        ? null
        : () => Api.instance.identifyByFingerprint(filePath),
  );
  if (result != null) onApplied(result, asSingle.value);
  asSingle.dispose();
}

/// Opens a scrape dialog for an album.
/// [initialArtist] and [initialAlbum] pre-fill the search fields.
/// [onApplied] is called with the chosen metadata when the user confirms.
Future<void> showScrapeAlbumDialog(
  BuildContext context, {
  required String initialArtist,
  required String initialAlbum,
  required String albumId,
  required void Function(ScrapedAlbum metadata) onApplied,
}) async {
  final l = context.l10n;
  final result = await _showScrapeDialog<ScrapedAlbum>(
    context: context,
    title: l.actionScrapeAlbum,
    initialArtist: initialArtist,
    initialTitle: initialAlbum,
    search: (artist, album) =>
        Api.instance.searchMusicBrainzAlbum(artist, album),
  );
  if (result != null) onApplied(result);
}

Future<T?> _showScrapeDialog<T>({
  required BuildContext context,
  required String title,
  required String initialArtist,
  required String initialTitle,
  required Future<List<T>> Function(String artist, String title) search,
  Future<List<T>> Function()? fingerprint,

  /// When given, a switch "keep as a single" is shown and its value is kept here.
  ValueNotifier<bool>? asSingle,
}) async {
  final l = context.l10n;
  final artistCtrl = TextEditingController(text: initialArtist);
  final titleCtrl = TextEditingController(text: initialTitle);
  final artistFocus = FocusNode();
  final titleFocus = FocusNode();

  final results = ValueNotifier<List<T>?>(null);
  final selected = ValueNotifier<T?>(null);
  final searching = ValueNotifier<bool>(false);
  final error = ValueNotifier<String?>(null);

  Future<void> doSearch() async {
    searching.value = true;
    error.value = null;
    try {
      final res = await search(artistCtrl.text.trim(), titleCtrl.text.trim());
      results.value = res;
      selected.value = null;
      if (res.isEmpty) error.value = l.scrapeNoResults;
    } catch (e) {
      error.value = l.scrapeSearchFailed(e.toString());
    } finally {
      searching.value = false;
    }
  }

  Future<void> doFingerprint() async {
    searching.value = true;
    error.value = null;
    try {
      final res = await fingerprint!();
      results.value = res;
      selected.value = null;
      if (res.isEmpty) error.value = l.scrapeNoResults;
    } catch (e) {
      error.value = '$e'.replaceFirst('Exception: ', '');
    } finally {
      searching.value = false;
    }
  }

  // Search with the pre-filled metadata right away.
  doSearch();

  final completer = Completer<T?>();
  showDialogCard(
    context,
    title: title,
    width: 600,
    body: (close) => SizedBox(
      height: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _SearchField(
                  controller: artistCtrl,
                  focusNode: artistFocus,
                  placeholder: l.scrapeFieldArtist,
                  onSubmitted: (_) => titleFocus.requestFocus(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SearchField(
                  controller: titleCtrl,
                  focusNode: titleFocus,
                  placeholder: l.scrapeFieldTitle,
                  onSubmitted: (_) => doSearch(),
                ),
              ),
              const SizedBox(width: 12),
              ValueListenableBuilder<bool>(
                valueListenable: searching,
                builder: (_, busy, _) => Btn(
                  label: busy ? l.scrapeSearching : l.scrapeSearch,
                  icon: busy ? null : 'search',
                  iconWidget: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: Spinner(size: 16, delay: Duration.zero),
                        )
                      : null,
                  size: BtnSize.m,
                  kind: BtnKind.primary,
                  onTap: busy ? null : doSearch,
                ),
              ),
              if (fingerprint != null) ...[
                const SizedBox(width: 8),
                ValueListenableBuilder<bool>(
                  valueListenable: searching,
                  builder: (_, busy, _) => Btn(
                    label: context.tr('指纹识别', 'Identify by audio'),
                    size: BtnSize.m,
                    onTap: busy ? null : doFingerprint,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String?>(
            valueListenable: error,
            builder: (_, err, _) => err == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: tx(err, 12, w: w500, c: heart),
                  ),
          ),
          Expanded(
            child: ValueListenableBuilder<List<T>?>(
              valueListenable: results,
              builder: (_, res, _) {
                if (res == null) {
                  return const Center(child: Spinner());
                }
                if (res.isEmpty) {
                  return Center(
                    child: tx(l.scrapeNoResults, 14, w: w500, c: P.faint),
                  );
                }
                return ValueListenableBuilder<T?>(
                  valueListenable: selected,
                  builder: (_, sel, _) => ListView.separated(
                    itemCount: res.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (_, i) {
                      final item = res[i];
                      return _ResultRow<T>(
                        item: item,
                        isSelected: identical(sel, item),
                        onTap: () => selected.value = item,
                      );
                    },
                  ),
                );
              },
            ),
          ),
          if (asSingle != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: asSingle,
                  builder: (_, on, _) =>
                      Toggle(value: on, onChanged: (v) => asSingle.value = v),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: asSingle,
                    builder: (_, on, _) => tx(
                      on
                          ? context.tr(
                              '作为单曲：不绑定专辑，并从当前专辑中移出',
                              'As a single: not in any album, and taken out of its current album',
                            )
                          : context.tr(
                              '按结果识别专辑：本地已有就并入，没有就新建',
                              'Use the album in the result: joined if you have it, created if not',
                            ),
                      12,
                      w: w500,
                      c: P.muted,
                      lines: 2,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Btn(label: l.actionCancel, size: BtnSize.m, onTap: close),
              const SizedBox(width: 8),
              ValueListenableBuilder<T?>(
                valueListenable: selected,
                builder: (_, sel, _) => Btn(
                  label: l.scrapeApply,
                  size: BtnSize.m,
                  kind: BtnKind.primary,
                  onTap: sel == null
                      ? null
                      : () {
                          completer.complete(sel);
                          close();
                        },
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    onClose: () {
      if (!completer.isCompleted) completer.complete(null);
    },
  );

  return completer.future;
}

/// A capsule text input matching the app's field style (search artist/title).
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: focusNode,
    builder: (_, _) => GestureDetector(
      onTap: focusNode.requestFocus,
      child: AnimatedContainer(
        duration: fast,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: squircle(
          20,
          color: P.dark
              ? (focusNode.hasFocus ? wa(0.12) : wa(0.08))
              : (focusNode.hasFocus ? ba(0.10) : ba(0.06)),
        ),
        alignment: Alignment.centerLeft,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            ListenableBuilder(
              listenable: controller,
              builder: (_, _) => controller.text.isEmpty
                  ? IgnorePointer(
                      child: tx(placeholder, 13, w: w500, c: P.faint),
                    )
                  : const SizedBox.shrink(),
            ),
            EditableText(
              controller: controller,
              focusNode: focusNode,
              style: ts(13, w: w500, c: P.ink),
              cursorColor: accent,
              backgroundCursorColor: P.muted,
              selectionColor: accent.withValues(alpha: 0.35),
              cursorWidth: 2,
              cursorRadius: const Radius.circular(1),
              maxLines: 1,
              onSubmitted: onSubmitted,
            ),
          ],
        ),
      ),
    ),
  );
}

/// A selectable result row (cover + title + subtitle), highlighting when chosen.
class _ResultRow<T> extends StatelessWidget {
  const _ResultRow({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final T item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    selected: isSelected,
    builder: (_, hover, pressed) => AnimatedContainer(
      duration: fast,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: squircle(
        12,
        color: isSelected
            ? (P.dark ? wa(0.10) : ba(0.06))
            : (hover || pressed
                  ? (P.dark ? wa(0.06) : ba(0.04))
                  : const Color(0x00000000)),
      ),
      child: Row(
        children: [
          _ResultCover(coverUrl: _coverUrl(item)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                tx(_resultTitle(item), 14, w: w600),
                const SizedBox(height: 2),
                tx(
                  _resultSubtitle(item, context.isChinese),
                  12,
                  w: w500,
                  c: P.muted,
                ),
              ],
            ),
          ),
          if (isSelected) Ico('check-circle', size: 20, color: accent),
        ],
      ),
    ),
  );
}

String _coverUrl<T>(T item) {
  if (item is ScrapedTrack) return item.coverUrl ?? '';
  if (item is ScrapedAlbum) return item.coverUrl ?? '';
  return '';
}

String _resultTitle<T>(T item) {
  if (item is ScrapedTrack) return item.title;
  if (item is ScrapedAlbum) return item.title;
  return '';
}

/// Brand names of the scrape sources, shown at the end of a result row.
String _sourceLabel(String source, bool zh) => switch (source) {
  'netease' => zh ? '网易云' : 'NetEase',
  'qqmusic' => zh ? 'QQ音乐' : 'QQ Music',
  'kuwo' => zh ? '酷我' : 'Kuwo',
  'migu' => zh ? '咪咕' : 'Migu',
  'kugou' => zh ? '酷狗' : 'Kugou',
  'musicbrainz' => 'MusicBrainz',
  _ => source,
};

String _resultSubtitle<T>(T item, bool zh) {
  if (item is ScrapedTrack) {
    final parts = <String>[];
    if (item.artist.isNotEmpty) parts.add(item.artist);
    if (item.album?.isNotEmpty == true) parts.add(item.album!);
    if (item.year != null) parts.add('${item.year}');
    parts.add(_sourceLabel(item.source, zh));
    return parts.join(' · ');
  }
  if (item is ScrapedAlbum) {
    final parts = <String>[];
    if (item.artist.isNotEmpty) parts.add(item.artist);
    if (item.year != null) parts.add('${item.year}');
    parts.add(_sourceLabel(item.source, zh));
    return parts.join(' · ');
  }
  return '';
}

class _ResultCover extends StatelessWidget {
  const _ResultCover({required this.coverUrl});

  final String coverUrl;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 48,
      height: 48,
      decoration: squircle(8, color: P.raised),
      child: const Ico('music', size: 24, color: Color(0x80FFFFFF)),
    );
    if (coverUrl.isEmpty) return placeholder;
    final original = Cover(
      coverUrl,
      w: 48,
      h: 48,
      r: 8,
      unavailable: placeholder,
    );
    // CAA can have the original but no thumbnail. Fetch the original only for
    // that visible row on thumbnail failure, through the same image proxy.
    final thumbnail = coverArtArchiveThumbnailUrl(coverUrl, size: 250);
    return thumbnail == null
        ? original
        : Cover(thumbnail, w: 48, h: 48, r: 8, unavailable: original);
  }
}
