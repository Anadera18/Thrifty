const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const app = require('../src/server');

let server;
let baseUrl;

before(async () => {
  await new Promise((resolve) => {
    server = app.listen(0, () => {
      const { port } = server.address();
      baseUrl = `http://127.0.0.1:${port}`;
      resolve();
    });
  });
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

describe('Thrifty Express Backend API', () => {
  test('GET /api/v1/health returns healthy status', async () => {
    const res = await fetch(`${baseUrl}/api/v1/health`);
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.status, 'healthy');
    assert.equal(data.service, 'Thrifty Backend API');
  });

  test('GET /api/v1/ai/health returns backend and ML reachability status', async () => {
    const res = await fetch(`${baseUrl}/api/v1/ai/health`);
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.backend, 'online');
    assert.ok(['healthy', 'degraded'].includes(data.status));
  });

  test('POST /api/v1/ai/grade-and-classify rejects empty payload', async () => {
    const res = await fetch(`${baseUrl}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({})
    });
    assert.equal(res.status, 400);
    const data = await res.json();
    assert.equal(data.success, false);
  });

  test('POST /api/v1/ai/grade-and-classify handles single base64 image cleanly', async () => {
    const res = await fetch(`${baseUrl}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        image_base64: Buffer.from('sample-clothing-bytes').toString('base64'),
        category_hint: 'Jacket'
      })
    });
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.success, true);
    assert.ok(typeof data.grade === 'string');
    assert.ok(typeof data.category === 'string');
  });

  test('POST /api/v1/ai/grade-and-classify-multi handles multiple base64 images cleanly', async () => {
    const b64 = Buffer.from('sample-clothing-bytes').toString('base64');
    const res = await fetch(`${baseUrl}/api/v1/ai/grade-and-classify-multi`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        images_base64: [b64, b64],
        category_hint: 'T-Shirt'
      })
    });
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.success, true);
    assert.equal(data.views_analyzed, 2);
  });

  test('POST /api/v1/ai/grade-and-classify handles multipart file upload cleanly', async () => {
    const form = new FormData();
    form.append('image', new Blob(['fake-jpeg-data'], { type: 'image/jpeg' }), 'shirt.jpg');
    form.append('category_hint', 'Shirt');

    const res = await fetch(`${baseUrl}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      body: form
    });
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.success, true);
    assert.ok(typeof data.grade === 'string');
  });

  test('POST /api/v1/ai/grade-and-classify-multi handles multipart files array cleanly', async () => {
    const form = new FormData();
    form.append('images', new Blob(['front-jpeg'], { type: 'image/jpeg' }), 'front.jpg');
    form.append('images', new Blob(['back-jpeg'], { type: 'image/jpeg' }), 'back.jpg');

    const res = await fetch(`${baseUrl}/api/v1/ai/grade-and-classify-multi`, {
      method: 'POST',
      body: form
    });
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.success, true);
    assert.equal(data.views_analyzed, 2);
  });
});
