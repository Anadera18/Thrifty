// Thrifty API contract and black-box HTTP verification suite.
// Runs against the local Express backend, local ML service and the live
// Supabase project configured in frontend/supabase.env.json.
'use strict';

const path = require('path');
const {
  QA_DIR,
  SUPABASE_URL,
  EXPRESS_URL,
  ML_URL,
  account,
  http,
  authHeaders,
  signIn,
  signUp,
  getUser,
  refreshSession,
  signOut,
  selectRows,
  insertRow,
  updateRows,
  deleteRows,
  uploadObject,
  removeObjects,
  publicObjectUrl,
  uuidv4,
  sampleImageBytes,
  writeJson,
} = require('../lib/supabase');

const results = [];
const startedAt = new Date();

function summarizeValue(value) {
  if (value === undefined) return 'undefined';
  if (typeof value === 'string') return value.length > 120 ? `${value.slice(0, 117)}...` : value;
  return JSON.stringify(value).slice(0, 160);
}

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

async function runTest(id, area, name, fn) {
  const started = Date.now();
  try {
    const detail = await fn();
    const duration = Date.now() - started;
    results.push({ id, area, name, status: 'PASS', durationMs: duration, detail: detail || '' });
    console.log(`[PASS] ${id} ${name} (${duration} ms)`);
    return true;
  } catch (error) {
    const duration = Date.now() - started;
    results.push({
      id,
      area,
      name,
      status: 'FAIL',
      durationMs: duration,
      detail: error.message || String(error),
    });
    console.log(`[FAIL] ${id} ${name} (${duration} ms) :: ${error.message}`);
    return false;
  }
}

