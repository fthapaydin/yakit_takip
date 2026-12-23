/** Kadran görseli için kabul edilen en büyük kenar (uygulama 1280 px gönderir). */
const MAX_DIMENSION = 4096;

/**
 * Base64 metnini çözüp gerçekten bir JPEG olduğunu doğrular: başlangıç/bitiş
 * işaretleri ve çerçeve başlığındaki ölçüler okunur. Geçersizse null döner.
 * Konum ve cihaz bilgisi taşıyan bölümler (EXIF, XMP, yorum) sonuçta yer almaz.
 */
export function decodeJpeg(base64: string): Buffer | null {
  if (base64.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(base64)) return null;
  const buf = Buffer.from(base64, 'base64');
  if (buf.length < 125 || buf.readUInt16BE(0) !== 0xffd8) return null;
  if (buf.readUInt16BE(buf.length - 2) !== 0xffd9) return null;

  const parts: Buffer[] = [buf.subarray(0, 2)];
  let sized = false;
  let pos = 2;
  while (pos + 9 <= buf.length) {
    if (buf[pos] !== 0xff) return null;
    const marker = buf[pos + 1];
    if (marker === 0xff) {
      pos += 1; // dolgu baytı
      continue;
    }
    if (marker === 0xda) return sized ? Buffer.concat([...parts, buf.subarray(pos)]) : null; // görüntü verisi
    if (marker === 0xd9) return null;
    const length = buf.readUInt16BE(pos + 2);
    if (length < 2) return null;
    // SOF0-SOF15 (DHT C4, JPG C8 ve DAC CC hariç)
    const isFrame =
      marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
    if (isFrame) {
      const height = buf.readUInt16BE(pos + 5);
      const width = buf.readUInt16BE(pos + 7);
      if (width === 0 || height === 0 || width > MAX_DIMENSION || height > MAX_DIMENSION) return null;
      sized = true;
    }
    // APP0 (JFIF) ve APP14 (renk) dışındaki uygulama bölümleri ve yorum atılır
    const extra = (marker >= 0xe1 && marker <= 0xef && marker !== 0xee) || marker === 0xfe;
    if (!extra) parts.push(buf.subarray(pos, pos + 2 + length));
    pos += 2 + length;
  }
  return null;
}
