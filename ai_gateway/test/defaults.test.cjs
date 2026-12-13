const { test } = require('node:test');
const assert = require('node:assert/strict');
const ai = require('../vendor/ai.js');

test('fresh gateway uses configured router alias and needs a private API key', () => {
  const cfg = ai.buildAiConfig({ envFile: '/file-not-provided/ai.env', env: {}, log: () => {} });
  assert.equal(cfg.ninerouter.baseUrl, 'https://router-v2.rafaelvito.online/v1');
  assert.deepEqual(cfg.ninerouter.models, ['iFintrack']);
  assert.equal(cfg.ninerouter.apiKey, '');
  assert.equal(ai.activeProvider(cfg).ready, false);
});
