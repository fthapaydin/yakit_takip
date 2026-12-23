import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

export default defineConfig({
  plugins: [react()],
  // Sayfa kuralları (CSP) satır içi dosyaya izin vermez. Eski telefonlar da açsın diye yazım 2020 düzeyine iner; eksik işlevleri public/boot.js tamamlar
  build: { outDir: 'dist', assetsInlineLimit: 0, target: ['chrome87', 'edge88', 'firefox78', 'safari14'], modulePreload: { polyfill: false } },
  server: { proxy: { '/api': 'http://localhost:4000' } },
});
