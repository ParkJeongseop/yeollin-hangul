import { defineConfig } from 'vitest/config';
import { resolve } from 'node:path';

const here = import.meta.dirname;

export default defineConfig({
  define: {
    __APP_VERSION__: JSON.stringify('test'),
    __YEOLLIN_WEB_VERSION__: JSON.stringify('test'),
    __RHWP_DISABLE_EXTERNAL_WEBFONTS__: 'true',
    __RHWP_HWPCTRL__: 'true',
    __RHWP_AI__: 'false',
  },
  resolve: {
    alias: [
      { find: '@wasm/rhwp.js', replacement: resolve(here, 'vendor/rhwp-core/rhwp.js') },
      { find: '@yeollin', replacement: resolve(here, 'src') },
      { find: '@', replacement: resolve(here, '../../third_party/rhwp/rhwp-studio/src') },
    ],
  },
  test: {
    environment: 'jsdom',
    include: ['tests/**/*.test.ts'],
  },
});
