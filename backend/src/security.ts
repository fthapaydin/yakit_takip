import crypto from 'node:crypto';
import { promisify } from 'node:util';

const pbkdf2Async = promisify(crypto.pbkdf2);

/** OWASP 2023+ önerisi: PBKDF2-HMAC-SHA512 için en az 210.000 iterasyon. */
export const PBKDF2_ITERATIONS = 210_000;
const KEY_LENGTH = 64;
const DIGEST = 'sha512';
const RECOVERY_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export interface JwtPayload {
  sub: string;
  email: string;
  jti: string;
  /** Şifre değişiminde/sıfırlamada artırılır; eski jetonları geçersiz kılar. */
  ver: number;
  iat: number;
  exp: number;
}

/**
 * Event loop'u bloklamayan (libuv thread pool) asenkron PBKDF2 özetleme.
 */
export async function hashSecret(
  secret: string,
  customSalt?: string,
  iterations = PBKDF2_ITERATIONS,
): Promise<string> {
  const salt = customSalt ?? crypto.randomBytes(16).toString('base64url');
  const derived = (
    await pbkdf2Async(secret, salt, iterations, KEY_LENGTH, DIGEST)
  ).toString('base64url');
  return `${iterations}:${salt}:${derived}`;
}

export async function verifySecret(
  candidate: string,
  storedHash: string,
): Promise<boolean> {
  const parts = storedHash.split(':');
  if (parts.length !== 3) return false;
  const iterations = Number.parseInt(parts[0], 10);
  if (!Number.isFinite(iterations) || iterations <= 0 || iterations > 5_000_000) {
    return false;
  }
  const salt = parts[1];
  const expected = Buffer.from(parts[2], 'utf8');
  const actual = Buffer.from(
    (await pbkdf2Async(candidate, salt, iterations, KEY_LENGTH, DIGEST)).toString(
      'base64url',
    ),
    'utf8',
  );
  if (expected.length !== actual.length) return false;
  return crypto.timingSafeEqual(expected, actual);
}

/** Var olmayan hesaplarda da aynı süreyi harcamak için sahte özet (kullanıcı keşfini engeller). */
export const DUMMY_HASH = `${PBKDF2_ITERATIONS}:dummy-salt-for-timing:${'A'.repeat(86)}`;

export function generateRecoveryKey(): string {
  const groups: string[] = [];
  for (let g = 0; g < 3; g++) {
    let chunk = '';
    for (let i = 0; i < 4; i++) {
      const idx = crypto.randomInt(0, RECOVERY_ALPHABET.length);
      chunk += RECOVERY_ALPHABET[idx];
    }
    groups.push(chunk);
  }
  return groups.join('-');
}

export function normalizeRecoveryKey(raw: string): string {
  return raw.replace(/[-\s]/g, '').trim().toUpperCase();
}

export function signJwt(
  userId: string,
  email: string,
  secretKey: string,
  tokenVersion = 0,
  ttlSeconds = 60 * 60 * 12,
): { token: string; jti: string; exp: number } {
  const now = Math.floor(Date.now() / 1000);
  const jti = crypto.randomUUID();
  const exp = now + ttlSeconds;
  const header = Buffer.from(
    JSON.stringify({ alg: 'HS256', typ: 'JWT' }),
  ).toString('base64url');
  const payload: JwtPayload = {
    sub: userId,
    email,
    jti,
    ver: tokenVersion,
    iat: now,
    exp,
  };
  const payloadB64 = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = crypto
    .createHmac('sha256', secretKey)
    .update(`${header}.${payloadB64}`)
    .digest('base64url');
  return { token: `${header}.${payloadB64}.${signature}`, jti, exp };
}

export function verifyJwt(token: string, secretKey: string): JwtPayload | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [headerB64, payloadB64, signatureB64] = parts;
  try {
    const header = JSON.parse(Buffer.from(headerB64, 'base64url').toString('utf8')) as {
      alg?: string;
    };
    if (header.alg !== 'HS256') return null;
  } catch {
    return null;
  }
  const expectedSig = crypto
    .createHmac('sha256', secretKey)
    .update(`${headerB64}.${payloadB64}`)
    .digest('base64url');

  const a = Buffer.from(signatureB64, 'utf8');
  const b = Buffer.from(expectedSig, 'utf8');
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return null;
  }

  try {
    const decoded = JSON.parse(
      Buffer.from(payloadB64, 'base64url').toString('utf8'),
    ) as JwtPayload;
    const now = Math.floor(Date.now() / 1000);
    if (!decoded.exp || decoded.exp <= now || !decoded.sub || !decoded.jti) {
      return null;
    }
    return { ...decoded, ver: Number(decoded.ver ?? 0) };
  } catch {
    return null;
  }
}

export function validatePasswordPolicy(
  password: string,
  email?: string,
): string | null {
  if (typeof password !== 'string' || password.length < 8) {
    return 'Şifre en az 8 karakter olmalıdır.';
  }
  if (password.length > 64) {
    return 'Şifre en fazla 64 karakter olabilir.';
  }
  if (!/[A-ZÇĞİÖŞÜ]/.test(password)) {
    return 'Şifre en az 1 büyük harf içermelidir.';
  }
  if (!/[a-zçğıöşü]/.test(password)) {
    return 'Şifre en az 1 küçük harf içermelidir.';
  }
  if (!/[0-9]/.test(password)) {
    return 'Şifre en az 1 rakam içermelidir.';
  }
  if (!/[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\/~`+;]/.test(password)) {
    return 'Şifre en az 1 özel karakter içermelidir.';
  }
  const lower = password.toLowerCase();
  const banned = [
    '123456',
    '654321',
    'qwerty',
    'asdfgh',
    'password',
    'parola',
    '111111',
    '000000',
  ];
  if (banned.some((w) => lower.includes(w))) {
    return 'Şifre yaygın ve tahmin edilebilir bir kalıp içeremez.';
  }
  if (email && email.includes('@')) {
    const prefix = email.split('@')[0].trim().toLowerCase();
    if (prefix.length >= 3 && lower.includes(prefix)) {
      return 'Şifre e-posta adresinizi içeremez.';
    }
  }
  return null;
}
