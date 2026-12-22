part of 'lossless_media_service.dart';

/// The worker accepts only a private staged regular file and fixed arguments.
/// Input format is selected by signature, not URL, extension, or plugin code.
class _LosslessCodec {
  _LosslessCodec(this.ffmpeg, this.ffprobe, this.limit, this.deadline);
  final String ffmpeg, ffprobe;
  final int limit;
  final DateTime deadline;

  Future<String> _run(
    String executable,
    List<String> args, {
    int outLimit = 65536,
  }) async {
    final left = deadline.difference(DateTime.now());
    if (left.isNegative) throw _timeout;
    late Process process;
    try {
      process = await Process.start(
        executable,
        args,
        runInShell: false,
        includeParentEnvironment: false,
        environment: {'LC_ALL': 'C'},
      );
    } on ProcessException {
      throw _toolsMissing;
    }
    var expired = false, overflow = false;
    final timer = Timer(deadline.difference(DateTime.now()), () {
      expired = true;
      process.kill(ProcessSignal.sigkill);
    });
    final buffer = BytesBuilder(copy: false);
    try {
      await process.stdin.close();
      // Drain stderr without retaining it: it can contain private paths or tags.
      final output = process.stdout.listen((bytes) {
        if (overflow) return;
        if (bytes.length > outLimit - buffer.length) {
          overflow = true;
          process.kill(ProcessSignal.sigkill);
        } else {
          buffer.add(bytes);
        }
      }).asFuture<void>();
      final errors = process.stderr.drain<void>();
      final exit = await process.exitCode;
      await Future.wait([output, errors]);
      if (expired) throw _timeout;
      if (overflow || exit != 0) throw _badInput;
      return utf8.decode(buffer.takeBytes(), allowMalformed: true).trim();
    } finally {
      timer.cancel();
    }
  }

  static Future<String> _detect(File f) async {
    final fd = await f.open();
    late Uint8List h;
    try {
      h = await fd.read(64);
    } finally {
      await fd.close();
    }
    bool sig(int off, List<int> bytes) =>
        h.length >= off + bytes.length &&
        List.generate(
          bytes.length,
          (i) => h[off + i] == bytes[i],
        ).every((x) => x);
    bool at(int p, String text) => sig(p, text.codeUnits);
    if (at(0, 'fLaC')) return 'flac';
    if ((at(0, 'RIFF') || at(0, 'RF64') || at(0, 'RIFX')) && at(8, 'WAVE'))
      return 'wav';
    if (at(0, 'FORM') && (at(8, 'AIFF') || at(8, 'AIFC'))) return 'aiff';
    if (at(0, 'MAC ')) return 'ape';
    if (at(0, 'wvpk') && h.length >= 32) {
      final flags = ByteData.sublistView(h).getUint32(24, Endian.little);
      if ((flags & 0x80000008) != 0)
        throw _badQuality; // DSD or hybrid/correction sidecar.
      return 'wv';
    }
    if (at(0, 'TTA1')) return 'tta';
    if (at(0, 'tBaK')) return 'tak';
    if (at(0, 'caff')) return 'caf';
    if (at(0, 'OggS')) return 'ogg';
    if (at(4, 'ftyp')) return 'mov';
    if (sig(0, [0x1a, 0x45, 0xdf, 0xa3])) return 'matroska';
    if (sig(0, [
      0x30,
      0x26,
      0xb2,
      0x75,
      0x8e,
      0x66,
      0xcf,
      0x11,
      0xa6,
      0xd9,
      0x00,
      0xaa,
      0x00,
      0x62,
      0xce,
      0x6c,
    ]))
      return 'asf';
    if (at(0, 'DSD ') || at(0, 'FRM8')) throw _badQuality;
    if (h.length > 1 && h[0] == 255 && h[1] & 0xf6 == 0xf0) return 'aac';
    if (at(0, 'ID3') || h.length > 1 && h[0] == 255 && h[1] & 0xe0 == 0xe0)
      return 'mp3';
    throw _badInput;
  }

  List<String> _input(String format, File f) => [
    '-protocol_whitelist',
    'file,pipe',
    '-format_whitelist',
    switch (format) {
      'mov' => 'mov,mp4,m4a,3gp,3g2,mj2',
      'matroska' => 'matroska,webm',
      _ => format,
    },
    '-max_streams',
    '8',
    '-probesize',
    '4194304',
    '-analyzeduration',
    '3000000',
    '-threads',
    '1',
    '-f',
    format,
    if (format == 'mov') ...['-enable_drefs', '0', '-use_absolute_path', '0'],
    '-i',
    f.path,
  ];

