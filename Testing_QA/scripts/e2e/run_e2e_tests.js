// Cross-service end-to-end journey for Thrifty.
// Exercises the live stack over HTTP: Supabase Auth/REST/Storage, the Python
// ML service and the Express API gateway, from listing creation to order
// completion and listing removal.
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
  gradeLetter,
  writeJson,
} = require('../lib/supabase');

const steps = [];
const startedAt = new Date();

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

async function step(id, name, fn) {
  const started = Date.now();
  try {
    const detail = await fn();
    const duration = Date.now() - started;
    steps.push({ id, name, status: 'PASS', durationMs: duration, detail: detail || '' });
    console.log(`[PASS] ${id} ${name} (${duration} ms)`);
    return true;
  } catch (error) {
    const duration = Date.now() - started;
    steps.push({ id, name, status: 'FAIL', durationMs: duration, detail: error.message || String(error) });
    console.log(`[FAIL] ${id} ${name} (${duration} ms) :: ${error.message}`);
    return false;
  }
}

(async () => {
  const buyerAccount = account('buyer');
  const sellerAccount = account('seller');
  const stamp = Date.now().toString().slice(-8);
  const state = {
    buyer: null,
    seller: null,
    productId: uuidv4(),
    objectPath: '',
    productName: `QA E2E Journey Jacket ${stamp}`,
    threadId: '',
    orderCode: `QA-E2E-${stamp}`,
    aiGrade: 'Grade A',
    imageUrl: '',
  };

  console.log('Starting Thrifty cross-service E2E journey ...');
  console.log(`Express=${EXPRESS_URL} ML=${ML_URL} Supabase=${SUPABASE_URL}`);

  await step('E2E01', 'Buyer and seller sign in and their profile roles are verified', async () => {
    state.buyer = await signIn(buyerAccount.email, buyerAccount.password);
    state.seller = await signIn(sellerAccount.email, sellerAccount.password);
    const buyerProfile = await selectRows(
      state.buyer.access_token,
      `profiles?select=id,display_name,role&id=eq.${state.buyer.user.id}`,
    );
    const sellerProfile = await selectRows(
      state.seller.access_token,
      `profiles?select=id,display_name,role&id=eq.${state.seller.user.id}`,
    );
    assert(buyerProfile.json?.[0]?.role === 'buyer', `buyer role=${buyerProfile.json?.[0]?.role}`);
    assert(sellerProfile.json?.[0]?.role === 'seller', `seller role=${sellerProfile.json?.[0]?.role}`);
    return `buyer=${buyerAccount.email} seller=${sellerAccount.email}`;
  });

  await step('E2E02', 'Seller uploads a listing photo to Supabase Storage and reads it back publicly', async () => {
    const bytes = sampleImageBytes();
    state.objectPath = `${state.seller.user.id}/e2e-${state.productId}/01.jpg`;
    const upload = await uploadObject(state.seller.access_token, state.objectPath, bytes, 'image/jpeg');
    assert(upload.status === 200, `upload HTTP ${upload.status}: ${upload.text.slice(0, 120)}`);
    state.imageUrl = publicObjectUrl(state.objectPath);
    const read = await fetch(state.imageUrl);
    assert(read.status === 200, `public read HTTP ${read.status}`);
    const downloaded = Buffer.from(await read.arrayBuffer());
    assert(downloaded.equals(bytes), 'downloaded image differs from uploaded image');
    return `${bytes.length} bytes stored at ${state.objectPath}`;
  });

  await step('E2E03', 'ML service classifies and grades the stored photo', async () => {
    const downloaded = Buffer.from(await (await fetch(state.imageUrl)).arrayBuffer());
    const res = await http(`${ML_URL}/predict-json`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        image_base64: downloaded.toString('base64'),
        category_hint: 'Jacket',
      }),
    });
    assert(res.status === 200, `ML HTTP ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(['Shirt', 'T-Shirt', 'Pants', 'Jacket'].includes(res.json?.category), `category=${res.json?.category}`);
    assert(/^Grade [ABCD]$/.test(res.json?.grade || ''), `grade=${res.json?.grade}`);
    state.aiGrade = res.json.grade;
    return `category=${res.json.category} grade=${res.json.grade} confidence=${res.json.grade_confidence}`;
  });

  await step('E2E04', 'Express AI proxy returns a valid grading payload for the same photo', async () => {
    const downloaded = Buffer.from(await (await fetch(state.imageUrl)).arrayBuffer());
    const res = await http(`${EXPRESS_URL}/api/v1/ai/grade-and-classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        image_base64: downloaded.toString('base64'),
        category_hint: 'Jacket',
      }),
    });
    assert(res.status === 200, `Express HTTP ${res.status}`);
    assert(res.json?.success === true, `success=${res.json?.success}`);
    assert(/^Grade [ABCD]$/.test(res.json?.grade || ''), `grade=${res.json?.grade}`);
    return `proxy category=${res.json.category} grade=${res.json.grade}`;
  });

  await step('E2E05', 'Seller publishes the graded listing and the buyer discovers it in the active feed', async () => {
    const letter = gradeLetter(state.aiGrade);
    const insert = await insertRow(state.seller.access_token, 'products', {
      id: state.productId,
      seller_id: state.seller.user.id,
      name: state.productName,
      brand: 'QA Atelier',
      size: 'L',
      category: 'Jacket',
      price: 149000,
      description: 'Cross-service QA journey listing. Safe to remove after the run.',
      pickup_location: 'Lowokwaru, Malang',
      latitude: -7.9531,
      longitude: 112.6145,
      image_urls: [state.imageUrl],
      ai_grade: letter,
      ai_confidence: 0.9,
      final_grade: letter,
      grade_overridden: false,
      status: 'active',
    });
    assert(insert.status === 201 || insert.status === 200, `product insert HTTP ${insert.status}: ${insert.text.slice(0, 160)}`);
    const feed = await selectRows(
      state.buyer.access_token,
      `products?select=id,name,price,final_grade,status&id=eq.${state.productId}&status=eq.active`,
    );
    assert(feed.status === 200 && feed.json?.[0]?.id === state.productId, 'buyer did not see the new listing');
    assert(feed.json[0].final_grade === letter, `final_grade=${feed.json[0].final_grade}`);
    return `product=${state.productId} final_grade=${letter} price=${feed.json[0].price}`;
  });

  await step('E2E06', 'Buyer starts product-scoped chat, seller replies, and buyer reads the reply', async () => {
    state.threadId = `${state.productId}:${state.seller.user.id}`;
    const ask = await insertRow(state.buyer.access_token, 'messages', {
      thread_id: state.threadId,
      product_id: state.productId,
      sender_id: state.buyer.user.id,
      recipient_id: state.seller.user.id,
      body: 'E2E: Hi seller, is this jacket still available for meetup?',
    });
    assert(ask.status === 201 || ask.status === 200, `buyer message HTTP ${ask.status}: ${ask.text.slice(0, 160)}`);
    const inbox = await selectRows(
      state.seller.access_token,
      `messages?select=id,body,sender_id,recipient_id&product_id=eq.${state.productId}`,
    );
    assert(inbox.json?.some((m) => m.sender_id === state.buyer.user.id), 'message missing from seller inbox');
    const reply = await insertRow(state.seller.access_token, 'messages', {
      thread_id: state.threadId,
      product_id: state.productId,
      sender_id: state.seller.user.id,
      recipient_id: state.buyer.user.id,
      body: 'E2E: Yes, available. Let us meet at Lowokwaru this evening.',
    });
    assert(reply.status === 201 || reply.status === 200, `seller reply HTTP ${reply.status}: ${reply.text.slice(0, 160)}`);
    const convo = await selectRows(
      state.buyer.access_token,
      `messages?select=id,body,sender_id&thread_id=eq.${state.threadId}&order=created_at.asc`,
    );
    assert(convo.json?.length >= 2, `expected 2 messages, got ${convo.json?.length}`);
    assert(convo.json.some((m) => m.sender_id === state.seller.user.id), 'buyer did not receive seller reply');
    return `${convo.json.length} messages exchanged in ${state.threadId}`;
  });

  await step('E2E07', 'Buyer places a QRIS meetup order and seller sees the pending order', async () => {
    const order = await insertRow(state.buyer.access_token, 'orders', {
      order_code: state.orderCode,
      buyer_id: state.buyer.user.id,
      buyer_name: 'QA Buyer',
      seller_id: state.seller.user.id,
      product_ids: [state.productId],
      subtotal: 149000,
      payment_method: 'QRIS',
      pickup_location: 'Lowokwaru, Malang',
      pickup_notes: 'E2E public meetup near campus',
      status: 'Pending Meetup',
      seller_confirmed: false,
      buyer_confirmed: false,
    });
    assert(order.status === 201 || order.status === 200, `order insert HTTP ${order.status}: ${order.text.slice(0, 160)}`);
    const sellerOrders = await selectRows(
      state.seller.access_token,
      `orders?select=order_code,status,buyer_name,product_ids&order_code=eq.${state.orderCode}`,
    );
    assert(sellerOrders.json?.[0]?.order_code === state.orderCode, 'seller cannot see the new order');
    assert(sellerOrders.json[0].status === 'Pending Meetup', `status=${sellerOrders.json[0].status}`);
    return `order=${state.orderCode} status=${sellerOrders.json[0].status}`;
  });

  await step('E2E08', 'Seller confirms meetup and buyer confirms receipt until the order is Completed', async () => {
    const sellerConfirm = await updateRows(
      state.seller.access_token,
      'orders',
      `order_code=eq.${state.orderCode}`,
      { seller_confirmed: true, status: 'Ready for Pickup' },
    );
    assert(sellerConfirm.status === 200 || sellerConfirm.status === 204, `seller confirm HTTP ${sellerConfirm.status}`);
    let row = await selectRows(
      state.buyer.access_token,
      `orders?select=status,seller_confirmed,buyer_confirmed&order_code=eq.${state.orderCode}`,
    );
    assert(row.json?.[0]?.status === 'Ready for Pickup', `after seller confirm status=${row.json?.[0]?.status}`);
    const buyerConfirm = await updateRows(
      state.buyer.access_token,
      'orders',
      `order_code=eq.${state.orderCode}`,
      { buyer_confirmed: true, status: 'Completed' },
    );
    assert(buyerConfirm.status === 200 || buyerConfirm.status === 204, `buyer confirm HTTP ${buyerConfirm.status}`);
    row = await selectRows(
      state.seller.access_token,
      `orders?select=status,seller_confirmed,buyer_confirmed&order_code=eq.${state.orderCode}`,
    );
    const final = row.json?.[0];
    assert(final?.status === 'Completed', `final status=${final?.status}`);
    assert(final?.seller_confirmed === true && final?.buyer_confirmed === true, 'dual confirmation flags are not true');
    return `status=${final.status} seller_confirmed=${final.seller_confirmed} buyer_confirmed=${final.buyer_confirmed}`;
  });

  await step('E2E09', 'Seller marks the listing sold and it leaves the public active feed', async () => {
    const update = await updateRows(
      state.seller.access_token,
      'products',
      `id=eq.${state.productId}`,
      { status: 'sold' },
    );
    assert(update.status === 200 || update.status === 204, `mark sold HTTP ${update.status}`);
    const feed = await selectRows(
      state.buyer.access_token,
      `products?select=id&id=eq.${state.productId}&status=eq.active`,
    );
    assert(Array.isArray(feed.json) && feed.json.length === 0, 'sold listing still returned by active feed');
    const owned = await selectRows(
      state.seller.access_token,
      `products?select=id,status&id=eq.${state.productId}`,
    );
    assert(owned.json?.[0]?.status === 'sold', 'seller cannot see own sold listing');
    return 'listing status=sold and hidden from buyer active feed';
  });

  await step('E2E10', 'Seller deletes the QA listing and storage cleanup removes the photo', async () => {
    const del = await deleteRows(state.seller.access_token, 'products', `id=eq.${state.productId}`);
    assert(del.status === 200 || del.status === 204, `delete HTTP ${del.status}`);
    const gone = await selectRows(null, `products?select=id&id=eq.${state.productId}`, { anonymous: true });
    assert(Array.isArray(gone.json) && gone.json.length === 0, 'listing still readable after delete');
    const clean = await removeObjects(state.seller.access_token, [state.objectPath]);
    // Supabase's public object CDN can still serve a cached copy; use a cache
    // buster to verify the object itself was removed from storage.
    const publicAfter = await fetch(`${state.imageUrl}?cb=${Date.now()}`);
    assert(publicAfter.status !== 200, `photo still served after delete: HTTP ${publicAfter.status}`);
    return `listing deleted, storage cleanup HTTP ${clean.status}, public photo HTTP ${publicAfter.status}`;
  });

  try { if (state.buyer) await signOut(state.buyer.access_token); } catch (_) {}
  try { if (state.seller) await signOut(state.seller.access_token); } catch (_) {}

  const passed = steps.filter((s) => s.status === 'PASS').length;
  const failed = steps.length - passed;
  const finishedAt = new Date();
  writeJson(path.join(QA_DIR, 'evidence', 'results', 'e2e_results.json'), {
    suite: 'E2E Test',
    startedAt: startedAt.toISOString(),
    finishedAt: finishedAt.toISOString(),
    durationMs: finishedAt - startedAt,
    total: steps.length,
    passed,
    failed,
    passRate: steps.length ? Number(((passed / steps.length) * 100).toFixed(1)) : 0,
    environment: { expressUrl: EXPRESS_URL, mlUrl: ML_URL, supabaseUrl: SUPABASE_URL },
    steps,
  });
  console.log('----------------------------------------');
  console.log(`E2E RESULT: ${passed} passed, ${failed} failed of ${steps.length}`);
  console.log('----------------------------------------');
  if (failed > 0) process.exitCode = 1;
})().catch((error) => {
  console.error('E2E suite crashed:', error);
  process.exit(1);
});
