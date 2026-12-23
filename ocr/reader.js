// Fişi kullanıcının tarayıcısında okur; görüntü hiçbir yere gönderilmez.
(function () {
  'use strict';
  const base = new URL('ocr/', document.baseURI).href;
  const MAX_SIDE = 1600;
  const TIME_LIMIT = 20000;
  const QUARTER = Math.PI / 2;
  // Bu kadar satır güvenle okunduysa başka deneme yapılmaz
  const SURE = 60;
  const WORD = /\p{L}{4,}|\d{3,}/u;
  const ENOUGH = 4;
  let worker = null;

  function loadLibrary() {
    return new Promise((resolve, reject) => {
      if (window.Tesseract) return resolve();
      const s = document.createElement('script');
      s.src = base + 'tesseract.min.js';
      s.onload = () => resolve();
      s.onerror = () => { s.remove(); reject(new Error('ocr')); };
      document.head.append(s);
    });
  }

  // İlk fişte bir kez yüklenir, sonrakiler aynı okuyucuyu kullanır
  function reader() {
    worker ??= (async () => {
      await loadLibrary();
      return window.Tesseract.createWorker(['tur', 'eng'], 1, {
        workerPath: base + 'worker.min.js',
        corePath: base + 'core.wasm.js',
        langPath: base.slice(0, -1),
        workerBlobURL: false,
        cacheMethod: 'none',
      });
    })().catch((e) => { worker = null; throw e; });
    return worker;
  }

  // Fotoğrafı düzeltir (EXIF yönü) ve küçültür. Yeni görüntüde EXIF kalmaz.
  async function normalize(bytes) {
    const bitmap = await createImageBitmap(new Blob([bytes]), { imageOrientation: 'from-image' });
    const canvas = shrink(bitmap, MAX_SIDE);
    bitmap.close();
    return canvas;
  }

  function shrink(source, side) {
    const scale = Math.min(1, side / Math.max(source.width, source.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(source.width * scale));
    canvas.height = Math.max(1, Math.round(source.height * scale));
    const g = canvas.getContext('2d');
    g.fillStyle = '#fff';
    g.fillRect(0, 0, canvas.width, canvas.height);
    g.imageSmoothingQuality = 'high';
    g.drawImage(source, 0, 0, canvas.width, canvas.height);
    return canvas;
  }

  function rotate(source, angle) {
    const canvas = document.createElement('canvas');
    const cos = Math.abs(Math.cos(angle));
    const sin = Math.abs(Math.sin(angle));
    canvas.width = Math.round(source.width * cos + source.height * sin);
    canvas.height = Math.round(source.width * sin + source.height * cos);
    const g = canvas.getContext('2d');
    g.fillStyle = '#777';
    g.fillRect(0, 0, canvas.width, canvas.height);
    g.imageSmoothingQuality = 'high';
    g.translate(canvas.width / 2, canvas.height / 2);
    g.rotate(angle);
    g.drawImage(source, -source.width / 2, -source.height / 2);
    return canvas;
  }

  // Yazı yan duruyor olabilir mi? Satır araları, yazıya dik yönde düzenli bir
  // açık-koyu değişimi bırakır. Çok eğik fişte de evet diyebilir.
  function maybeSideways(source) {
    const small = shrink(source, 500);
    const { width: w, height: h } = small;
    const paper = paperOf(small, 24);
    const d = small.getContext('2d').getImageData(0, 0, w, h).data;
    const left = Math.floor(w / 5);
    const top = Math.floor(h / 5);
    const rows = new Array(h - 2 * top).fill(0);
    const cols = new Array(w - 2 * left).fill(0);
    for (let y = 0; y < rows.length; y++) {
      for (let x = 0; x < cols.length; x++) {
        const i = ((y + top) * w + x + left) * 4 + 1;
        const ink = Math.min(0.5, Math.max(0, 1 - d[i] / (paper[i] + 1)));
        rows[y] += ink / cols.length;
        cols[x] += ink / rows.length;
      }
    }
    return ripple(rows) < ripple(cols) * 0.95;
  }

  function ripple(values) {
    let sum = 0;
    let n = 0;
    for (let i = 7; i + 7 < values.length; i++) {
      let mean = 0;
      for (let k = -7; k <= 7; k++) mean += values[i + k] / 15;
      sum += (values[i] - mean) ** 2;
      n++;
    }
    return n ? Math.sqrt(sum / n) : 0;
  }

  // Her noktanın çevresindeki kağıt rengi
  function paperOf(source, cell) {
    const { width, height } = source;
    const small = document.createElement('canvas');
    small.width = Math.max(1, Math.round(width / cell));
    small.height = Math.max(1, Math.round(height / cell));
    small.getContext('2d').drawImage(source, 0, 0, small.width, small.height);
    const paper = document.createElement('canvas');
    paper.width = width;
    paper.height = height;
    const g = paper.getContext('2d');
    g.imageSmoothingQuality = 'high';
    g.drawImage(small, 0, 0, width, height);
    return g.getImageData(0, 0, width, height).data;
  }

  // Silik yazıyı koyulaştırır: her nokta çevresindeki kağıt rengine oranlanır.
  function darken(source) {
    const { width, height } = source;
    const back = paperOf(source, 24);
    const image = source.getContext('2d').getImageData(0, 0, width, height);
    const d = image.data;
    for (let i = 0; i < d.length; i += 4) {
      const ink = d[i] + d[i + 1] + d[i + 2];
      const base = back[i] + back[i + 1] + back[i + 2] || 1;
      const v = Math.max(0, Math.min(255, ((ink / base - 0.75) / 0.23) * 255));
      d[i] = d[i + 1] = d[i + 2] = v;
    }
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    canvas.getContext('2d').putImageData(image, 0, 0);
    return canvas;
  }

  // Okuyucu yazısız, benekli bir görüntüde dakikalarca takılabilir
  async function recognize(canvas, deadline) {
    const w = await reader();
    let timer;
    const timeout = new Promise((resolve) => {
      timer = setTimeout(() => resolve(null), Math.max(0, deadline() - performance.now()));
    });
    const result = await Promise.race([
      w.recognize(canvas, {}, { text: false, blocks: true }),
      timeout,
    ]);
    clearTimeout(timer);
    if (result) return toLines(result.data);
    worker = null;
    w.terminate();
    return null;
  }

  function toLines(data) {
    const lines = [];
    let sure = 0;
    for (const block of data.blocks ?? []) {
      for (const paragraph of block.paragraphs) {
        for (const line of paragraph.lines) {
          const text = line.text.trim();
          if (!text) continue;
          if (line.confidence >= SURE && WORD.test(text)) sure++;
          lines.push({
            text,
            box: [line.bbox.x0, line.bbox.y0, line.bbox.x1, line.bbox.y1],
            baseline: [line.baseline.x0, line.baseline.y0, line.baseline.x1, line.baseline.y1],
          });
        }
      }
    }
    return { lines, sure };
  }

  function angleOf({ baseline: [x0, y0, x1, y1] }) {
    return Math.atan2(y1 - y0, x1 - x0);
  }

  function median(values) {
    return values.sort((a, b) => a - b)[values.length >> 1] ?? 0;
  }

  window.kontakReadPhoto = async function (bytes) {
    const upright = await normalize(bytes);
    let best = { canvas: upright, lines: [], sure: 0 };
    let end = null;
    // Süre, okuyucu yüklendikten sonra başlar
    const deadline = () => (end ??= performance.now() + TIME_LIMIT);
    const plain = () => [upright, upright];
    const dark = () => [upright, darken(upright)];
    const turned = (angle) => () => { const c = rotate(upright, angle); return [c, c]; };
    let attempts = [plain, dark, turned(QUARTER), turned(-QUARTER)];
    if (maybeSideways(upright)) {
      // Doğru yön küçük kopyalarda aranır; ters yönde okumak çok yavaştır
      const small = shrink(upright, 700);
      let most = 0;
      for (const angle of [0, QUARTER, -QUARTER]) {
        const found = await recognize(angle ? rotate(small, angle) : small, deadline);
        if (!found) break;
        if (found.sure > most) {
          most = found.sure;
          attempts = angle ? [turned(angle)] : [plain, dark];
        }
        if (most >= ENOUGH) break;
      }
    }
    for (const attempt of attempts) {
      const [photo, input] = attempt();
      const found = await recognize(input, deadline);
      if (!found) break;
      if (found.sure > best.sure || best.lines.length === 0) best = { canvas: photo, ...found };
      if (best.sure >= ENOUGH) break;
    }
    // Eğik fişte rakamlar karışıyor (46,90 → 46,99); düzeltip yeniden okunur
    const slant = median(best.lines.filter((l) => l.text.length >= 8).map(angleOf));
    if (Math.abs(slant) > 0.025 && Math.abs(slant) < 0.5) {
      const straight = rotate(best.canvas, -slant);
      const found = await recognize(straight, deadline);
      if (found && found.sure >= best.sure) best = { canvas: straight, ...found };
    }
    const { canvas } = best;
    const blob = await new Promise((resolve, reject) =>
      canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('jpeg'))), 'image/jpeg', 0.9));
    return {
      jpeg: new Uint8Array(await blob.arrayBuffer()),
      width: canvas.width,
      height: canvas.height,
      lines: JSON.stringify(best.lines),
    };
  };
})();