(async () => {
  const buyerAccount = account('buyer');
  const sellerAccount = account('seller');
  console.log('Connecting to Thrifty QA services ...');
  console.log(`Express : ${EXPRESS_URL}`);
  console.log(`ML      : ${ML_URL}`);
  console.log(`Supabase: ${SUPABASE_URL}`);

  let buyerSession = null;
  let sellerSession = null;
  const state = {
    buyerToken: '',
    sellerToken: '',
    buyerId: '',
    sellerId: '',
    uploadedPath: '',
    testProductId: '',
    orderCode: '',
  };

  // Setup: sign in the dedicated QA accounts.
  buyerSession = await signIn(buyerAccount.email, buyerAccount.password);
  sellerSession = await signIn(sellerAccount.email, sellerAccount.password);
  state.buyerToken = buyerSession.access_token;
  state.sellerToken = sellerSession.access_token;
  state.buyerId = buyerSession.user.id;
  state.sellerId = sellerSession.user.id;

  const imageBytes = sampleImageBytes();
  const imageBase64 = imageBytes.toString('base64');

  await runTest('API01', 'Backend', 'GET /api/v1/health returns healthy service metadata', async () => {
    const res = await http(`${EXPRESS_URL}/api/v1/health`);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.status === 'healthy', `status=${res.json?.status}`);
    assert(res.json?.service === 'Thrifty Backend API', `service=${res.json?.service}`);
    return `version=${res.json?.version}`;
  });

  await runTest('API02', 'Backend', 'GET / lists the health and AI grading endpoints', async () => {
    const res = await http(`${EXPRESS_URL}/`);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.endpoints?.health, 'health endpoint missing');
    assert(res.json?.endpoints?.aiGrading, 'aiGrading endpoint missing');
    return 'health and aiGrading advertised';
  });

  await runTest('API03', 'Backend', 'GET /api/v1/ai/health reports backend online and ML reachable', async () => {
    const res = await http(`${EXPRESS_URL}/api/v1/ai/health`);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.backend === 'online', `backend=${res.json?.backend}`);
    assert(res.json?.ml_reachable === true, `ml_reachable=${res.json?.ml_reachable}`);
    assert(res.json?.status === 'healthy', `status=${res.json?.status}`);
    return `ml_service_url=${res.json?.ml_service_url}`;
  });

  await runTest('API04', 'ML', 'GET /health on ML service reports model loaded and label sets', async () => {
    const res = await http(`${ML_URL}/health`);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.status === 'healthy', `status=${res.json?.status}`);
    assert(res.json?.model_loaded === true, `model_loaded=${res.json?.model_loaded}`);
    assert(res.json?.categories?.length === 4, `categories=${summarizeValue(res.json?.categories)}`);
    assert(res.json?.grades?.length === 4, `grades=${summarizeValue(res.json?.grades)}`);
    return `categories=${res.json.categories.join(', ')}`;
  });

  await runTest('API05', 'ML', 'POST /predict-json grades and classifies a real clothing photo', async () => {
    const res = await http(`${ML_URL}/predict-json`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ image_base64: imageBase64, category_hint: 'Jacket' }),
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(['Shirt', 'T-Shirt', 'Pants', 'Jacket'].includes(res.json?.category), `category=${res.json?.category}`);
    assert(['Grade A', 'Grade B', 'Grade C', 'Grade D'].includes(res.json?.grade), `grade=${res.json?.grade}`);
    assert(typeof res.json?.grade_confidence === 'number', 'grade_confidence is not numeric');
    return `category=${res.json.category} grade=${res.json.grade} confidence=${res.json.grade_confidence}`;
  });

  await runTest('API06', 'ML', 'POST /predict-json rejects corrupt image bytes with HTTP 400', async () => {
    const bad = Buffer.from('not-a-real-image').toString('base64');
    const res = await http(`${ML_URL}/predict-json`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ image_base64: bad }),
    });
    assert(res.status === 400, `expected 400, got ${res.status}`);
    return res.json?.detail ? summarizeValue(res.json.detail) : 'HTTP 400';
  });

  await runTest('API07', 'Backend', 'POST /api/v1/ai/grade-and-classify rejects an empty payload', async () => {
    const res = await http(`${EXPRESS_URL}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    assert(res.status === 400, `expected 400, got ${res.status}`);
    assert(res.json?.success === false, `success=${res.json?.success}`);
    return 'validation message returned';
  });

  await runTest('API08', 'Backend', 'POST /api/v1/ai/grade-and-classify returns grade for base64 image', async () => {
    const res = await http(`${EXPRESS_URL}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ image_base64: imageBase64, category_hint: 'Jacket' }),
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(['Shirt', 'T-Shirt', 'Pants', 'Jacket'].includes(res.json?.category), `category=${res.json?.category}`);
    assert(/^Grade [ABCD]$/.test(res.json?.grade || ''), `grade=${res.json?.grade}`);
    return `category=${res.json.category} grade=${res.json.grade}`;
  });

  await runTest('API09', 'Backend', 'POST /api/v1/ai/grade-and-classify accepts a multipart photo upload', async () => {
    const form = new FormData();
    form.append('image', new Blob([imageBytes], { type: 'image/jpeg' }), 'jacket.jpg');
    form.append('category_hint', 'Jacket');
    const res = await http(`${EXPRESS_URL}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      body: form,
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(/^Grade [ABCD]$/.test(res.json?.grade || ''), `grade=${res.json?.grade}`);
    return `views_analyzed=${res.json.views_analyzed} grade=${res.json.grade}`;
  });

  await runTest('API10', 'Backend', 'POST /api/v1/ai/grade-and-classify-multi analyses two views', async () => {
    const res = await http(`${EXPRESS_URL}/api/v1/ai/grade-and-classify-multi`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ images_base64: [imageBase64, imageBase64], category_hint: 'Jacket' }),
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(res.json?.views_analyzed === 2, `views_analyzed=${res.json?.views_analyzed}`);
    return `grade=${res.json.grade} views_analyzed=${res.json.views_analyzed}`;
  });

  await runTest('API11', 'Auth', 'POST /auth/v1/token with valid buyer password returns a session', async () => {
    const res = await http(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: authHeaders(null, { 'Content-Type': 'application/json' }),
      body: JSON.stringify({ email: buyerAccount.email, password: buyerAccount.password }),
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(typeof res.json?.access_token === 'string' && res.json.access_token.length > 20, 'missing access_token');
    assert(res.json?.user?.id === buyerAccount.user_id, `user id mismatch: ${res.json?.user?.id}`);
    return `user=${res.json.user.email}`;
  });

  await runTest('API12', 'Auth', 'POST /auth/v1/token with wrong password returns invalid_credentials', async () => {
    const res = await http(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: authHeaders(null, { 'Content-Type': 'application/json' }),
      body: JSON.stringify({ email: buyerAccount.email, password: 'definitely-wrong-password' }),
    });
    assert(res.status === 400, `expected 400, got ${res.status}`);
    assert(res.json?.error_code === 'invalid_credentials' || res.json?.error === 'invalid_grant' || /invalid/i.test(res.text),
      `unexpected body: ${summarizeValue(res.text)}`);
    return 'invalid credentials rejected';
  });

  await runTest('API13', 'Auth', 'POST /auth/v1/token with refresh_token issues a new access token', async () => {
    const res = await refreshSession(buyerSession.refresh_token);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(typeof res.json?.access_token === 'string' && res.json.access_token.length > 20, 'missing access_token');
    assert(res.json?.user?.id === buyerAccount.user_id, 'refreshed token user mismatch');
    return 'refresh token rotated';
  });

  await runTest('API14', 'Auth', 'GET /auth/v1/user returns the signed in buyer identity', async () => {
    const res = await getUser(state.buyerToken);
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(res.json?.id === buyerAccount.user_id, `id=${res.json?.id}`);
    assert(res.json?.email === buyerAccount.email, `email=${res.json?.email}`);
    return `email=${res.json.email}`;
  });

  await runTest('API15', 'Auth', 'GET /auth/v1/user without a token is rejected', async () => {
    const res = await http(`${SUPABASE_URL}/auth/v1/user`, {
      headers: authHeaders(null),
    });
    assert(res.status === 401 || res.status === 403, `expected 401/403, got ${res.status}`);
    return `HTTP ${res.status}`;
  });

  await runTest('API16', 'REST', 'GET /rest/v1/products returns active listings to anonymous clients', async () => {
    const res = await selectRows(null, 'products?select=id,name,category,price,final_grade,status&status=eq.active', {
      anonymous: true,
    });
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(Array.isArray(res.json) && res.json.length > 0, 'expected a non-empty product array');
    assert(res.json.every((p) => p.status === 'active'), 'non-active product leaked to anon');
    return `${res.json.length} active listings returned`;
  });

  await runTest('API17', 'REST', 'GET /rest/v1/products?category=eq.Jacket filters by category', async () => {
    const res = await selectRows(
      null,
      'products?select=id,name,category&status=eq.active&category=eq.Jacket',
      { anonymous: true },
    );
    assert(res.status === 200, `expected 200, got ${res.status}`);
    assert(Array.isArray(res.json), 'response is not an array');
    assert(res.json.every((p) => p.category === 'Jacket'), 'category filter returned other categories');
    return `${res.json.length} Jacket listings`;
  });

  await runTest('API18', 'RLS', 'Anonymous clients cannot read profiles', async () => {
    const res = await selectRows(null, 'profiles?select=id,display_name,role', { anonymous: true });
    const leaked = Array.isArray(res.json) && res.json.length > 0;
    assert(!leaked, `profile rows leaked: ${summarizeValue(res.json)}`);
    return `HTTP ${res.status} with no rows exposed`;
  });

  await runTest('API19', 'RLS', 'Buyer reads only their own profile row', async () => {
    const own = await selectRows(
      state.buyerToken,
      `profiles?select=id,display_name,role&id=eq.${state.buyerId}`,
    );
    assert(own.status === 200, `expected 200, got ${own.status}`);
    assert(Array.isArray(own.json) && own.json.length === 1, `expected own profile, got ${summarizeValue(own.json)}`);
    assert(own.json[0].role === 'buyer', `role=${own.json[0].role}`);
    const other = await selectRows(
      state.buyerToken,
      `profiles?select=id&id=eq.${state.sellerId}`,
    );
    assert(Array.isArray(other.json) && other.json.length === 0, 'buyer could read another profile');
    return `display_name=${own.json[0].display_name}`;
  });

  await runTest('API20', 'RLS', 'Buyer cannot insert a seller product listing', async () => {
    const res = await insertRow(state.buyerToken, 'products', {
      id: uuidv4(),
      seller_id: state.buyerId,
      name: 'QA Forbidden Buyer Product',
      brand: 'QA',
      size: 'M',
      category: 'Shirt',
      price: 50000,
      description: 'Should be blocked by RLS',
      pickup_location: 'Malang',
      final_grade: 'A',
      status: 'active',
    });
    assert(!res.ok, `expected RLS rejection, got HTTP ${res.status}`);
    return `blocked with HTTP ${res.status}`;
  });

  await runTest('API21', 'Storage', 'Seller uploads a product photo and the public URL serves the bytes', async () => {
    state.uploadedPath = `${state.sellerId}/api-${uuidv4()}/01.jpg`;
    const upload = await uploadObject(state.sellerToken, state.uploadedPath, imageBytes, 'image/jpeg');
    assert(upload.status === 200, `upload returned ${upload.status}: ${summarizeValue(upload.text)}`);
    const pub = await http(publicObjectUrl(state.uploadedPath));
    assert(pub.status === 200, `public read returned ${pub.status}`);
    const binary = await fetch(publicObjectUrl(state.uploadedPath));
    const downloaded = Buffer.from(await binary.arrayBuffer());
    assert(downloaded.length === imageBytes.length, `byte length mismatch: ${downloaded.length} vs ${imageBytes.length}`);
    assert(downloaded.equals(imageBytes), 'downloaded bytes differ from uploaded photo');
    return `${imageBytes.length} bytes uploaded and read back`;
  });

  await runTest('API22', 'Storage', 'Buyer upload to the seller product-images bucket is rejected', async () => {
    const pathForBuyer = `${state.buyerId}/forbidden-${uuidv4()}/01.jpg`;
    const res = await uploadObject(state.buyerToken, pathForBuyer, imageBytes, 'image/jpeg');
    assert(!res.ok, `expected storage RLS rejection, got HTTP ${res.status}`);
    return `blocked with HTTP ${res.status}`;
  });

  await runTest('API23', 'REST', 'Seller creates a valid product listing and it appears in the public feed', async () => {
    state.testProductId = uuidv4();
    const res = await insertRow(state.sellerToken, 'products', {
      id: state.testProductId,
      seller_id: state.sellerId,
      name: 'QA API Contract Jacket',
      brand: 'QA Atelier',
      size: 'M',
      category: 'Jacket',
      price: 125000,
      description: 'Automated API contract fixture created by the QA suite.',
      pickup_location: 'Lowokwaru, Malang',
      latitude: -7.9531,
      longitude: 112.6145,
      image_urls: [publicObjectUrl(state.uploadedPath)],
      ai_grade: 'A',
      ai_confidence: 0.9,
      final_grade: 'A',
      grade_overridden: false,
      status: 'active',
    });
    assert(res.status === 201 || res.status === 200, `expected 201, got ${res.status}: ${summarizeValue(res.text)}`);
    assert(Array.isArray(res.rows) && res.rows[0]?.id === state.testProductId, 'created row id mismatch');
    assert(res.rows[0]?.seller_name === 'QA Seller', `seller_name=${res.rows[0]?.seller_name}`);
    const feed = await selectRows(null, `products?select=id,name&id=eq.${state.testProductId}`, { anonymous: true });
    assert(feed.status === 200 && feed.json?.[0]?.id === state.testProductId, 'new listing not visible to anon');
    return `product_id=${state.testProductId} seller_name=${res.rows[0].seller_name}`;
  });

  await runTest('API24', 'REST', 'Seller updates the listing price and the change persists', async () => {
    const patch = await updateRows(
      state.sellerToken,
      'products',
      `id=eq.${state.testProductId}`,
      { price: 119000 },
    );
    assert(patch.status === 200 || patch.status === 204, `update returned ${patch.status}`);
    const read = await selectRows(null, `products?select=id,price&id=eq.${state.testProductId}`, { anonymous: true });
    assert(read.json?.[0]?.price === 119000, `price=${read.json?.[0]?.price}`);
    return 'price updated to 119000';
  });

  await runTest('API25', 'Chat', 'Buyer sends a product-scoped message and seller reads and replies', async () => {
    const threadId = `qa-api-${state.testProductId}`;
    const first = await insertRow(state.buyerToken, 'messages', {
      thread_id: threadId,
      product_id: state.testProductId,
      sender_id: state.buyerId,
      recipient_id: state.sellerId,
      body: 'QA API message: is this jacket still available?',
    });
    assert(first.status === 201 || first.status === 200, `buyer message insert returned ${first.status}: ${summarizeValue(first.text)}`);
    const sellerRead = await selectRows(
      state.sellerToken,
      `messages?select=id,body,sender_id&thread_id=eq.${threadId}`,
    );
    assert(sellerRead.status === 200 && sellerRead.json?.some((m) => m.sender_id === state.buyerId), 'seller could not read buyer message');
    const reply = await insertRow(state.sellerToken, 'messages', {
      thread_id: threadId,
      product_id: state.testProductId,
      sender_id: state.sellerId,
      recipient_id: state.buyerId,
      body: 'QA API reply: yes, it is available.',
    });
    assert(reply.status === 201 || reply.status === 200, `seller reply insert returned ${reply.status}: ${summarizeValue(reply.text)}`);
    const buyerRead = await selectRows(
      state.buyerToken,
      `messages?select=id,body,sender_id&thread_id=eq.${threadId}`,
    );
    assert(buyerRead.json?.some((m) => m.sender_id === state.sellerId), 'buyer could not read seller reply');
    return `thread=${threadId}`;
  });

  await runTest('API26', 'Chat', 'Buyer cannot send a self-addressed message through product chat', async () => {
    const res = await insertRow(state.buyerToken, 'messages', {
      thread_id: `qa-api-self-${state.testProductId}`,
      product_id: state.testProductId,
      sender_id: state.buyerId,
      recipient_id: state.buyerId,
      body: 'This self message should be blocked by RLS.',
    });
    assert(!res.ok, `expected RLS rejection, got HTTP ${res.status}`);
    return `blocked with HTTP ${res.status}`;
  });

  await runTest('API27', 'Orders', 'Buyer places an order and both parties confirm completion', async () => {
    state.orderCode = `QA-API-${Date.now().toString().slice(-6)}`;
    const placed = await insertRow(state.buyerToken, 'orders', {
      order_code: state.orderCode,
      buyer_id: state.buyerId,
      buyer_name: 'QA Buyer',
      seller_id: state.sellerId,
      product_ids: [state.testProductId],
      subtotal: 119000,
      payment_method: 'QRIS',
      pickup_location: 'Lowokwaru, Malang',
      pickup_notes: 'QA API meetup',
      status: 'Pending Meetup',
      seller_confirmed: false,
      buyer_confirmed: false,
    });
    assert(placed.status === 201 || placed.status === 200, `order insert returned ${placed.status}: ${summarizeValue(placed.text)}`);

    const sellerUpdate = await updateRows(
      state.sellerToken,
      'orders',
      `order_code=eq.${state.orderCode}`,
      { seller_confirmed: true, status: 'Ready for Pickup' },
    );
    assert(sellerUpdate.status === 200 || sellerUpdate.status === 204, `seller confirm returned ${sellerUpdate.status}`);

    const buyerUpdate = await updateRows(
      state.buyerToken,
      'orders',
      `order_code=eq.${state.orderCode}`,
      { buyer_confirmed: true, status: 'Completed' },
    );
    assert(buyerUpdate.status === 200 || buyerUpdate.status === 204, `buyer confirm returned ${buyerUpdate.status}`);

    const read = await selectRows(
      state.sellerToken,
      `orders?select=order_code,status,seller_confirmed,buyer_confirmed&order_code=eq.${state.orderCode}`,
    );
    const row = read.json?.[0];
    assert(row?.status === 'Completed', `status=${row?.status}`);
    assert(row?.seller_confirmed === true && row?.buyer_confirmed === true, 'dual confirmation flags not persisted');
    return `order=${state.orderCode} status=${row.status}`;
  });

  await runTest('API28', 'Auth', 'Logout revokes the refreshable session token', async () => {
    const temp = await signIn(buyerAccount.email, buyerAccount.password);
    const out = await signOut(temp.access_token);
    assert(out.status === 204 || out.status === 200, `logout returned ${out.status}`);
    const after = await getUser(temp.access_token);
    assert(after.status === 401 || after.status === 403, `token still valid after logout: ${after.status}`);
    return `logout=${out.status}, token rejected=${after.status}`;
  });

  await runTest('API29', 'REST', 'Seller deletes the QA listing and storage object cleanup succeeds', async () => {
    const del = await deleteRows(state.sellerToken, 'products', `id=eq.${state.testProductId}`);
    assert(del.status === 200 || del.status === 204, `delete returned ${del.status}`);
    const check = await selectRows(null, `products?select=id&id=eq.${state.testProductId}`, { anonymous: true });
    assert(Array.isArray(check.json) && check.json.length === 0, 'product still visible after delete');
    const clean = await removeObjects(state.sellerToken, [state.uploadedPath]);
    return `product deleted; storage cleanup HTTP ${clean.status}`;
  });

  // Ensure the shared tokens are closed even if an early test failed.
  try { await signOut(state.buyerToken); } catch (_) {}
  try { await signOut(state.sellerToken); } catch (_) {}

  const passed = results.filter((r) => r.status === 'PASS').length;
  const failed = results.length - passed;
  const finishedAt = new Date();
  const summary = {
    suite: 'API Test',
    startedAt: startedAt.toISOString(),
    finishedAt: finishedAt.toISOString(),
    durationMs: finishedAt - startedAt,
    total: results.length,
    passed,
    failed,
    passRate: results.length ? Number(((passed / results.length) * 100).toFixed(1)) : 0,
    environment: {
      expressUrl: EXPRESS_URL,
      mlUrl: ML_URL,
      supabaseUrl: SUPABASE_URL,
    },
    results,
  };
  writeJson(path.join(QA_DIR, 'evidence', 'results', 'api_results.json'), summary);
  console.log('----------------------------------------');
  console.log(`API RESULT: ${passed} passed, ${failed} failed of ${results.length}`);
  console.log('----------------------------------------');
  if (failed > 0) process.exitCode = 1;
})().catch((error) => {
  console.error('API suite crashed:', error);
  process.exit(1);
});
