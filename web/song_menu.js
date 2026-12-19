// A Flutter canvas does not expose song rows as DOM elements. Remember only
// a secondary press hit-tested by Flutter, not an entire page or hover region.
(() => {
  let press;
  function clear() { press = null; }
  function editable(e) {
    return e.composedPath().some(n => n?.isContentEditable ||
      /^(INPUT|TEXTAREA|SELECT)$/.test(n?.tagName));
  }
  window.addEventListener('pointerdown', e => {
    clear();
    if (e.button !== 2 || e.shiftKey || editable(e)) return;
    const view = e.composedPath().find(n => n?.tagName === 'FLUTTER-VIEW');
    const id = view?.getAttribute('flt-view-id');
    if (id == null || !/^\d+$/.test(id)) return;
    const {left, top} = view.getBoundingClientRect();
    if (window.webMusicHitSongMenu?.(e.clientX-left, e.clientY-top, Number(id))) {
      press = {x: e.clientX, y: e.clientY, id: e.pointerId};
    }
  }, true);
  window.addEventListener('contextmenu', e => {
    const ok = !!press && e.button === 2 && !e.shiftKey && !editable(e) &&
      Math.abs(e.clientX - press.x) <= 4 && Math.abs(e.clientY - press.y) <= 4;
    clear();
    if (ok) e.preventDefault();
  }, true);
  // Windows can emit contextmenu after pointerup; allow that turn, never a
  // later interaction (including the native keyboard menu).
  window.addEventListener('pointerup', e => {
    if (!press || e.pointerId !== press.id) return;
    const ended = press;
    setTimeout(() => { if (press === ended) clear(); }, 200);
  }, true);
  for (const event of ['pointercancel', 'keydown', 'blur', 'pagehide']) {
    window.addEventListener(event, clear, true);
  }
})();
