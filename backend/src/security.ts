import crypto from 'node:crypto';

const PBKDF2_ITERATIONS = 120_000;
const KEY_LENGTH = 64;
const DIGEST = 'sha512';
const RECOVERY_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export interface JwtPayload {
  sub: string;
  email: string;
  jti: string;
  iat: number;
  exp: number;
}

export function hashSecret(secret: string, customSalt?: string): string {
  const salt = customSalt ?? crypto.randomBytes(16).toString('base64url');
  const derived = crypto
    .pbkdf2Sync(secret, salt, PBKDF2_ITERATIONS, KEY_LENGTH, DIGEST)
    .toString('base64url');
  return `${PBKDF2_ITERATIONS}:${salt}:${derived}`;
}

export function verifySecret(candidate: string, storedHash: string): boolean {
  const parts = storedHash.split(':');
  if (parts.length !== 3) return false;
  const iterations = Number.parseInt(parts[0], 10);
  if (!Number.isFinite(iterations) || iterations <= 0) return false;
  const salt = parts[1];
  const expected = Buffer.from(parts[2], 'utf8');
  const actualString = crypto
    .pbkdf2Sync(candidate, salt, iterations, KEY_LENGTH, DIGEST)
    .toString('base64url');
  const actual = Buffer.from(actualString, 'utf8');
  if (expected.length !== actual.length) return false;
  return crypto.timingSafeEqual(expected, actual);
}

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
  ttlSeconds = 60 * 60 * 12,
): { token: string; jti: string; exp: number } {
  const now = Math.floor(Date.now() / 1000);
  const jti = crypto.randomUUID();
  const exp = now + ttlSeconds;
  const header = Buffer.from(
    JSON.stringify({ alg: 'HS256', typ: 'JWT' }),
  ).toString('base64url');
  const payload: JwtPayload = { sub: userId, email, jti, iat: now, exp };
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
    return decoded;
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
