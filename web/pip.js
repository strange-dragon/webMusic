// The mini player window: Document Picture-in-Picture when the browser
// exposes the API, with a plain popup/window fallback otherwise.
//
// This file owns the whole window — markup, styles and interaction — so the
// Flutter side only has to push a state object at it and listen for commands.
// Keeping it here means the window can be restyled without rebuilding the app,
// and nothing about the main page's layout has to change.
//
// Contract (see lib/pip/pip_bridge.dart):
//   window.ypmPip.update(json)          state, pushed by Dart
//   window.ypmPip.setHandlers(fn)       Dart registers one callback
//   window.ypmPip.open() / close()      must be called from a user gesture
//   window.ypmPip.isOpen() / available()
//   window.ypmPip.preview()             mounts the same UI in a local iframe
//
// Messages to Dart: {t:'opened'|'closed'|'blocked'|'cmd', ...}

(function () {
  'use strict';
  if (window.ypmPip) return;

  var WIDTH = 380;
  var HEIGHT = 220;
  var appName = document.title || 'webMusic';

  // The app's own icon set, used as CSS masks so the glyphs are pixel-identical
  // to the ones in the player bar instead of hand-copied paths.
  var ICONS = {
    play: 'play',
    pause: 'pause',
    prev: 'previous',
    next: 'next',
    volume: 'volume',
    mute: 'mute',
    heart: 'heart',
    heartFull: 'heart-filled',
    close: 'close',
  };

  // Mirrors theme.dart: Archivo for Latin, the same CJK fallbacks, the same
  // radii and the same shadow as the player bar's segments (_segShadow).
  var CSS = [
    '@font-face{font-family:Archivo;src:url("assets/fonts/Archivo-400.ttf") format("truetype");font-weight:400;font-display:swap}',
    '@font-face{font-family:Archivo;src:url("assets/fonts/Archivo-500.ttf") format("truetype");font-weight:500;font-display:swap}',
    '@font-face{font-family:Archivo;src:url("assets/fonts/Archivo-600.ttf") format("truetype");font-weight:600;font-display:swap}',
    '@font-face{font-family:Archivo;src:url("assets/fonts/Archivo-700.ttf") format("truetype");font-weight:700;font-display:swap}',
    ':root{',
    '--ground:#0b0b0d;--surface:#18181b;--raised:#242428;--hover:#303036;',
    '--line:rgba(255,255,255,.06);--ink:#f7f7f8;--muted:#a1a1aa;--faint:#85858f;',
    '--floating:#18181b;--accent:#d6b0fa;--shadow:0 12px 32px -8px rgba(0,0,0,.63);',
    '--ring:0 0 0 0 rgba(0,0,0,0)',
    '}',
    '*{box-sizing:border-box;margin:0;padding:0}',
    '[hidden]{display:none!important}',
    'html,body{height:100%;overflow:hidden;background:var(--ground);color:var(--ink);',
    'font-family:Archivo,"PingFang SC","PingFang TC","Hiragino Sans GB","Hiragino Sans",',
    '"Apple SD Gothic Neo","Heiti SC","Microsoft YaHei","Noto Sans CJK SC",sans-serif;',
    '-webkit-font-smoothing:antialiased;user-select:none;cursor:default}',
    'body{padding:12px 14px;display:flex;flex-direction:column;gap:6px}',
    'body.light{box-shadow:inset 0 0 0 1px var(--line)}',
    // Cover + title, exactly the sizes the player bar uses (15/700 and 13/500).
    '.head{display:flex;align-items:center;gap:12px;flex:none}',
    // The tile owns the size and the shadow so the artwork can simply fill it;
    // when a track has no art the img is dropped and a quiet note glyph shows
    // instead of an empty box.
    '.coverbox{position:relative;width:64px;height:64px;border-radius:18px;flex:none;',
    'background:var(--raised);box-shadow:var(--shadow);overflow:hidden}',
    '.cover{display:block;width:100%;height:100%;object-fit:cover}',
    '.cover.none{display:none}',
    '.ph{position:absolute;inset:0;display:none;place-items:center}',
    '.cover.none+.ph{display:grid}',
    '.ph::before{content:"";width:26px;height:26px;background:var(--faint);opacity:.5;',
    '-webkit-mask:url("assets/icons/music.svg") center/contain no-repeat;',
    'mask:url("assets/icons/music.svg") center/contain no-repeat}',
    '.meta{min-width:0;flex:1}',
    '.title{font-size:15px;font-weight:700;line-height:20px;white-space:nowrap;overflow:hidden;',
    'text-overflow:ellipsis}',
    '.artist{margin-top:3px;font-size:13px;font-weight:500;line-height:17px;color:var(--muted);',
    'white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    // Lyrics: three lines, the middle one is the song's current line. The mask
    // fades both edges the way the page fades under the player bar.
    '.lrc{flex:1;min-height:0;display:flex;flex-direction:column;justify-content:center;',
    'align-items:center;gap:2px;text-align:center;overflow:hidden;',
    '-webkit-mask-image:linear-gradient(180deg,transparent,#000 16%,#000 84%,transparent);',
    'mask-image:linear-gradient(180deg,transparent,#000 16%,#000 84%,transparent)}',
    '.ln{max-width:100%;font-size:12px;font-weight:500;line-height:16px;color:var(--faint);',
    'opacity:.85;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;',
    'transition:color .18s ease,opacity .18s ease,font-size .18s ease}',
    '.ln[hidden]{display:none}',
    '.ln.seek{cursor:pointer}',
    '.ln.seek:hover{color:var(--muted)}',
    '.ln.cur{font-size:15px;font-weight:600;line-height:20px;color:var(--ink);opacity:1;',
    'white-space:normal;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}',
    '.sub{display:block;font-size:11px;font-weight:500;line-height:15px;color:var(--muted);margin-top:1px}',
    // Progress: a 4px rail with a 12px hit area, accent fill, CSS-interpolated.
    '.bar{position:relative;height:4px;border-radius:2px;background:var(--raised);flex:none;cursor:pointer}',
    '.bar::before{content:"";position:absolute;left:0;right:0;top:-6px;bottom:-6px}',
    '.bar .fill{position:absolute;left:0;top:0;bottom:0;border-radius:2px;background:var(--accent);width:0}',
    '.bar .knob{position:absolute;top:50%;width:10px;height:10px;margin:-5px 0 0 -5px;border-radius:50%;',
    'background:var(--ink);opacity:0;transition:opacity .12s;pointer-events:none}',
    '.bar:hover .knob,.bar.drag .knob{opacity:1}',
    '.times{display:flex;justify-content:space-between;font-size:10px;font-weight:500;',
    'color:var(--faint);font-variant-numeric:tabular-nums;line-height:11px}',
    // Controls.
    '.ctrl{display:flex;align-items:center;justify-content:center;gap:12px;flex:none;height:46px;position:relative}',
    '.btn{width:28px;height:28px;border:0;border-radius:14px;background:transparent;color:var(--ink);',
    'display:grid;place-items:center;cursor:pointer;padding:0;transition:background .12s,transform .12s}',
    '.btn:hover{background:var(--hover)}',
    '.btn:active{transform:scale(.92)}',
    '.btn[disabled]{opacity:.35;pointer-events:none}',
    '.btn.play{width:46px;height:46px;border-radius:50%;background:var(--ink);color:var(--ground)}',
    '.btn.play:hover{background:var(--ink);transform:scale(1.04)}',
    '.i{display:block;width:20px;height:20px;background:currentColor;',
    '-webkit-mask-position:center;mask-position:center;',
    '-webkit-mask-size:contain;mask-size:contain;',
    '-webkit-mask-repeat:no-repeat;mask-repeat:no-repeat}',
    '.btn.play .i{width:28px;height:28px}',
    '.ctrl .skip{width:40px;height:40px;border-radius:50%}.skip .i{width:30px;height:30px}',
    '.like{width:24px;height:24px;border-radius:12px;color:var(--muted)}',
    '.like .i{width:18px;height:18px}',
    '.like.on{color:var(--accent)}',
    '.sound{position:absolute;right:0;display:flex;align-items:center;gap:4px}',
    '.volume{position:relative}.volume>.btn{width:32px;height:32px;border-radius:50%}',
    '.vol-panel{position:absolute;bottom:100%;right:0;padding-bottom:4px;visibility:hidden;opacity:0;',
    'transition:opacity .12s,visibility 0s .12s;z-index:2}',
    '.volume:hover .vol-panel,.volume:has(:focus-visible) .vol-panel,.volume:has(.drag) .vol-panel{',
    'visibility:visible;opacity:1;transition-delay:0s}',
    '.vol-box{border:1px solid var(--line);padding:14px 12px;border-radius:14px;background:var(--floating);box-shadow:var(--shadow)}',
    '.vol{width:108px;height:5px;border-radius:3px;background:var(--raised);position:relative;cursor:pointer;touch-action:none}',
    '.vol::before{content:"";position:absolute;left:0;right:0;top:-8px;bottom:-8px}',
    '.vol .vfill{position:absolute;left:0;top:0;bottom:0;border-radius:2px;background:var(--muted);width:0}',
    '.gap{flex:1}',
    '.empty .lrc{opacity:.5}',
    // Sizes the window can be dragged to. The PiP window is resizable, so the
    // layout has to survive anything from a strip to a square.
    '@media (max-height:196px){.coverbox{width:56px;height:56px;border-radius:16px}',
    '.ln{font-size:11px;line-height:14px}.ln.cur{font-size:13px;line-height:18px}.sub{display:none}}',
    '@media (max-width:310px){.ctrl{justify-content:flex-start;gap:6px}}',
    '@media (max-width:236px){.ctrl .skip{width:32px}.sound{gap:0}.ctrl{gap:2px}}',
    '@media (max-height:170px){body{padding:6px 12px;gap:3px}.coverbox{width:44px;height:44px}}',
    '@media (max-height:160px){.lrc{gap:0}.ln{line-height:13px}.ln.cur{font-size:12px;line-height:16px}}',
    '@media (max-height:140px){.lrc{display:none}}',
    '@media (max-height:118px){body{padding:4px 10px;gap:2px;justify-content:center}',
    '.head{gap:10px}.coverbox{width:36px;height:36px;border-radius:10px}.bar,.times{display:none}}',
    '@media (max-width:344px){.artist{display:none}.title{font-size:14px}}',
    '@media (max-width:288px){.like{display:none}.times{display:none}.ctrl{gap:4px;justify-content:flex-start}}',
    '@media (min-height:296px){.coverbox{width:88px;height:88px;border-radius:22px}',
    '.ln.cur{font-size:17px;line-height:22px}.lrc{gap:4px}.head{gap:14px}}',
    '@media (prefers-reduced-motion:reduce){*{transition:none!important}}',
  ].join('');

  var BODY = [
    '<div class="head">',
    '<div class="coverbox"><img class="cover none" alt=""><span class="ph"></span></div>',
    '<div class="meta"><div class="title">&nbsp;</div><div class="artist">&nbsp;</div></div>',
    '<button class="btn like" data-c="like" tabindex="-1"><span class="i"></span></button>',
    '</div>',
    '<div class="lrc">',
    '<div class="ln prev" hidden></div>',
    '<div class="ln cur"></div>',
    '<div class="ln next" hidden></div>',
    '</div>',
    '<div class="bar"><div class="fill"></div><div class="knob"></div></div>',
    '<div class="times"><span class="el">0:00</span><span class="tot">0:00</span></div>',
    '<div class="ctrl">',
    '<button class="btn skip" data-c="prev"><span class="i"></span></button>',
    '<button class="btn play" data-c="toggle"><span class="i"></span></button>',
    '<button class="btn skip" data-c="next"><span class="i"></span></button>',
    '<div class="sound"><div class="volume">',
    '<button class="btn" data-c="mute"><span class="i"></span></button>',
    '<div class="vol-panel"><div class="vol-box"><div class="vol"><div class="vfill"></div></div></div></div>',
    '</div><button class="btn" data-c="close" hidden><span class="i"></span></button></div>',
    '</div>',
  ].join('');

  var win = null;
  var doc = null;
  var mode = '';
  var handler = null;
  var state = null;
  var els = null;
  var winPoll = 0;
  var previewFrame = null;
  var themeCache = {};
  var timing = { pos: 0, at: 0, playing: false, dur: 0 };
  var dragging = { pos: false, vol: false };
  var lastVolumeSent = 0;

  function post(message) {
    if (!handler) return;
    try {
      handler(JSON.stringify(message));
    } catch (e) {
      // A throwing Dart callback must not break the window's own handlers.
      console.warn('ypmPip callback failed', e);
    }
  }

  function now() {
    return performance.now();
  }

  function cssUrl(name) {
    return 'url("assets/icons/' + name + '.svg")';
  }

  function setIcon(el, name) {
    if (!el) return;
    var v = cssUrl(name);
    if (el.getAttribute('data-icon') === name) return;
    el.setAttribute('data-icon', name);
    el.style.webkitMaskImage = v;
    el.style.maskImage = v;
  }

  function setText(el, text) {
    if (!el) return;
    var v = text == null ? '' : String(text);
    if (el.textContent !== v) el.textContent = v;
  }

  function pct(pos, dur) {
    if (!(dur > 0)) return 0;
    return Math.max(0, Math.min(100, (pos / dur) * 100));
  }

  // ── window plumbing ────────────────────────────────────────────────────

  function available() {
    try {
      return !!(window.documentPictureInPicture &&
        typeof window.documentPictureInPicture.requestWindow === 'function');
    } catch (e) {
      return false;
    }
  }

  function isOpen() {
    return !!(doc && (mode === 'preview' || (win && !win.closed)));
  }

  function mount(target, opts) {
    doc = target;
    mode = opts.mode;
    var base = opts.base;
    var theme = state && state.theme ? state.theme : null;
    doc.head.innerHTML =
      '<meta charset="utf-8"><base href="' + base + '">' +
      '<style>' + CSS + '</style>';
    doc.title = appName;
    // The popup has a separate document; use the main page's resolved icon URL.
    var icon = document.querySelector('link[rel~="icon"]');
    if (icon) {
      var popupIcon = doc.importNode(icon, true);
      popupIcon.href = icon.href;
      doc.head.appendChild(popupIcon);
    }
    doc.body.innerHTML = BODY;
    els = {
      body: doc.body,
      cover: doc.querySelector('.cover'),
      title: doc.querySelector('.title'),
      artist: doc.querySelector('.artist'),
      like: doc.querySelector('.like'),
      likeIcon: doc.querySelector('.like .i'),
      lrc: doc.querySelector('.lrc'),
      prev: doc.querySelector('.ln.prev'),
      cur: doc.querySelector('.ln.cur'),
      next: doc.querySelector('.ln.next'),
      bar: doc.querySelector('.bar'),
      fill: doc.querySelector('.fill'),
      knob: doc.querySelector('.knob'),
      el: doc.querySelector('.el'),
      tot: doc.querySelector('.tot'),
      play: doc.querySelector('.btn.play .i'),
      volume: doc.querySelector('.vol'),
      vfill: doc.querySelector('.vfill'),
      mute: doc.querySelector('[data-c="mute"] .i'),
      close: doc.querySelector('[data-c="close"]'),
    };
    themeCache = {};
    if (theme) applyTheme(theme);
    if (mode === 'window') els.close.removeAttribute('hidden');
    setIcon(els.play, ICONS.play);
    setIcon(els.mute, ICONS.volume);
    setIcon(els.likeIcon, ICONS.heart);
    setIcon(doc.querySelector('[data-c="prev"] .i'), ICONS.prev);
    setIcon(doc.querySelector('[data-c="next"] .i'), ICONS.next);
    setIcon(doc.querySelector('[data-c="close"] .i'), ICONS.close);
    bind(els, doc);
    // The PiP window is resizable; keep the progress fill's transition sane
    // after a resize by re-anchoring on the next state push.
    try {
      doc.defaultView.addEventListener('resize', function () {
        if (state && !dragging.pos) paintProgress(state);
      });
    } catch (e) {}
    if (state) render(state, true);
  }

  function bind(els, doc) {
    doc.addEventListener('click', function (e) {
      var btn = e.target.closest ? e.target.closest('[data-c]') : null;
      if (!btn) return;
      var c = btn.getAttribute('data-c');
      if (c === 'toggle') send('toggle');
      else if (c === 'next') send('next');
      else if (c === 'prev') send('prev');
      else if (c === 'like') send('like');
      else if (c === 'mute') send('mute');
      else if (c === 'close') close();
    });

    doc.addEventListener('dblclick', function (e) {
      // Double-clicking the artwork pops the main window back up, the way the
      // desktop app's mini player does.
      if (e.target.closest && e.target.closest('.coverbox')) focusOpener();
    });

    // Clicking a lyric line jumps there (Better Lyrics does the same).
    [els.prev, els.cur, els.next].forEach(function (line) {
      line.addEventListener('click', function () {
        var start = Number(line.getAttribute('data-start'));
        if (isFinite(start) && start >= 0) send('seek', start);
      });
    });

    bindScrub(els.bar, function (frac) {
      var dur = state && state.duration ? state.duration : 0;
      send('seek', Math.max(0, frac * dur));
    });

    bindDrag(els.volume, function (frac) {
      applyVolume(frac);
      // Trail the thumb at ~60ms instead of flooding the audio engine; the
      // final value is always sent on pointerup.
      var t = now();
      if (t - lastVolumeSent > 60) {
        lastVolumeSent = t;
        send('volume', frac);
      }
    }, function (frac) {
      send('volume', frac);
    });

    doc.addEventListener('keydown', function (e) {
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      if (e.key === ' ' || e.key === 'Spacebar') {
        e.preventDefault();
        send('toggle');
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault();
        send('seekBy', -5);
      } else if (e.key === 'ArrowRight') {
        e.preventDefault();
        send('seekBy', 5);
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        send('volumeBy', 0.05);
      } else if (e.key === 'ArrowDown') {
        e.preventDefault();
        send('volumeBy', -0.05);
      }
    });
  }

  // Drags that only move a local thumb; the value is committed by `commit`.
  function bindDrag(el, move, commit) {
    if (!el) return;
    var active = false;
    el.addEventListener('pointerdown', function (e) {
      active = true;
      dragging.vol = true;
      el.classList.add('drag');
      try { el.setPointerCapture(e.pointerId); } catch (_) {}
      move(fracOf(el, e));
    });
    el.addEventListener('pointermove', function (e) {
      if (!active) return;
      move(fracOf(el, e));
    });
    var end = function (e) {
      if (!active) return;
      active = false;
      dragging.vol = false;
      el.classList.remove('drag');
      commit(fracOf(el, e));
    };
    el.addEventListener('pointerup', end);
    el.addEventListener('pointercancel', function () {
      active = false;
      dragging.vol = false;
      el.classList.remove('drag');
    });
  }

  // The seek bar: dragging only paints locally, the seek happens on release.
  function bindScrub(el, commit) {
    if (!el) return;
    var active = false;
    var paint = function (frac) {
      var dur = state && state.duration ? state.duration : 0;
      stopTransition(els.fill);
      els.fill.style.width = frac * 100 + '%';
      els.knob.style.left = frac * 100 + '%';
      setText(els.el, fmtTime(frac * dur));
    };
    el.addEventListener('pointerdown', function (e) {
      if (!state || !(state.duration > 0)) return;
      active = true;
      dragging.pos = true;
      el.classList.add('drag');
      try { el.setPointerCapture(e.pointerId); } catch (_) {}
      paint(fracOf(el, e));
    });
    el.addEventListener('pointermove', function (e) {
      if (active) paint(fracOf(el, e));
    });
    var end = function (e) {
      if (!active) return;
      active = false;
      dragging.pos = false;
      el.classList.remove('drag');
      commit(fracOf(el, e));
      if (state) paintProgress(state, true);
    };
    el.addEventListener('pointerup', end);
    el.addEventListener('pointercancel', function () {
      active = false;
      dragging.pos = false;
      el.classList.remove('drag');
      if (state) paintProgress(state, true);
    });
  }

  function fracOf(el, e) {
    var r = el.getBoundingClientRect();
    if (!r.width) return 0;
    return Math.max(0, Math.min(1, (e.clientX - r.left) / r.width));
  }

  function fmtTime(sec) {
    if (!isFinite(sec) || sec < 0) sec = 0;
    var s = Math.round(sec);
    return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
  }

  function send(c, v) {
    post({ t: 'cmd', c: c, v: typeof v === 'number' ? v : null });
  }

  function focusOpener() {
    try { window.focus(); } catch (e) {}
    post({ t: 'cmd', c: 'focus', v: null });
  }

  // ── rendering ─────────────────────────────────────────────────────────

  function applyTheme(theme) {
    if (!doc) return;
    var root = doc.documentElement;
    var keys = ['ground', 'surface', 'raised', 'hover', 'line', 'ink',
      'muted', 'faint', 'floating', 'accent'];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var v = theme[k];
      if (!v || themeCache[k] === v) continue;
      themeCache[k] = v;
      root.style.setProperty('--' + k, v);
    }
    if (themeCache.__dark !== theme.dark) {
      themeCache.__dark = theme.dark;
      root.style.colorScheme = theme.dark ? 'dark' : 'light';
      els.body.classList.toggle('light', !theme.dark);
      root.style.setProperty('--shadow', theme.dark
        ? '0 12px 32px -8px rgba(0,0,0,.63)'
        : '0 12px 32px -8px rgba(0,0,0,.12)');
    }
  }

  function stopTransition(el) {
    el.style.transition = 'none';
  }

  function paintProgress(s, force) {
    if (!els || dragging.pos) return;
    var dur = s.duration > 0 ? s.duration : 0;
    var playing = !!s.playing;
    var t = now();
    var expected = timing.playing ? timing.pos + (t - timing.at) / 1000 : timing.pos;
    var reset = force ||
      timing.dur !== dur ||
      timing.playing !== playing ||
      Math.abs(expected - s.position) > 0.75 ||
      !playing;
    // Anchor to the pushed position (a monotonic clock) rather than counting
    // ticks: background tabs throttle timers, and a counter would drift.
    timing = { pos: s.position, at: t, playing: playing, dur: dur };
    if (!reset) return;
    stopTransition(els.fill);
    els.fill.style.width = pct(s.position, dur) + '%';
    els.knob.style.left = pct(s.position, dur) + '%';
    if (playing && dur > 0) {
      // Let CSS interpolate to the end; the next push re-anchors it.
      void els.fill.offsetWidth;
      var left = Math.max(0.2, dur - s.position);
      els.fill.style.transition = 'width ' + left + 's linear';
      els.fill.style.width = '100%';
    }
  }

  function applyVolume(v) {
    if (els.vfill) els.vfill.style.width = Math.round(v * 100) + '%';
  }

  function render(s, force) {
    if (!doc || !els) return;
    state = s;
    if (s.theme) applyTheme(s.theme);
    if (doc.body) {
      doc.body.classList.toggle('empty', !!s.empty);
      doc.title = s.title || appName;
    }
    setText(els.title, s.empty ? '\u2014' : s.title);
    setText(els.artist, s.empty ? '' : (s.artist || ''));
    if (els.cover) {
      var src = s.cover || '';
      if (els.cover.getAttribute('data-src') !== src) {
        els.cover.setAttribute('data-src', src);
        els.cover.classList.toggle('none', !src);
        if (src) els.cover.src = src;
        else els.cover.removeAttribute('src');
      }
    }
    if (els.like) els.like.classList.toggle('on', !!s.liked);
    setIcon(els.likeIcon, s.liked ? ICONS.heartFull : ICONS.heart);
    setIcon(els.play, s.playing ? ICONS.pause : ICONS.play);
    setIcon(els.mute, s.muted || !(s.volume > 0) ? ICONS.mute : ICONS.volume);

    var lrc = s.lyrics || {};
    setLine(els.prev, lrc.prev);
    setLine(els.cur, lrc.cur);
    setLine(els.next, lrc.next);

    var disabled = !!s.empty;
    ['[data-c="prev"]', '[data-c="next"]', '[data-c="toggle"]', '[data-c="like"]']
      .forEach(function (sel) {
        var b = doc.querySelector(sel);
        if (b) b.disabled = disabled;
      });

    setText(els.tot, s.total || '0:00');
    setText(els.el, s.elapsed || '0:00');
    paintProgress(s, force);
    if (!dragging.vol) applyVolume(s.muted ? 0 : (s.volume || 0));
  }

  function setLine(el, line) {
    if (!el) return;
    var text = line && line.t ? line.t : '';
    var sub = line && line.s ? line.s : '';
    el.setAttribute('data-start', line && line.start >= 0 ? String(line.start) : '-1');
    if (!text) {
      el.setAttribute('hidden', '');
      el.textContent = '';
      return;
    }
    el.removeAttribute('hidden');
    el.classList.toggle('seek', line.start >= 0);
    if (el.firstChild && el.firstChild.nodeType === 3) {
      // Update the text node in place so the CSS transition doesn't restart.
      if (el.firstChild.nodeValue !== text) el.firstChild.nodeValue = text;
    } else {
      el.textContent = text;
    }
    var span = el.querySelector('.sub');
    if (sub) {
      if (!span) {
        span = el.ownerDocument.createElement('span');
        span.className = 'sub';
        el.appendChild(span);
      }
      if (span.textContent !== sub) span.textContent = sub;
    } else if (span) {
      span.remove();
    }
  }

  // ── open / close ──────────────────────────────────────────────────────

  // Chrome treats the requested size as a hint and sometimes opens the window
  // at the opener's size. Nudge it once right after mount so the compact
  // layout is what the user actually gets; a later manual resize is theirs.
  function fit(w) {
    try {
      if (Math.abs(w.innerWidth - WIDTH) > 40 || Math.abs(w.innerHeight - HEIGHT) > 40) {
        w.resizeTo(WIDTH, HEIGHT);
      }
    } catch (e) {}
  }

  function requestWindow() {
    var opts = { width: WIDTH, height: HEIGHT, disallowReturnToOpener: false, preferInitialWindowPlacement: false };
    try {
      return window.documentPictureInPicture.requestWindow(opts);
    } catch (e) {
      return Promise.reject(e);
    }
  }

  function openPopup() {
    var left = Math.max(0, (window.screenX || 0) + (window.outerWidth || 1200) - WIDTH - 40);
    var top = Math.max(0, (window.screenY || 0) + 80);
    var w = null;
    try {
      w = window.open('', 'ypmPip',
        'popup=yes,width=' + WIDTH + ',height=' + HEIGHT + ',left=' + left + ',top=' + top);
    } catch (e) {
      w = null;
    }
    if (!w) {
      post({ t: 'blocked' });
      return false;
    }
    try {
      w.document.open();
      w.document.write('<!doctype html><html><head></head><body></body></html>');
      w.document.close();
    } catch (e) {
      post({ t: 'blocked' });
      return false;
    }
    win = w;
    mount(w.document, { mode: 'window', base: baseUrl() });
    fit(w);
    watch();
    post({ t: 'opened', mode: 'window' });
    return true;
  }

  function open() {
    if (isOpen()) {
      try { (win || window).focus(); } catch (e) {}
      if (state) render(state, true);
      return;
    }
    var dpip = window.documentPictureInPicture;
    // Reuse a window the browser still has open (for example after the app
    // was reloaded): requestWindow would reject in that state.
    if (available() && dpip.window) {
      win = dpip.window;
      mount(win.document, { mode: 'pip', base: baseUrl() });
      fit(win);
      watch();
      post({ t: 'opened', mode: 'pip' });
      return;
    }
    if (!available()) {
      openPopup();
      return;
    }
    // Must stay inside the click's task: any await before requestWindow loses
    // the user activation the browser requires.
    requestWindow().then(function (w) {
      win = w;
      mount(w.document, { mode: 'pip', base: baseUrl() });
      fit(w);
      try {
        w.addEventListener('pagehide', teardown);
      } catch (e) {}
      watch();
      post({ t: 'opened', mode: 'pip' });
    }).catch(function (e) {
      var name = e && e.name ? e.name : '';
      // NotAllowedError: no user gesture (or the browser refused). InvalidState:
      // a window is already open. Anything else: try the popup before giving up.
      if (name === 'InvalidStateError' && window.documentPictureInPicture.window) {
        win = window.documentPictureInPicture.window;
        mount(win.document, { mode: 'pip', base: baseUrl() });
        fit(win);
        watch();
        post({ t: 'opened', mode: 'pip' });
        return;
      }
      console.warn('ypmPip: requestWindow failed', name || e);
      if (!openPopup()) post({ t: 'blocked' });
    });
  }

  function watch() {
    if (winPoll) clearInterval(winPoll);
    winPoll = setInterval(function () {
      if (!win || win.closed) teardown();
    }, 500);
    try {
      win.addEventListener('pagehide', teardown);
    } catch (e) {}
  }

  function teardown() {
    if (winPoll) {
      clearInterval(winPoll);
      winPoll = 0;
    }
    var w = win;
    var wasOpen = isOpen();
    win = null;
    doc = null;
    els = null;
    mode = '';
    themeCache = {};
    timing = { pos: 0, at: 0, playing: false, dur: 0 };
    if (w && !w.closed) {
      try { w.close(); } catch (e) {}
    }
    if (wasOpen) post({ t: 'closed' });
  }

  function close() {
    teardown();
  }

  function baseUrl() {
    try {
      return new URL('.', location.href).href;
    } catch (e) {
      return '/';
    }
  }

  // A local copy of the window, for checking the look without a real PiP
  // window (headless Chrome has none). Only reachable with ?pipPreview=1.
  function preview() {
    if (previewFrame) return;
    var f = document.createElement('iframe');
    f.setAttribute('title', 'mini player preview');
    f.style.cssText = 'position:fixed;right:24px;bottom:24px;width:' + WIDTH +
      'px;height:' + HEIGHT + 'px;border:0;z-index:2147483647;border-radius:14px;' +
      'box-shadow:0 24px 60px rgba(0,0,0,.45);background:#0b0b0d';
    previewFrame = f;
    // Firefox can replace an iframe's initial empty document after insertion.
    // Give it a real srcdoc navigation and mount only after that document loads.
    f.addEventListener('load', function () {
      if (previewFrame !== f) return;
      var target = f.contentDocument;
      if (!target) return;
      mount(target, { mode: 'preview', base: baseUrl() });
      if (state) render(state, true);
    }, { once: true });
    f.srcdoc = '<!doctype html><html><head></head><body></body></html>';
    document.body.appendChild(f);
    // The iframe never fires pagehide; closing it is a reload away.
  }

  var PREVIEW = /(?:^|[?&])pipPreview=1(?:&|$)/.test(location.search);

  function update(json) {
    var s = null;
    try {
      s = typeof json === 'string' ? JSON.parse(json) : json;
    } catch (e) {
      return;
    }
    if (!s) return;
    if (!doc) {
      if (!PREVIEW) return;
      // Keep the newest snapshot while the iframe's initial document loads.
      state = s;
      preview();
      if (!doc) return;
    }
    render(s, false);
  }

  window.ypmPip = {
    version: 1,
    available: available,
    isOpen: isOpen,
    open: open,
    close: close,
    update: update,
    preview: preview,
    setHandlers: function (fn) {
      handler = typeof fn === 'function' ? fn : null;
    },
  };

  // If the tab goes away the PiP window would be orphaned mid-playback.
  window.addEventListener('pagehide', function () {
    if (win) teardown();
  });
})();
