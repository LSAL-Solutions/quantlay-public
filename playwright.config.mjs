import { defineConfig } from '@playwright/test';

const port = process.env.BROWSER_TEST_PORT || '5181';
const baseURL = 'http://127.0.0.1:' + port;
export default defineConfig({
  outputDir: 'test-results/browser-' + port,
  testMatch: '**/*.spec.mjs',
  testDir: './tests',
  fullyParallel: false,
  workers: 1,
  timeout: 90000,
  expect: { timeout: 15000 },
  reporter: 'list',
  use: {
    baseURL,
    browserName: 'chromium',
    viewport: { width: 1440, height: 1100 },
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  webServer: {
    command: 'node scripts/browser-server.mjs',
    url: baseURL,
    wait: { stdout: /Browser checks ready/ },
    reuseExistingServer: false,
    timeout: 180000,
    gracefulShutdown: { signal: 'SIGTERM', timeout: 5000 },
  },
});