  Future<({Map stream, double duration})> _probe(
    File f,
    String fmt, {
    bool allowMissingDuration = false,
  }) async {
    final raw = await _run(ffprobe, [
      '-v',
      'error',
      '-max_alloc',
      '67108864',
      ..._input(fmt, f),
      '-select_streams',
      'a',
      '-show_entries',
      'stream=codec_name,sample_fmt,sample_rate,channels,channel_layout,bits_per_raw_sample,bits_per_sample,duration:format=duration',
      '-of',
      'json',
    ]);
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw _badInput;
    }
    final rows = decoded is Map ? decoded['streams'] : null;
    if (rows is! List || rows.length != 1 || rows.single is! Map)
      throw _badInput;
    final s = rows.single as Map, container = decoded['format'];
    final duration =
        double.tryParse('${s['duration']}') ??
        double.tryParse('${container is Map ? container['duration'] : null}');
    if (duration == null || !duration.isFinite || duration <= 0) {
      if (allowMissingDuration) return (stream: s, duration: 0.0);
      throw _badInput;
    }
    if (duration > 7200) throw _tooLarge;
    return (stream: s, duration: duration);
  }

  Future<_Cached> convert(
    File input,
    Directory work,
    Set<String> profiles,
  ) async {
    final fmt = await _detect(input),
        src = await _probe(input, fmt),
        s = src.stream;
    final codec = s['codec_name'] as String? ?? '';
    // Reject unsupported decoder families, notably DSD/DST; PCM conversion
    // is not lossless DSD preservation.
    if (!(codec.startsWith('pcm_') ||
        const {
          'flac',
          'alac',
          'ape',
          'wavpack',
          'tta',
          'tak',
          'wmalossless',
          'wmav1',
          'wmav2',
          'wmapro',
          'aac',
          'mp3',
          'opus',
          'vorbis',
          'speex',
        }.contains(codec)))
      throw _badQuality;
    final rate = int.tryParse('${s['sample_rate']}') ?? 0,
        ch = int.tryParse('${s['channels']}') ?? 0;
    if (rate <= 0 || rate > 384000 || ch <= 0 || ch > 8) throw _badQuality;
    final layout = s['channel_layout'];
    if (ch > 2 && (layout is! String || layout == 'unknown' || layout.isEmpty))
      throw _badQuality;
    final sf = '${s['sample_fmt']}'.replaceFirst(RegExp(r'p$'), '');
    int bits = int.tryParse('${s['bits_per_raw_sample']}') ?? 0;
    if (bits <= 0) bits = int.tryParse('${s['bits_per_sample']}') ?? 0;
    if (bits == 0)
      bits = switch (sf) {
        's16' => 16,
        's32' => 32,
        'flt' => 32,
        'dbl' => 64,
        _ => 0,
      };
    final floating = sf == 'flt' || sf == 'dbl';
    if (floating) bits = sf == 'flt' ? 32 : 64;
    if (!floating &&
        (!{'s16', 's32'}.contains(sf) || !{16, 24, 32}.contains(bits)))
      throw _badQuality;
    final flac = !floating && bits <= 24 && profiles.contains('flac');
    final target = floating ? 'float$bits' : 'pcm$bits';
    if (!flac && !profiles.contains(target)) throw _badQuality;
    final ext = flac ? 'flac' : 'wav',
        encoder = flac ? 'flac' : 'pcm_${floating ? 'f' : 's'}${bits}le';
    if ((src.duration * rate * ch * (bits / 8)).ceil() + 65536 > limit)
      throw _tooLarge;
    // Repackage an already compatible elementary stream without an encode.
    // The independent decoded-sample check below still applies to stream copy.
    final remux = codec == encoder;
    final scratch = File(p.join(work.path, 'converted.$ext'));
    final hashCodec = floating ? 'pcm_f${bits}le' : 'pcm_s32le';
    final common = [
      '-nostdin',
      '-hide_banner',
      '-v',
      'error',
      '-xerror',
      '-max_alloc',
      '67108864',
      '-filter_threads',
      '1',
    ];
    final stripped = [
      '-map',
      '0:a:0',
      '-vn',
      '-sn',
      '-dn',
      '-map_metadata',
      '-1',
      '-map_chapters',
      '-1',
      '-threads',
      '1',
    ];
    final digestArgs = [
      ...stripped,
      '-c:a',
      hashCodec,
      '-f',
      'hash',
      '-hash',
      'sha256',
      'pipe:1',
    ];
    Future<String> write(bool copy) async {
      final hash = await _run(ffmpeg, [
        ...common,
        ..._input(fmt, input),
        ...stripped,
        '-c:a',
        copy ? 'copy' : encoder,
        if (flac && !copy) ...[
          '-sample_fmt',
          bits == 16 ? 's16' : 's32',
          '-bits_per_raw_sample',
          '$bits',
          '-compression_level',
          '2',
        ],
        '-fs',
        '$limit',
        '-f',
        ext,
        '-y',
        scratch.path,
        ...digestArgs,
      ], outLimit: 256);
      final length = await scratch.length();
      if (length <= 0 || length >= limit) throw _tooLarge;
      return hash;
    }

    var sourceHash = await write(remux);
    var out = await _probe(scratch, ext, allowMissingDuration: remux && flac);
    // Some Ogg-FLAC streams put the duration only in Ogg granules. Stream copy
    // then produces a native FLAC with unset total samples. Prefer the copy
    // when its duration agrees; otherwise rebuild a proper native header.
    if (remux &&
        flac &&
        (out.duration <= 0 || (src.duration - out.duration).abs() > 1 / rate)) {
      sourceHash = await write(false);
      out = await _probe(scratch, ext);
      if ((src.duration - out.duration).abs() > 1 / rate) throw _badQuality;
    }
    if ('${out.stream['sample_rate']}' != '$rate' ||
        out.stream['channels'] != ch ||
        (ch > 2 && out.stream['channel_layout'] != layout) ||
        out.stream['codec_name'] != encoder)
      throw _badQuality;
    final resultHash = await _run(ffmpeg, [
      ...common,
      ..._input(ext, scratch),
      ...digestArgs,
    ], outLimit: 256);
    if (!RegExp(r'^SHA256=[0-9a-fA-F]{64}$').hasMatch(sourceHash) ||
        sourceHash != resultHash)
      throw _badQuality;
    return (file: scratch, type: flac ? 'audio/flac' : 'audio/wav');
  }
}
