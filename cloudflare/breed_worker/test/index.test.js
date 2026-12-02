import assert from 'node:assert/strict';
import { test } from 'node:test';

import worker from '../src/index.js';

const originalFetch = globalThis.fetch;

test('el análisis de razas acepta imágenes de más de 3.5 MB', async () => {
  globalThis.fetch = async () =>
    new Response(JSON.stringify({ users: [{ localId: 'test-user' }] }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });

  let calledModel;
  const env = {
    AI: {
      run: async (model) => {
        calledModel = model;
        return [{ label: 'beagle', score: 0.9 }];
      },
    },
    FIREBASE_API_KEY: 'test-key',
    FIREBASE_PROJECT_ID: 'test-project',
  };
  const imageBase64 = Buffer.alloc(3_500_001).toString('base64');
  const request = new Request('https://worker.test', {
    method: 'POST',
    headers: {
      Authorization: 'Bearer test-token',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ imageBase64 }),
  });

  try {
    const response = await worker.fetch(request, env);
    assert.equal(response.status, 200);
    assert.equal(calledModel, '@cf/microsoft/resnet-50');
    assert.deepEqual((await response.json()).breeds[0].name, 'beagle');
  } finally {
    globalThis.fetch = originalFetch;
  }
});
