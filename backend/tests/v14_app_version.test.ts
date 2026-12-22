import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApiServer, parseAppVersions } from '../src/app.ts';
import { openDatabase } from '../src/db.ts';

test('sürüm ayarları doğrulanır', () => {
  assert.deepEqual(parseAppVersions(undefined, ''), { latest: null, minimum: null });
  assert.deepEqual(parseAppVersions('1.10.0', '1.9.0'), { latest: '1.10.0', minimum: '1.9.0' });
  assert.throws(() => parseAppVersions('1.2', undefined), /APP_LATEST_VERSION/);
  assert.throws(() => parseAppVersions(undefined, '1.0.0'), /APP_LATEST_VERSION/);
  // Herkesi kilitleyecek ayar
  assert.throws(() => parseAppVersions('1.2.0', '1.10.0'), /büyük olamaz/);
});

test('sürüm bilgisi oturumsuz okunur', async () => {
  const db = openDatabase(':memory:');
  const server = createApiServer({
    db,
    jwtSecret: 'v14-test-secret-key-with-enough-length-14',
    appVersions: { latest: '1.2.0', minimum: null },
  });
  await new Promise<void>((resolve) => server.listen(0, resolve));
  try {
    const { port } = server.address() as AddressInfo;
    const res = await fetch(`http://127.0.0.1:${port}/api/v1/app-version`);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { latest: '1.2.0', minimum: null });
  } finally {
    server.closeAllConnections();
    server.close();
    db.close();
  }
});
