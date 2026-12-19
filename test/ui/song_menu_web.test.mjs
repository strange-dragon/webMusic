import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {test} from 'node:test';

const code = readFileSync(new URL('../../web/song_menu.js', import.meta.url), 'utf8');

test('only the matching opted-in secondary press loses the native menu', () => {
  const handlers = new Map(), timers = [];
  const view = {tagName:'FLUTTER-VIEW', getAttribute: () => '0',
    getBoundingClientRect: () => ({left: 0, top: 0})};
  let onSong = false;
  const window = {webMusicHitSongMenu: (x,y,id) => onSong && x===75 && y===50 && id===0, addEventListener(name, callback, capture) {
    assert.equal(capture, true); handlers.set(name, callback);
  }};
  runInNewContext(code, {window, setTimeout: f => timers.push(f)});
  function dispatch(type, opts = {}) {
    let prevented = false;
    handlers.get(type)({clientX: 75, clientY: 50, pointerId: 7, button: 2,
      composedPath: () => [{tagName: 'CANVAS'},view], preventDefault: () => { prevented = true; }, ...opts});
    return prevented;
  }
  const down = (opts) => {onSong=true; dispatch('pointerdown',opts); onSong=false;};
  down(); assert.equal(dispatch('contextmenu'), true); // Firefox/Linux
  assert.equal(dispatch('contextmenu'), false);
  down(); dispatch('pointerup'); assert.equal(dispatch('contextmenu'), true); // after release
  down(); dispatch('pointerup'); timers.forEach(f => f());
  assert.equal(dispatch('contextmenu'), false);
  for (const opts of [{button:0}, {shiftKey:true}, {clientX:100},
    {composedPath: () => [{tagName:'INPUT'}]}, {composedPath: () => [{isContentEditable:true}]}]) {
    down(); assert.equal(dispatch('contextmenu',opts),false);
  }
  down(); dispatch('pointerdown'); assert.equal(dispatch('contextmenu'),false); // unclaimed blank area
  down(); dispatch('keydown'); assert.equal(dispatch('contextmenu'),false);
  down(); dispatch('pointercancel'); assert.equal(dispatch('contextmenu'),false);
});
