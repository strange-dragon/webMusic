import 'package:flutter/widgets.dart';

import '../data.dart';
import '../cache/requests.dart';
import '../l10n/l10n.dart';
import '../menus.dart';

import 'package:ypm_core/ypm_core.dart' as m;
import 'package:ypm_core/ypm_core.dart' hide Album, LyricLine, Track;

import '../shell.dart' show MiniPlayer;
import '../state.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart';
import 'library.dart' show HeartSmall;

// Text on the right sits on a background taken from the cover, where solid gray clashes with the cover color; use white / black + opacity instead,
// which on pure black (light theme: pure white) matches the original P.muted / P.faint gray.
Color get _muted =>
    P.dark ? wa(161 / 255) : ba(1 - 82 / 255); // #A1A1AA / #52525B
Color get _faint =>
    P.dark ? wa(133 / 255) : ba(1 - 113 / 255); // #85858F / #71717A

class AlbumPage extends StatelessWidget {
  const AlbumPage({super.key, required this.id, this.continuation});
  final String id;
  final Widget? continuation;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final al = app.albumOf(id);
    if (al == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(40, 20, 40, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BackBtn(onTap: app.back),
            const SizedBox(height: 48),
            tx(l.albumNotFound, 15, w: w600, c: P.faint),
          ],
        ),
      );
    }
    final saved = app.savedAlbums.contains(al.id);
    final kind = al.kind.isEmpty ? l.albumKindAlbum : al.kind;
    // (track, feat, index in the play queue; -1 for a greyed-out placeholder)
    final shown = app.albumDisplay(al.id);
    final rows = shown != null
        ? [for (final (t, play) in shown) (t, '', play)]
        : [
            for (final (i, t)
                in (app.albumTracks(al.id) ?? const <Track>[]).indexed)
              (t, '', i),
          ];
    final owned = rows.where((r) => r.$3 >= 0).toList();
    final minutes = (owned.fold(0, (a, r) => a + r.$1.seconds) / 60).round();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Extend 96 to the left (sidebar 72 + page slide 24) and 24 to the right: the background reaches the window's
        // left edge, shows under the translucent sidebar, and fades and slides with the page, so no edge shows during page changes.
        Positioned(
          left: -96,
          right: -24,
          top: 0,
          bottom: 0,
          child: CoverWash(coverId: al.cover),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 400,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: app.hasQueue ? MiniPlayer.bottomInset : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),
                        BackBtn(onTap: app.back),
                        const SizedBox(height: 36),
                        Flexible(child: _AlbumCover(id: al.cover)),
                        const SizedBox(height: 16),
                        tx(
                          al.year > 0 ? '$kind · ${al.year}' : kind,
                          13,
                          w: w700,
                          f: F.semi,
                          c: _muted,
                        ),
                        const SizedBox(height: 8),
                        Transform.translate(
                          offset: const Offset(-3, 0),
                          child: SizedBox(
                            width: 440,
                            child: tx(
                              al.title,
                              al.title.length > 9 ? 44 : 72,
                              w: w900,
                              f: F.wide,
                              lines: 2,
                              h: 1.05,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Tap(
                          onTap: al.artistRoute.isEmpty
                              ? null
                              : () => app.go(al.artistRoute),
                          builder: (_, h, _) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _AlbumArtistAvatar(
                                image: al.artistImage,
                                route: al.artistRoute,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: AnimatedDefaultTextStyle(
                                  duration: fast,
                                  style: ts(
                                    15,
                                    w: w700,
                                    f: F.semi,
                                    c: h ? accent : P.ink,
                                  ),
                                  child: CjkText(
                                    al.artist,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            PlayPill(
                              onTap: () =>
                                  app.playAlbum(al.id, shuffled: false),
                            ),
                            const SizedBox(width: 10),
                            RoundBtn(
                              icon: 'shuffle',
                              tip: l.actionShuffle,
                              onTap: (_) =>
                                  app.playAlbum(al.id, shuffled: true),
                            ),
                            const SizedBox(width: 10),
                            RoundBtn(
                              icon: saved ? 'heart-filled' : 'heart',
                              tip: saved ? l.actionUnsave : l.actionSaveAlbum,
                              on: saved,
                              onTap: (_) => app.toggleSaveAlbum(al),
                            ),
                            const SizedBox(width: 10),
                            RoundBtn(
                              icon: 'more',
                              tip: l.actionMore,
                              onTap: (ctx) =>
                                  menuBelow(ctx, albumMenu(ctx, al)),
                            ),
                          ],
                        ),
                        // The introduction a scrape found: three lines, tap to
                        // read it all.
                        if (al.description.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          ExpandableText(
                            text: al.description,
                            maxWidth: 400,
                            maxOpenHeight: 200,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 64),
                // Same as the playlist page: the header stays fixed, only the tracks below scroll
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 96),
                      SizedBox(
                        height: 28,
                        child: Row(
                          children: [
                            tx(l.albumTracksTitle, 20, w: w700, f: F.semi),
                            const Spacer(),
                            tx(
                              l.albumTracksDuration(owned.length, minutes),
                              13,
                              w: w600,
                              c: _faint,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(height: 1, color: P.line),
                      Expanded(
                        child: ScrollEdgeFade(
                          fadeStart: false,
                          child: ListView.builder(
                            padding: const EdgeInsets.only(
                              top: 12,
                              bottom: 200,
                            ),
                            itemCount:
                                rows.length +
                                1 +
                                (continuation == null ? 0 : 1),
                            itemBuilder: (_, i) => i < rows.length
                                ? Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: FadeIn(
                                      delay: (i < 14 ? i : 14) * 20,
                                      child: _AlbumTrackRow(
                                        i: i,
                                        track: rows[i].$1,
                                        feat: rows[i].$2,
                                        playIndex: rows[i].$3,
                                        album: al,
                                      ),
                                    ),
                                  )
                                : i == rows.length && continuation != null
                                ? continuation!
                                : Padding(
                                    padding: const EdgeInsets.only(top: 22),
                                    child: tx(
                                      _footer(al, l),
                                      12,
                                      w: w500,
                                      c: _faint,
                                      lines: null,
                                      h: 1.67,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AlbumCover extends StatelessWidget {
  const _AlbumCover({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: LayoutBuilder(
      builder: (_, constraints) {
        final size = constraints.maxWidth;
        final scale = size / 400;
        final radius = 20 * scale;
        return FadeIn(
          dy: 20,
          child: Container(
            decoration: squircle(
              radius,
              shadows: [
                BoxShadow(
                  color: ba(0.67),
                  blurRadius: 60 * scale,
                  offset: Offset(0, 24 * scale),
                  spreadRadius: -10 * scale,
                ),
              ],
            ),
            child: Cover(id, w: size, h: size, r: radius),
          ),
        );
      },
    ),
  );
}

/// Bottom of the list: release date (just the year when only the year is known), copyright on the next line.
String _footer(Album al, AppLocalizations l) {
  final d = al.released;
  final date = d != null
      ? l.albumReleasedOn(l.dateYearMonthDay(d.year, d.month, d.day))
      : al.year > 0
      ? l.albumReleasedIn(al.year)
      : '';
  return [date, al.copyright].where((s) => s.isNotEmpty).join('\n');
}

class _AlbumArtistAvatar extends StatefulWidget {
  const _AlbumArtistAvatar({required this.image, required this.route});
  final String image, route;

  @override
  State<_AlbumArtistAvatar> createState() => _AlbumArtistAvatarState();
}

class _AlbumArtistAvatarState extends State<_AlbumArtistAvatar> {
  String? _target;
  Future<m.ArtistPage>? _request;

  Widget _avatar(String image) => image.isNotEmpty
      ? Cover(image, w: 28, h: 28, r: 14)
      : Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: squircle(14, color: P.raised),
          child: Ico('user', size: 16, color: _faint),
        );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    // Use the same artist identity as the adjacent navigation link. Album responses
    // often omit the avatar or supply the service's generic artist image.
    final parts = Uri.tryParse(widget.route)?.pathSegments ?? const <String>[];
    if (parts.length != 3 ||
        parts[0] != 'artist' ||
        !parts[1].startsWith('@')) {
      return _avatar(widget.image);
    }
    final source = parts[1].substring(1), artist = parts[2];
    if (artist.isEmpty || !(app.sources[source]?.can(Op.artist) ?? false)) {
      return _avatar(widget.image);
    }
    final target = '${app.cacheSpace(source)}/$artist';
    if (_target != target) {
      _target = target;
      _request = null;
    }
    final req = DataReq.artist(source, artist);
    _request ??= app.getData(req);
    return FutureBuilder<m.ArtistPage>(
      key: ValueKey(target),
      future: _request,
      builder: (context, snapshot) {
        final image =
            (app.peekData(req) ?? snapshot.data)?.artist.imageUrl ?? '';
        return _avatar(image.isNotEmpty ? image : widget.image);
      },
    );
  }
}

class _AlbumTrackRow extends StatelessWidget {
  const _AlbumTrackRow({
    required this.i,
    required this.track,
    required this.feat,
    required this.album,
    this.playIndex = 0,
  });
  final int i;
  final Track track;
  final String feat;
  final Album album;

  /// Index in the album's play queue; negative for a track the library lacks,
  /// which is shown greyed out and cannot be played.
  final int playIndex;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (playIndex < 0) {
      return Opacity(
        opacity: 0.5,
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Center(
                    child: tx('${i + 1}', 13, w: w600, c: _faint, tnum: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: tx(track.title, 15, w: w700, c: _faint),
                ),
                tx(
                  track.seconds > 0 ? track.dur : '',
                  13,
                  w: w600,
                  c: _faint,
                  tnum: true,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final current = app.track.key == track.key;
    void play() =>
        current ? app.togglePlay() : app.playAlbum(album.id, start: playIndex);
    return Tap(
      onDoubleTap: play,
      songMenu: true,
      onMenu: track.ref == null
          ? null
          : (p) => showMenu(context, p, trackMenu(context, track)),
      builder: (_, h, _) => AnimatedContainer(
        duration: fast,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: squircle(
          12,
          color: current
              ? (P.dark ? wa(0.08) : ba(0.05))
              : (h ? (P.dark ? wa(0.05) : ba(0.03)) : const Color(0x00000000)),
        ),
        child: Row(
          children: [
            RowIndex(
              n: i + 1,
              hover: h,
              current: current,
              playing: app.playing,
              width: 26,
              align: Alignment.center,
              color: _faint,
              onTap: play,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: tx(
                      track.title,
                      15,
                      w: w700,
                      c: current ? accent : P.ink,
                    ),
                  ),
                  if (feat.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: tx(feat, 12, w: w500, c: _muted),
                    ),
                  ],
                ],
              ),
            ),
            if (h || app.liked.contains(track.key)) ...[
              HeartSmall(
                liked: app.liked.contains(track.key),
                onTap: () => app.toggleLike(track),
                color: _faint,
              ),
              const SizedBox(width: 8),
            ],
            if (track.ref != null)
              SongMoreButton(menu: () => trackMenu(context, track)),
            tx(track.dur, 13, w: w600, c: _faint, tnum: true),
          ],
        ),
      ),
    );
  }
}
