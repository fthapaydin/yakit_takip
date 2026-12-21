import crypto from 'node:crypto';
import http from 'node:http';
import type { DatabaseSync } from 'node:sqlite';
import {
  generateRecoveryKey,
  hashSecret,
  normalizeRecoveryKey,
  signJwt,
  validatePasswordPolicy,
  verifyJwt,
  verifySecret,
} from './security.ts';

interface RateWindow {
  count: number;
  resetAt: number;
}

export interface ApiServerOptions {
  db: DatabaseSync;
  jwtSecret: string;
}

const EMAIL_RE = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;
const MAX_BODY_BYTES = 5 * 1024 * 1024; // 5 MB kadran görseli dahil üst sınır

export function createApiServer(options: ApiServerOptions): http.Server {
  const { db, jwtSecret } = options;
  const ipRateMap = new Map<string, RateWindow>();

  function setSecurityHeaders(res: http.ServerResponse): void {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'none'; frame-ancestors 'none'",
    );
    res.setHeader('Access-Control-Allow-Origin', process.env.ALLOWED_ORIGINS ?? '*');
    res.setHeader(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, DELETE, OPTIONS',
    );
    res.setHeader(
      'Access-Control-Allow-Headers',
      'Content-Type, Authorization',
    );
  }

  function sendJson(
    res: http.ServerResponse,
    status: number,
    payload: Record<string, unknown>,
  ): void {
    setSecurityHeaders(res);
    res.statusCode = status;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.end(JSON.stringify(payload));
  }

  function checkRateLimit(ip: string, maxRequests = 90, windowMs = 60_000): boolean {
    const now = Date.now();
    const current = ipRateMap.get(ip);
    if (!current || current.resetAt <= now) {
      ipRateMap.set(ip, { count: 1, resetAt: now + windowMs });
      return true;
    }
    current.count += 1;
    return current.count <= maxRequests;
  }

  async function readJsonBody(req: http.IncomingMessage): Promise<Record<string, unknown>> {
    return new Promise((resolve, reject) => {
      const chunks: Buffer[] = [];
      let total = 0;
      req.on('data', (chunk: Buffer) => {
        total += chunk.length;
        if (total > MAX_BODY_BYTES) {
          reject(new Error('İstek boyutu 5 MB sınırını aşıyor.'));
          req.destroy();
          return;
        }
        chunks.push(chunk);
      });
      req.on('end', () => {
        if (chunks.length === 0) {
          resolve({});
          return;
        }
        try {
          const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
          if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
            resolve(parsed as Record<string, unknown>);
          } else {
            reject(new Error('Geçersiz JSON gövdesi.'));
          }
        } catch {
          reject(new Error('Geçersiz JSON formatı.'));
        }
      });
      req.on('error', reject);
    });
  }

  function authenticate(req: http.IncomingMessage): {
    userId: string;
    email: string;
    jti: string;
    exp: number;
  } | null {
    const header = req.headers.authorization;
    if (!header || !header.startsWith('Bearer ')) return null;
    const token = header.slice('Bearer '.length).trim();
    const decoded = verifyJwt(token, jwtSecret);
    if (!decoded) return null;

    const revoked = db
      .prepare('SELECT jti FROM revoked_tokens WHERE jti = ?')
      .get(decoded.jti);
    if (revoked) return null;

    return {
      userId: decoded.sub,
      email: decoded.email,
      jti: decoded.jti,
      exp: decoded.exp,
    };
  }

  return http.createServer(async (req, res) => {
    setSecurityHeaders(res);
    if (req.method === 'OPTIONS') {
      res.statusCode = 204;
      res.end();
      return;
    }

    const ip = req.socket.remoteAddress ?? 'unknown';
    if (!checkRateLimit(ip)) {
      sendJson(res, 429, {
        error: 'Çok fazla istek gönderildi. Lütfen kısa bir süre bekleyiniz.',
      });
      return;
    }

    const parsedUrl = new URL(req.url ?? '/', 'http://localhost');
    const pathname = parsedUrl.pathname;
    const method = req.method ?? 'GET';

    try {
      if (method === 'GET' && pathname === '/api/v1/health') {
        sendJson(res, 200, { status: 'ok', service: 'yakit-takip-api' });
        return;
      }

      // İL / BÖLGE AKARYAKIT FİYATLARI PROXY UÇ NOKTASI (CollectAPI anahtarını istemciden gizler)
      if (method === 'GET' && pathname === '/api/v1/fuel-prices') {
        const city = (parsedUrl.searchParams.get('city') ?? 'istanbul')
          .trim()
          .toLowerCase();
        const collectApiKey = process.env.COLLECTAPI_KEY?.trim();

        if (collectApiKey) {
          try {
            const upstream = await fetch(
              `https://api.collectapi.com/gasPrice/turkeyDiesel?city=${encodeURIComponent(city)}`,
              {
                headers: {
                  'content-type': 'application/json',
                  authorization: `apikey ${collectApiKey}`,
                },
              },
            );
            if (upstream.ok) {
              const payload = (await upstream.json()) as Record<string, unknown>;
              sendJson(res, 200, {
                source: 'collectapi_live',
                city,
                upstream: payload,
              });
              return;
            }
          } catch {
            // Upstream erişilemezse yerel referans bültene düş
          }
        }

        sendJson(res, 200, {
          source: 'reference_bulletin',
          city,
          prices: [
            { brand: 'Türkiye Petrolleri', gasoline: 46.12, diesel: 46.48, lpg: 25.15 },
            { brand: 'Aytemiz', gasoline: 46.19, diesel: 46.54, lpg: 25.22 },
            { brand: 'Lukoil', gasoline: 46.24, diesel: 46.60, lpg: 25.28 },
            { brand: 'TotalEnergies', gasoline: 46.35, diesel: 46.72, lpg: 25.40 },
            { brand: 'Petrol Ofisi', gasoline: 46.42, diesel: 46.81, lpg: 25.49 },
            { brand: 'Opet', gasoline: 46.46, diesel: 46.86, lpg: 25.55 },
            { brand: 'Shell', gasoline: 46.52, diesel: 46.94, lpg: 25.64 },
          ],
        });
        return;
      }

      // 1. KAYIT OL
      if (method === 'POST' && pathname === '/api/v1/auth/register') {
        const body = await readJsonBody(req);
        const fullName = String(body.fullName ?? '').trim();
        const email = String(body.email ?? '').trim().toLowerCase();
        const password = String(body.password ?? '');

        if (fullName.length < 3 || fullName.length > 80) {
          sendJson(res, 400, { error: 'Ad Soyad 3 ile 80 karakter arasında olmalıdır.' });
          return;
        }
        if (!EMAIL_RE.test(email)) {
          sendJson(res, 400, { error: 'Geçerli bir e-posta adresi giriniz.' });
          return;
        }
        const pwErr = validatePasswordPolicy(password, email);
        if (pwErr) {
          sendJson(res, 400, { error: pwErr });
          return;
        }

        const existing = db
          .prepare('SELECT id FROM users WHERE email = ?')
          .get(email);
        if (existing) {
          sendJson(res, 409, { error: 'Bu e-posta adresi ile kayıtlı bir hesap zaten mevcut.' });
          return;
        }

        const id = crypto.randomUUID();
        const recoveryKey = generateRecoveryKey();
        const passwordHash = hashSecret(password);
        const recoveryHash = hashSecret(normalizeRecoveryKey(recoveryKey));
        const createdAt = new Date().toISOString();

        db.prepare(
          `INSERT INTO users (id, full_name, email, password_hash, recovery_hash, created_at)
           VALUES (?, ?, ?, ?, ?, ?)`,
        ).run(id, fullName, email, passwordHash, recoveryHash, createdAt);

        const signed = signJwt(id, email, jwtSecret);
        sendJson(res, 201, {
          user: { id, fullName, email, createdAt },
          token: signed.token,
          recoveryKey,
        });
        return;
      }

      // 2. GİRİŞ YAP
      if (method === 'POST' && pathname === '/api/v1/auth/login') {
        const body = await readJsonBody(req);
        const email = String(body.email ?? '').trim().toLowerCase();
        const password = String(body.password ?? '');

        const row = db
          .prepare('SELECT * FROM users WHERE email = ?')
          .get(email) as Record<string, unknown> | undefined;

        if (!row) {
          sendJson(res, 401, { error: 'E-posta adresi veya şifre hatalı.' });
          return;
        }

        const lockedUntil = row.locked_until ? String(row.locked_until) : null;
        if (lockedUntil && new Date(lockedUntil).getTime() > Date.now()) {
          sendJson(res, 423, {
            error: 'Ardışık hatalı deneme nedeniyle hesap geçici olarak kilitlendi. Lütfen birkaç dakika sonra tekrar deneyin.',
          });
          return;
        }

        const ok = verifySecret(password, String(row.password_hash));
        if (!ok) {
          const attempts = Number(row.failed_attempts ?? 0) + 1;
          const nextLock =
            attempts >= 5
              ? new Date(Date.now() + 3 * 60_000).toISOString()
              : null;
          db.prepare(
            'UPDATE users SET failed_attempts = ?, locked_until = ? WHERE id = ?',
          ).run(attempts, nextLock, String(row.id));
          sendJson(res, 401, { error: 'E-posta adresi veya şifre hatalı.' });
          return;
        }

        db.prepare(
          'UPDATE users SET failed_attempts = 0, locked_until = NULL WHERE id = ?',
        ).run(String(row.id));

        const signed = signJwt(String(row.id), String(row.email), jwtSecret);
        sendJson(res, 200, {
          user: {
            id: row.id,
            fullName: row.full_name,
            email: row.email,
            createdAt: row.created_at,
          },
          token: signed.token,
        });
        return;
      }

      // 3. ŞİFREMİ UNUTTUM (Kurtarma Anahtarı ile Güvenli Sıfırlama)
      if (method === 'POST' && pathname === '/api/v1/auth/forgot-password') {
        const body = await readJsonBody(req);
        const email = String(body.email ?? '').trim().toLowerCase();
        const recoveryKey = normalizeRecoveryKey(String(body.recoveryKey ?? ''));
        const newPassword = String(body.newPassword ?? '');

        const pwErr = validatePasswordPolicy(newPassword, email);
        if (pwErr) {
          sendJson(res, 400, { error: pwErr });
          return;
        }

        const row = db
          .prepare('SELECT * FROM users WHERE email = ?')
          .get(email) as Record<string, unknown> | undefined;

        if (!row || !verifySecret(recoveryKey, String(row.recovery_hash))) {
          sendJson(res, 401, {
            error: 'E-posta veya kurtarma anahtarı doğrulanamadı.',
          });
          return;
        }

        const nextPwHash = hashSecret(newPassword);
        db.prepare(
          'UPDATE users SET password_hash = ?, failed_attempts = 0, locked_until = NULL WHERE id = ?',
        ).run(nextPwHash, String(row.id));

        sendJson(res, 200, { message: 'Şifreniz başarıyla güncellendi.' });
        return;
      }

      // Bundan sonraki uç noktalar JWT doğrulaması gerektirir
      const auth = authenticate(req);
      if (!auth) {
        sendJson(res, 401, { error: 'Oturum geçersiz veya süresi dolmuş.' });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/auth/logout') {
        db.prepare(
          'INSERT OR IGNORE INTO revoked_tokens (jti, expires_at) VALUES (?, ?)',
        ).run(auth.jti, auth.exp);
        sendJson(res, 200, { message: 'Güvenli çıkış yapıldı.' });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/auth/change-password') {
        const body = await readJsonBody(req);
        const currentPassword = String(body.currentPassword ?? '');
        const newPassword = String(body.newPassword ?? '');

        const row = db
          .prepare('SELECT * FROM users WHERE id = ?')
          .get(auth.userId) as Record<string, unknown> | undefined;
        if (!row || !verifySecret(currentPassword, String(row.password_hash))) {
          sendJson(res, 401, { error: 'Mevcut şifreniz hatalı.' });
          return;
        }
        const pwErr = validatePasswordPolicy(newPassword, auth.email);
        if (pwErr) {
          sendJson(res, 400, { error: pwErr });
          return;
        }
        db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(
          hashSecret(newPassword),
          auth.userId,
        );
        sendJson(res, 200, { message: 'Şifreniz güncellendi.' });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/drivers') {
        const rows = db
          .prepare(
            'SELECT * FROM drivers WHERE owner_id = ? ORDER BY created_at ASC',
          )
          .all(auth.userId);
        sendJson(res, 200, { drivers: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/drivers') {
        const body = await readJsonBody(req);
        const fullName = String(body.fullName ?? '').trim();
        const phone = body.phone ? String(body.phone).trim() : null;
        const note = body.note ? String(body.note).trim() : null;

        if (fullName.length < 2 || fullName.length > 80) {
          sendJson(res, 400, { error: 'Şoför adı en az 2 karakter olmalıdır.' });
          return;
        }
        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        db.prepare(
          'INSERT INTO drivers (id, owner_id, full_name, phone, note, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        ).run(id, auth.userId, fullName, phone, note, createdAt);
        sendJson(res, 201, {
          driver: { id, ownerId: auth.userId, fullName, phone, note, createdAt },
        });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/drivers/')) {
        const driverId = pathname.slice('/api/v1/drivers/'.length);
        db.prepare('DELETE FROM drivers WHERE id = ? AND owner_id = ?').run(
          driverId,
          auth.userId,
        );
        sendJson(res, 200, { deleted: true });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/fuel-entries/')) {
        const entryId = pathname.slice('/api/v1/fuel-entries/'.length);
        db.prepare(
          'DELETE FROM fuel_entries WHERE id = ? AND owner_id = ?',
        ).run(entryId, auth.userId);
        sendJson(res, 200, { deleted: true });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/vehicles') {
        const rows = db
          .prepare(
            'SELECT * FROM vehicles WHERE owner_id = ? ORDER BY created_at ASC',
          )
          .all(auth.userId);
        sendJson(res, 200, { vehicles: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/vehicles') {
        const body = await readJsonBody(req);
        const name = String(body.name ?? '').trim();
        const plate = String(body.plate ?? '').trim().toUpperCase();
        const fuelType = String(body.fuelType ?? 'diesel');
        const initialKm = Number(body.initialKm ?? 0);
        const tankCapacity =
          body.tankCapacityLiters != null
            ? Number(body.tankCapacityLiters)
            : null;

        if (name.length < 2 || plate.length < 4) {
          sendJson(res, 400, { error: 'Araç adı ve plaka bilgisi zorunludur.' });
          return;
        }
        if (
          ![
            'diesel',
            'gasoline',
            'lpg',
            'lpg_gasoline',
            'hybrid',
            'electric',
          ].includes(fuelType)
        ) {
          sendJson(res, 400, { error: 'Geçersiz yakıt türü.' });
          return;
        }
        if (!Number.isInteger(initialKm) || initialKm < 0 || initialKm > 9_999_999) {
          sendJson(res, 400, { error: 'Başlangıç kilometresi 0 ile 9.999.999 arasında tam sayı olmalıdır.' });
          return;
        }

        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        db.prepare(
          `INSERT INTO vehicles (id, owner_id, name, plate, fuel_type, initial_km, tank_capacity_liters, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        ).run(id, auth.userId, name, plate, fuelType, initialKm, tankCapacity, createdAt);

        sendJson(res, 201, {
          vehicle: {
            id,
            ownerId: auth.userId,
            name,
            plate,
            fuelType,
            initialKm,
            tankCapacityLiters: tankCapacity,
            createdAt,
          },
        });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/fuel-entries') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const rows = vehicleId
          ? db
              .prepare(
                'SELECT * FROM fuel_entries WHERE owner_id = ? AND vehicle_id = ? ORDER BY recorded_at ASC',
              )
              .all(auth.userId, vehicleId)
          : db
              .prepare(
                'SELECT * FROM fuel_entries WHERE owner_id = ? ORDER BY recorded_at ASC',
              )
              .all(auth.userId);
        sendJson(res, 200, { entries: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/fuel-entries') {
        const body = await readJsonBody(req);
        const vehicleId = String(body.vehicleId ?? '');
        const driverId = body.driverId ? String(body.driverId) : null;
        const odometerKm = Number(body.odometerKm);
        const liters = Number(body.liters);
        const pricePerLiter = Number(body.pricePerLiter);
        const totalCost = Number(body.totalCost);
        const isFullTank = body.isFullTank !== false ? 1 : 0;
        const fuelSubType = body.fuelSubType ? String(body.fuelSubType) : null;
        const stationName = body.stationName ? String(body.stationName).trim() : null;
        const notes = body.notes ? String(body.notes).trim() : null;
        const odometerImageBase64 = body.odometerImageBase64
          ? String(body.odometerImageBase64)
          : null;
        const recordedAt = body.recordedAt
          ? new Date(String(body.recordedAt)).toISOString()
          : new Date().toISOString();

        const vehicle = db
          .prepare('SELECT id FROM vehicles WHERE id = ? AND owner_id = ?')
          .get(vehicleId, auth.userId);
        if (!vehicle) {
          sendJson(res, 404, { error: 'Araç bulunamadı.' });
          return;
        }

        if (!Number.isInteger(odometerKm) || odometerKm < 0 || odometerKm > 9_999_999) {
          sendJson(res, 400, { error: 'Kilometre 0 ile 9.999.999 arasında tam sayı olmalıdır.' });
          return;
        }
        if (!Number.isFinite(liters) || liters < 0.5 || liters > 1500) {
          sendJson(res, 400, { error: 'Yakıt miktarı 0,50 L ile 1.500,00 L arasında olmalıdır.' });
          return;
        }
        if (!Number.isFinite(pricePerLiter) || pricePerLiter < 1 || pricePerLiter > 500) {
          sendJson(res, 400, { error: 'Birim fiyat 1,00 ₺ ile 500,00 ₺ arasında olmalıdır.' });
          return;
        }
        if (!Number.isFinite(totalCost) || totalCost < 1 || totalCost > 10_000_000) {
          sendJson(res, 400, { error: 'Toplam tutar 1,00 ₺ ile 10.000.000,00 ₺ arasında olmalıdır.' });
          return;
        }

        // Kronolojik kilometre kontrolü (Sunucu tarafı zorunlu doğrulama)
        const prevRow = db
          .prepare(
            `SELECT odometer_km FROM fuel_entries
             WHERE vehicle_id = ? AND owner_id = ? AND recorded_at <= ?
             ORDER BY recorded_at DESC, odometer_km DESC LIMIT 1`,
          )
          .get(vehicleId, auth.userId, recordedAt) as
          | { odometer_km: number }
          | undefined;

        if (prevRow && odometerKm <= Number(prevRow.odometer_km)) {
          sendJson(res, 400, {
            error: `Girilen kilometre (${odometerKm}), önceki kayıttan (${prevRow.odometer_km}) büyük olmalıdır.`,
          });
          return;
        }

        const nextRow = db
          .prepare(
            `SELECT odometer_km FROM fuel_entries
             WHERE vehicle_id = ? AND owner_id = ? AND recorded_at > ?
             ORDER BY recorded_at ASC, odometer_km ASC LIMIT 1`,
          )
          .get(vehicleId, auth.userId, recordedAt) as
          | { odometer_km: number }
          | undefined;

        if (nextRow && odometerKm >= Number(nextRow.odometer_km)) {
          sendJson(res, 400, {
            error: `Girilen kilometre (${odometerKm}), sonraki tarihli kayıttan (${nextRow.odometer_km}) küçük olmalıdır.`,
          });
          return;
        }

        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        db.prepare(
          `INSERT INTO fuel_entries (
            id, vehicle_id, owner_id, driver_id, odometer_km, liters,
            price_per_liter, total_cost, is_full_tank, fuel_sub_type,
            station_name, notes, odometer_image_base64, recorded_at, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        ).run(
          id,
          vehicleId,
          auth.userId,
          driverId,
          odometerKm,
          liters,
          pricePerLiter,
          totalCost,
          isFullTank,
          fuelSubType,
          stationName,
          notes,
          odometerImageBase64,
          recordedAt,
          createdAt,
        );

        sendJson(res, 201, { id, recordedAt });
        return;
      }

      if (method === 'PUT' && pathname.startsWith('/api/v1/fuel-entries/')) {
        const entryId = pathname.slice('/api/v1/fuel-entries/'.length);
        const body = await readJsonBody(req);
        const existing = db
          .prepare(
            'SELECT id, vehicle_id FROM fuel_entries WHERE id = ? AND owner_id = ?',
          )
          .get(entryId, auth.userId) as
          | { id: string; vehicle_id: string }
          | undefined;
        if (!existing) {
          sendJson(res, 404, { error: 'Yakıt kaydı bulunamadı.' });
          return;
        }

        const odometerKm = Number(body.odometerKm);
        const liters = Number(body.liters);
        const pricePerLiter = Number(body.pricePerLiter);
        const totalCost = Number(body.totalCost);
        const isFullTank = body.isFullTank !== false ? 1 : 0;
        const fuelSubType = body.fuelSubType ? String(body.fuelSubType) : null;
        const driverId = body.driverId ? String(body.driverId) : null;
        const stationName = body.stationName
          ? String(body.stationName).trim()
          : null;
        const notes = body.notes ? String(body.notes).trim() : null;
        const recordedAt = body.recordedAt
          ? new Date(String(body.recordedAt)).toISOString()
          : new Date().toISOString();

        const prevRow = db
          .prepare(
            `SELECT odometer_km FROM fuel_entries
             WHERE vehicle_id = ? AND owner_id = ? AND id != ? AND recorded_at <= ?
             ORDER BY recorded_at DESC, odometer_km DESC LIMIT 1`,
          )
          .get(existing.vehicle_id, auth.userId, entryId, recordedAt) as
          | { odometer_km: number }
          | undefined;
        if (prevRow && odometerKm <= Number(prevRow.odometer_km)) {
          sendJson(res, 400, {
            error: `Girilen kilometre (${odometerKm}), önceki kayıttan (${prevRow.odometer_km}) büyük olmalıdır.`,
          });
          return;
        }

        const nextRow = db
          .prepare(
            `SELECT odometer_km FROM fuel_entries
             WHERE vehicle_id = ? AND owner_id = ? AND id != ? AND recorded_at > ?
             ORDER BY recorded_at ASC, odometer_km ASC LIMIT 1`,
          )
          .get(existing.vehicle_id, auth.userId, entryId, recordedAt) as
          | { odometer_km: number }
          | undefined;
        if (nextRow && odometerKm >= Number(nextRow.odometer_km)) {
          sendJson(res, 400, {
            error: `Girilen kilometre (${odometerKm}), sonraki kayıttan (${nextRow.odometer_km}) küçük olmalıdır.`,
          });
          return;
        }

        db.prepare(
          `UPDATE fuel_entries
           SET driver_id = ?, odometer_km = ?, liters = ?, price_per_liter = ?,
               total_cost = ?, is_full_tank = ?, fuel_sub_type = ?,
               station_name = ?, notes = ?, recorded_at = ?
           WHERE id = ? AND owner_id = ?`,
        ).run(
          driverId,
          odometerKm,
          liters,
          pricePerLiter,
          totalCost,
          isFullTank,
          fuelSubType,
          stationName,
          notes,
          recordedAt,
          entryId,
          auth.userId,
        );
        sendJson(res, 200, { updated: true });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/expenses') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const rows = vehicleId
          ? db
              .prepare(
                'SELECT * FROM vehicle_expenses WHERE owner_id = ? AND vehicle_id = ? ORDER BY recorded_at DESC',
              )
              .all(auth.userId, vehicleId)
          : db
              .prepare(
                'SELECT * FROM vehicle_expenses WHERE owner_id = ? ORDER BY recorded_at DESC',
              )
              .all(auth.userId);
        sendJson(res, 200, { expenses: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/expenses') {
        const body = await readJsonBody(req);
        const vehicleId = String(body.vehicleId ?? '');
        const category = String(body.category ?? 'other');
        const title = String(body.title ?? '').trim();
        const amount = Number(body.amount);
        const odometerKm =
          body.odometerKm != null ? Number(body.odometerKm) : null;
        const notes = body.notes ? String(body.notes).trim() : null;
        const recordedAt = body.recordedAt
          ? new Date(String(body.recordedAt)).toISOString()
          : new Date().toISOString();

        if (!title || !Number.isFinite(amount) || amount < 1) {
          sendJson(res, 400, { error: 'Masraf başlığı ve geçerli tutar zorunludur.' });
          return;
        }
        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        db.prepare(
          `INSERT INTO vehicle_expenses
           (id, vehicle_id, owner_id, category, title, amount, odometer_km, notes, recorded_at, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        ).run(
          id,
          vehicleId,
          auth.userId,
          category,
          title,
          amount,
          odometerKm,
          notes,
          recordedAt,
          createdAt,
        );
        sendJson(res, 201, { id });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/expenses/')) {
        const expId = pathname.slice('/api/v1/expenses/'.length);
        db.prepare(
          'DELETE FROM vehicle_expenses WHERE id = ? AND owner_id = ?',
        ).run(expId, auth.userId);
        sendJson(res, 200, { deleted: true });
        return;
      }

      if (method === 'GET' && pathname === '/api/v1/reminders') {
        const vehicleId = parsedUrl.searchParams.get('vehicleId');
        const rows = vehicleId
          ? db
              .prepare(
                'SELECT * FROM service_reminders WHERE owner_id = ? AND vehicle_id = ? ORDER BY is_completed ASC, created_at DESC',
              )
              .all(auth.userId, vehicleId)
          : db
              .prepare(
                'SELECT * FROM service_reminders WHERE owner_id = ? ORDER BY is_completed ASC, created_at DESC',
              )
              .all(auth.userId);
        sendJson(res, 200, { reminders: rows });
        return;
      }

      if (method === 'POST' && pathname === '/api/v1/reminders') {
        const body = await readJsonBody(req);
        const vehicleId = String(body.vehicleId ?? '');
        const type = String(body.type ?? 'custom');
        const title = String(body.title ?? '').trim();
        const targetKm = body.targetKm != null ? Number(body.targetKm) : null;
        const targetDate = body.targetDate
          ? new Date(String(body.targetDate)).toISOString()
          : null;
        const intervalKm =
          body.intervalKm != null ? Number(body.intervalKm) : null;
        const intervalMonths =
          body.intervalMonths != null ? Number(body.intervalMonths) : null;
        const notes = body.notes ? String(body.notes).trim() : null;

        if (!title || (targetKm == null && targetDate == null)) {
          sendJson(res, 400, {
            error: 'Hatırlatıcı başlığı ve hedef KM veya tarih zorunludur.',
          });
          return;
        }
        const id = crypto.randomUUID();
        const createdAt = new Date().toISOString();
        db.prepare(
          `INSERT INTO service_reminders
           (id, vehicle_id, owner_id, type, title, target_km, target_date, interval_km, interval_months, is_completed, notes, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)`,
        ).run(
          id,
          vehicleId,
          auth.userId,
          type,
          title,
          targetKm,
          targetDate,
          intervalKm,
          intervalMonths,
          notes,
          createdAt,
        );
        sendJson(res, 201, { id });
        return;
      }

      if (method === 'DELETE' && pathname.startsWith('/api/v1/reminders/')) {
        const remId = pathname.slice('/api/v1/reminders/'.length);
        db.prepare(
          'DELETE FROM service_reminders WHERE id = ? AND owner_id = ?',
        ).run(remId, auth.userId);
        sendJson(res, 200, { deleted: true });
        return;
      }

      sendJson(res, 404, { error: 'Uç nokta bulunamadı.' });
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Sunucu hatası oluştu.';
      sendJson(res, 400, { error: msg });
    }
  });
}
