/* Uygulamadan önce, en eski tarayıcının da okuyacağı yazımla (ES5) çalışır: eksik işlevleri tamamlar, sayfa açılamazsa nedenini gösterir. */
(function () {
  function add(target, name, value) {
    if (target && !target[name]) Object.defineProperty(target, name, { value: value, writable: true, configurable: true });
  }
  function at(i) { i = Math.trunc(i) || 0; return this[i < 0 ? this.length + i : i]; }
  add(Array.prototype, 'at', at);
  add(String.prototype, 'at', at);
  add(Object.getPrototypeOf(Uint8Array.prototype), 'at', at);
  add(Array.prototype, 'findLastIndex', function (test) {
    for (var i = this.length - 1; i >= 0; i--) if (test(this[i], i, this)) return i;
    return -1;
  });
  add(Array.prototype, 'findLast', function (test) { return this[this.findLastIndex(test)]; });
  add(Array.prototype, 'toSorted', function (order) { return this.slice().sort(order); });
  add(Map, 'groupBy', function (list, key) {
    var groups = new Map();
    list.forEach(function (item, i) {
      var k = key(item, i);
      if (groups.has(k)) groups.get(k).push(item); else groups.set(k, [item]);
    });
    return groups;
  });
  add(window, 'structuredClone', function (value) { return value === undefined ? value : JSON.parse(JSON.stringify(value)); });
  if (window.AbortController) add(window.AbortSignal, 'timeout', function (ms) {
    var c = new AbortController();
    setTimeout(function () { c.abort(); }, ms);
    return c.signal;
  });
  if (window.crypto) add(crypto, 'randomUUID', function () {
    var b = crypto.getRandomValues(new Uint8Array(16)), s = '';
    b[6] = (b[6] & 15) | 64; b[8] = (b[8] & 63) | 128;
    for (var i = 0; i < 16; i++) s += (i === 4 || i === 6 || i === 8 || i === 10 ? '-' : '') + (b[i] + 256).toString(16).slice(1);
    return s;
  });

  var reason = '';
  /** Uygulama hiç çizilmediyse (veya çöküp boş kaldıysa) boş sayfa yerine nedeni yazar. */
  function explain() {
    var root = document.getElementById('root');
    if (!root || (root.firstElementChild && !document.getElementById('boot'))) return;
    var tr = !/^en/i.test(navigator.language || '');
    var box = document.createElement('div');
    box.id = 'boot';
    box.className = 'failed';
    function line(tag, text) { var e = document.createElement(tag); e.textContent = text; box.appendChild(e); return e; }
    line('b', tr ? 'Sayfa açılamadı' : 'The page could not open');
    line('p', tr ? 'Tarayıcınızı güncelleyip yeniden deneyin. Yine açılmazsa bu ekranın görüntüsünü bize gönderin.' : 'Update your browser and try again. If it still fails, send us a screenshot of this screen.');
    line('button', tr ? 'Yeniden dene' : 'Try again').onclick = function () { location.reload(); };
    line('small', (reason || 'zaman aşımı / timeout') + ' | ' + navigator.userAgent);
    root.textContent = '';
    root.appendChild(box);
  }
  function failed(text) { if (!reason) reason = String(text).slice(0, 300); setTimeout(explain, 600); }
  addEventListener('error', function (e) {
    var file = e.target && e.target !== window && e.target.tagName === 'SCRIPT' && e.target.src;
    if (file) failed('inmedi / not loaded: ' + file.split('/').pop());
    else if (e.message) failed(e.message);
  }, true);
  addEventListener('unhandledrejection', function (e) { failed((e.reason && e.reason.message) || e.reason); });
  addEventListener('load', function () { setTimeout(explain, 8000); });
})();
