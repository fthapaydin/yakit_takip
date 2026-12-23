import { randomUUID } from 'node:crypto';
import { hashSecret } from '../../backend/src/security.ts';

// Elle ve tarayıcıyla deneme için örnek hesap. Yalnızca bellekteki deneme sunucusunda ve deneme yayınında kullanılır.
export const SAMPLE = { fullName: 'Örnek Kullanıcı', email: 'ornek@kontak.test', password: '123456' };

const DAY = 86_400_000;
const STATIONS = [['Opet Çevre Yolu', 0], ['Shell Merkez', 0.9], ['Petrol Ofisi Sanayi', -0.4], ['BP Sahil', 0.5]];

/** Her çalıştırmada aynı kayıtlar oluşur; tarihler bugünden geriye gider. */
export async function seedSample(base, db) {
  const post = async (path, body, method = 'POST') => {
    const res = await fetch(`${base}/api/v1${path}`, { method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) }, body: JSON.stringify(body) });
    const data = await res.json();
    if (!res.ok) throw new Error(`${path}: ${data.error}`);
    return data;
  };
  let token;
  token = (await post('/auth/register', { ...SAMPLE, password: `Aa1!${randomUUID()}` })).token;
  // Kayıt kuralları bu kadar kısa şifreyi kabul etmez; söylemesi kolay olsun diye yalnızca örnek hesaba yazılır
  db.prepare('UPDATE users SET password_hash = ? WHERE email = ?').run(await hashSecret(SAMPLE.password), SAMPLE.email);
  const now = Date.now();
  const at = (daysAgo, hour = 9) => { const d = new Date(now - daysAgo * DAY); d.setHours(hour, 20, 0, 0); return new Date(Math.min(d.getTime(), now - 60_000)).toISOString(); };
  const ayse = (await post('/drivers', { fullName: 'Ayşe Demir', phone: '0532 000 00 01', note: 'Hafta içi' }));
  const mert = (await post('/drivers', { fullName: 'Mert Kaya', phone: '0532 000 00 02' }));
  const driverIds = [null, ayse.driver?.id ?? ayse.id, mert.driver?.id ?? mert.id];

  const vehicle = async (body, plan) => {
    const id = (await post('/vehicles', body)).vehicle.id;
    let km = body.initialKm;
    for (let i = 0; i < plan.fills; i++) {
      const daysAgo = Math.round((plan.fills - 1 - i) * plan.every) + 1;
      const step = plan.step + ((i * 37) % 9 - 4) * 14;
      km += i ? step : 40;
      const [station, extra] = STATIONS[(i * 3 + (i >> 2)) % STATIONS.length];
      const price = Math.round((plan.price - daysAgo * 0.018 + extra) * 100) / 100;
      const partial = i % 9 === 5;
      const liters = Math.round(step * (plan.per100 + ((i * 5) % 7 - 3) * 0.14) / 100 * (partial ? 0.6 : 1) * 100) / 100;
      await post('/fuel-entries', {
        vehicleId: id, odometerKm: km, liters, pricePerLiter: price, totalCost: Math.round(liters * price * 100) / 100, isFullTank: !partial, isUttsVerified: i % 4 === 0,
        drivingCondition: ['mixed', 'city', 'highway'][i % 3], driverId: driverIds[(i + plan.shift) % 3], stationName: station, notes: i % 7 === 3 ? 'Lastik havası da kontrol edildi' : null, recordedAt: at(daysAgo, 8 + (i * 5) % 11),
      });
    }
    for (const [category, title, amount, daysAgo] of plan.expenses) await post('/expenses', { vehicleId: id, category, title, amount, odometerKm: Math.max(body.initialKm, km - daysAgo * 25), recordedAt: at(daysAgo, 12) });
    for (const [type, title, inKm, inDays, intervalKm, intervalMonths] of plan.reminders) {
      await post('/reminders', { vehicleId: id, type, title, targetKm: inKm === null ? null : km + inKm, targetDate: inDays === null ? null : new Date(now + inDays * DAY).toISOString(), intervalKm, intervalMonths });
    }
    return id;
  };

  const clio = await vehicle({ name: 'Renault Clio', plate: '34 ABC 123', fuelType: 'diesel', initialKm: 31200, tankCapacityLiters: 45, monthlyBudget: 12000 }, {
    fills: 24, every: 14, step: 640, per100: 5.4, price: 57.4, shift: 0,
    expenses: [['maintenance', 'Periyodik bakım', 6850, 21], ['wash_parking', 'Araç yıkama', 450, 6], ['tire', 'Kışlık lastik', 14800, 48], ['traffic_insurance', 'Trafik sigortası', 7900, 110], ['toll', 'HGS yükleme', 1000, 33], ['wash_parking', 'Otopark', 380, 12]],
    reminders: [['tuvturk_inspection', 'TÜVTÜRK Araç Muayenesi', null, 6, null, 24], ['periodic_service', 'Periyodik Yağ & Filtre Bakımı', 7400, 260, 10000, 12], ['traffic_insurance', 'Zorunlu Trafik Sigortası', null, 88, null, 12]],
  });
  await post(`/vehicles/${clio}/glovebox`, { engine_oil_spec: '5W-30', oil_capacity_liters: '4,5', tire_size_pressure: '195/55 R16, 33 psi', active_tire_season: 'winter', tire_mounted_at_km: 43500, roadside_phone: '0850 000 00 00' }, 'PUT');
  await vehicle({ name: 'Ford Transit', plate: '06 KN 4521', fuelType: 'diesel', initialKm: 128400, tankCapacityLiters: 80 }, {
    fills: 16, every: 9, step: 610, per100: 9.6, price: 57.2, shift: 1,
    expenses: [['maintenance', 'Fren balatası', 5200, 40]], reminders: [['periodic_service', 'Periyodik Yağ & Filtre Bakımı', -350, null, 10000, 12]],
  });
  await vehicle({ name: 'Fiat Egea', plate: '35 EGE 90', fuelType: 'gasoline', initialKm: 18250, tankCapacityLiters: 50 }, {
    fills: 9, every: 17, step: 520, per100: 6.7, price: 54.9, shift: 2, expenses: [], reminders: [],
  });
}
