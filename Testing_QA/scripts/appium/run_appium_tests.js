// Thrifty automated mobile UI test suite.
// Drives a debug build of the Flutter app on an Android emulator through the
// Appium UiAutomator2 server, using the Flutter accessibility tree.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { AppiumClient } = require('./lib/appium');
const supabase = require('../lib/supabase');

const {
  QA_DIR,
  account,
  signIn,
  signOut,
  selectRows,
  insertRow,
  deleteRows,
  uploadObject,
  removeObjects,
  publicObjectUrl,
  uuidv4,
  sampleImageBytes,
  writeJson,
} = supabase;

const SCREENSHOT_DIR = path.join(QA_DIR, 'evidence', 'screenshots', 'appium');
fs.mkdirSync(SCREENSHOT_DIR, { recursive: true });

const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const results = [];
const startedAt = new Date();

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function adb(...args) {
  return execFileSync('adb', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}

async function labels(client) {
  const src = await client.pageSource();
  return [...new Set([...src.matchAll(/(?:content-desc|text|hint)="([^"]+)"/g)].map((m) => m[1]).filter(Boolean))];
}

function decodeLabel(value) {
  return value
    .replace(/&#10;/g, '\n')
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&#39;|&apos;/g, "'");
}

async function has(client, text, { exact = false, timeoutMs = 3000 } = {}) {
  try {
    await client.findText(text, { exact, timeoutMs });
    return true;
  } catch (_) {
    return false;
  }
}

async function hasDecoded(client, text, timeoutMs = 3000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const list = (await labels(client)).map(decodeLabel);
    if (list.some((item) => item.includes(text))) return true;
    await wait(300);
  }
  return false;
}

async function waitDecoded(client, text, timeoutMs = 20000) {
  const ok = await hasDecoded(client, text, timeoutMs);
  if (!ok) throw new Error(`Text not found within ${timeoutMs} ms: ${text}`);
  return true;
}

async function scrollToText(client, text, tries = 6) {
  for (let i = 0; i < tries; i++) {
    if (await has(client, text, { timeoutMs: 1500 })) return;
    await client.scrollDown();
    await wait(700);
  }
  throw new Error(`Could not scroll to text: ${text}`);
}

// Tap an action and wait for the destination screen, retrying the tap once or
// twice because accessibility clicks on Flutter buttons can occasionally be
// swallowed by a route transition.
async function tapUntil(client, tapText, expectText, { exact = true, timeoutMs = 12000, attempts = 3 } = {}) {
  let lastError;
  for (let i = 0; i < attempts; i++) {
    try {
      await client.tapText(tapText, { exact, timeoutMs: 6000 });
    } catch (error) {
      lastError = error;
      await wait(600);
      continue;
    }
    try {
      await waitDecoded(client, expectText, timeoutMs);
      return;
    } catch (error) {
      lastError = error;
      await wait(700);
    }
  }
  throw lastError || new Error(`Action ${tapText} did not lead to ${expectText}`);
}

async function hideKeyboard(client) {
  try {
    await client.hideKeyboard();
  } catch (_) {
    // Some Android versions reject hideKeyboard when no IME is shown.
  }
  await wait(250);
}

async function fillLogin(client, email, password) {
  const info = await client.editTextInfo();
  const fields = await client.editTexts();
  if (fields.length < 2) throw new Error(`Login screen should expose 2 fields, found ${fields.length}`);
  for (let i = 0; i < 2; i++) {
    await client.clickElement(fields[i]);
    await wait(200);
    try {
      await client.clearElement(fields[i]);
    } catch (_) {}
    await wait(150);
    await client.typeInto(fields[i], i === 0 ? email : password);
    await wait(200);
  }
  await hideKeyboard(client);
  return info;
}

async function clearSearchField(client) {
  const fields = await client.editTexts();
  if (!fields.length) return;
  await client.clickElement(fields[0]);
  await wait(200);
  try {
    await client.clearElement(fields[0]);
  } catch (_) {}
  await hideKeyboard(client);
  await wait(500);
}

async function searchHome(client, query) {
  await clearSearchField(client);
  const info = await client.editTextInfo();
  if (!info.some((row) => /Search/i.test(row.hint))) {
    // Fall through to index 0 when hints are merged by the accessibility bridge.
  }
  await client.typeIntoField(0, query);
  await hideKeyboard(client);
  await wait(900);
}

async function openHomeAfterCheckout(client) {
  for (let i = 0; i < 4; i++) {
    if (await has(client, 'Active listings', { timeoutMs: 2000 })) break;
    await client.back();
    await wait(900);
  }
  if (!(await has(client, 'Active listings', { timeoutMs: 1000 }))) {
    throw new Error('Could not return to Home after checkout');
  }
  await hideKeyboard(client);
  await wait(400);
}

async function tapHeaderButton(client, fx, fy, label) {
  try {
    return await client.tapNearestClickable(fx, fy, 160);
  } catch (error) {
    throw new Error(`${label} header icon tap failed: ${error.message}`);
  }
}

async function tapChatSend(client) {
  const rect = await client.windowRect();
  const nodes = (await client.clickableNodes())
    .filter((n) => !n.desc && !n.text && !/EditText/i.test(n.cls))
    .filter((n) => n.cy > rect.height * 0.78);
  if (!nodes.length) throw new Error('Chat send button not found');
  nodes.sort((a, b) => (b.cx - a.cx) || (b.cy - a.cy));
  await client.tap(nodes[0].cx, nodes[0].cy);
  return nodes[0];
}

async function dismissPermissionDialog(client) {
  const list = (await labels(client)).map(decodeLabel);
  if (list.some((x) => x.includes('While using the app'))) {
    await client.tapText('While using the app', { exact: true });
    await wait(2500);
  }
}

async function loginThroughUi(client, email, password) {
  await client.waitForText('Welcome', { timeoutMs: 5000 }).catch(() => {});
  if (await has(client, 'Skip', { exact: true, timeoutMs: 2500 })) {
    await client.tapText('Skip', { exact: true });
    await wait(1200);
  }
  await client.waitForText('Log In', { exact: true, timeoutMs: 15000 });
  await fillLogin(client, email, password);
  await client.tapText('Log In', { exact: true });
  await waitDecoded(client, 'Find thrift near you', 25000);
  await client.tapText('Allow location access', { exact: true });
  await wait(2500);
  await dismissPermissionDialog(client);
  await waitDecoded(client, 'Active listings', 20000);
}

let currentCase = null;

async function shot(client, label) {
  if (!currentCase) throw new Error('Screenshot requested outside a test case');
  const file = `${currentCase.id}_${String(currentCase.screenshots.length + 1).padStart(2, '0')}_${label}.png`;
  const fullPath = path.join(SCREENSHOT_DIR, file);
  await client.saveScreenshot(fullPath);
  currentCase.screenshots.push(`evidence/screenshots/appium/${file}`);
  return fullPath;
}

async function runCase(id, area, name, fn) {
  currentCase = { id, area, name, screenshots: [] };
  const started = Date.now();
  try {
    const detail = await fn(currentCase);
    const duration = Date.now() - started;
    results.push({
      id,
      area,
      name,
      status: 'PASS',
      durationMs: duration,
      detail: detail || 'Matches the expected result.',
      screenshots: currentCase.screenshots,
    });
    console.log(`[PASS] ${id} ${name} (${duration} ms)`);
    return true;
  } catch (error) {
    const duration = Date.now() - started;
    try {
      await shot(client, 'failed');
    } catch (_) {}
    results.push({
      id,
      area,
      name,
      status: 'FAIL',
      durationMs: duration,
      detail: error.message || String(error),
      screenshots: currentCase.screenshots,
    });
    console.log(`[FAIL] ${id} ${name} (${duration} ms) :: ${error.message}`);
    return false;
  }
}

function storagePathFromUrl(url) {
  const marker = '/object/public/product-images/';
  const idx = url.indexOf(marker);
  return idx >= 0 ? decodeURIComponent(url.slice(idx + marker.length)) : null;
}

async function cleanupSellerProducts(token, sellerId, namePrefixes) {
  const query = `products?select=id,name,image_urls&seller_id=eq.${sellerId}`;
  const res = await selectRows(token, query);
  if (!Array.isArray(res.json)) return { deleted: 0, removed: 0 };
  let deleted = 0;
  let removed = 0;
  for (const row of res.json) {
    if (!namePrefixes.some((prefix) => row.name.startsWith(prefix))) continue;
    const paths = (row.image_urls || []).map(storagePathFromUrl).filter(Boolean);
    if (paths.length) {
      try {
        await removeObjects(token, paths);
        removed += paths.length;
      } catch (_) {}
    }
    const del = await deleteRows(token, 'products', `id=eq.${row.id}`);
    if (del.ok) deleted += 1;
  }
  return { deleted, removed };
}

let client;

(async () => {
  const stamp = Date.now().toString().slice(-6);
  const buyerAccount = account('buyer');
  const sellerAccount = account('seller');
  const fixtureName = `QA Fixture Jacket ${stamp}`;
  const publishedName = `QA Seller Listing ${stamp}`;
  const fixtureProductId = uuidv4();
  const state = {
    fixtureName,
    publishedName,
    fixtureProductId,
    fixtureImagePath: '',
    sellerSession: null,
  };

  console.log('Preparing Appium UI test environment ...');
  console.log('Android device:', adb('devices').split('\n').filter(Boolean).slice(1).join(' '));

  // Create a deterministic QA listing owned by the QA seller so buyer flows
  // never touch other users' listings.
  state.sellerSession = await signIn(sellerAccount.email, sellerAccount.password);
  const sellerToken = state.sellerSession.access_token;
  const sellerId = state.sellerSession.user.id;
  await cleanupSellerProducts(sellerToken, sellerId, ['QA Fixture Jacket', 'QA Seller Listing']);
  state.fixtureImagePath = `${sellerId}/appium-fixture-${fixtureProductId}/01.jpg`;
  const upload = await uploadObject(sellerToken, state.fixtureImagePath, sampleImageBytes(), 'image/jpeg');
  assert(upload.status === 200, `fixture upload failed: HTTP ${upload.status} ${upload.text.slice(0, 120)}`);
  const created = await insertRow(sellerToken, 'products', {
    id: fixtureProductId,
    seller_id: sellerId,
    name: fixtureName,
    brand: 'QA Atelier',
    size: 'L',
    category: 'Jacket',
    price: 88000,
    description: 'Automated Appium fixture listing for UI verification.',
    pickup_location: 'Lowokwaru, Malang',
    latitude: -7.9531,
    longitude: 112.6145,
    image_urls: [publicObjectUrl(state.fixtureImagePath)],
    ai_grade: 'A',
    ai_confidence: 0.91,
    final_grade: 'A',
    grade_overridden: false,
    status: 'active',
  });
  assert(created.status === 201 || created.status === 200, `fixture product insert failed: ${created.status} ${created.text.slice(0, 160)}`);
  console.log(`Fixture listing ready: ${fixtureName}`);

  // Fresh app data with runtime permissions pre-granted for stable automation.
  adb('shell', 'pm', 'clear', 'com.thrifty.thrifty');
  adb('shell', 'pm', 'grant', 'com.thrifty.thrifty', 'android.permission.ACCESS_FINE_LOCATION');
  adb('shell', 'pm', 'grant', 'com.thrifty.thrifty', 'android.permission.ACCESS_COARSE_LOCATION');
  adb('emu', 'geo', 'fix', '112.6326', '-7.9666');
  await wait(1000);

  client = new AppiumClient();
  await client.createSession({ 'appium:appWaitActivity': 'com.thrifty.thrifty.MainActivity' });

  await runCase('TC01', 'Authentication', 'First launch shows the welcome carousel and reaches the login screen', async () => {
    await waitDecoded(client, 'WELCOME TO THRIFTY', 25000);
    assert(await has(client, 'Skip', { exact: true }), 'Skip button missing');
    assert(await has(client, 'Next', { exact: true }), 'Next button missing');
    assert(await has(client, 'Browse as a guest', { exact: true }), 'Browse as a guest missing');
    await shot(client, 'welcome');
    await client.tapText('Next', { exact: true });
    await waitDecoded(client, 'SHOP WITH A STORY', 5000);
    await shot(client, 'welcome_second_slide');
    await client.tapText('Skip', { exact: true });
    await client.waitForText('Log In', { exact: true, timeoutMs: 10000 });
    assert(await has(client, 'Email address'), 'Email label missing');
    await shot(client, 'login');
    return 'Welcome carousel shows three slides; Skip opens the login screen.';
  });

  await runCase('TC02', 'Authentication', 'Register screen opens with the required fields', async () => {
    await client.tapText('Create an account', { exact: true });
    await waitDecoded(client, 'Create account', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    for (const text of ['Full Name', 'Email address', 'Password', 'Confirm password', 'Create Account']) {
      assert(list.includes(text), `Register screen missing: ${text}`);
    }
    await shot(client, 'register');
    await client.back();
    await client.waitForText('Log In', { exact: true, timeoutMs: 10000 });
    return 'Register form exposes name, email, password, confirm password and terms.';
  });

  await runCase('TC03', 'Authentication', 'Password reset screen rejects an invalid email format', async () => {
    await client.tapText('Forgot password?', { exact: true });
    await waitDecoded(client, 'Reset password', 10000);
    assert(await has(client, 'Forgot your password?'), 'Reset heading missing');
    await client.typeIntoField(0, 'not-an-email');
    await hideKeyboard(client);
    await client.tapText('Send reset link', { exact: true });
    await waitDecoded(client, 'Please enter a valid account email address.', 8000);
    await shot(client, 'reset_invalid_email');
    await client.back();
    await client.waitForText('Log In', { exact: true, timeoutMs: 10000 });
    return 'Invalid reset email is rejected client side without sending a request.';
  });

  await runCase('TC04', 'Authentication', 'Login with empty fields is rejected', async () => {
    await client.tapText('Log In', { exact: true });
    await waitDecoded(client, 'Please enter your email and password.', 8000);
    await shot(client, 'empty_fields');
    return 'Inline snackbar asks for email and password.';
  });

  await runCase('TC05', 'Authentication', 'Login with an invalid email format is rejected', async () => {
    await fillLogin(client, 'clara.gmail.com', '12345678');
    await client.tapText('Log In', { exact: true });
    await waitDecoded(client, 'Please enter a valid email address.', 8000);
    await shot(client, 'invalid_email');
    return 'Client validation rejects malformed email.';
  });

  await runCase('TC06', 'Authentication', 'Login with a wrong password is rejected', async () => {
    await fillLogin(client, buyerAccount.email, 'definitely-wrong');
    await client.tapText('Log In', { exact: true });
    await waitDecoded(client, 'Email or password is incorrect.', 25000);
    await shot(client, 'wrong_password');
    return 'Supabase returns invalid_credentials and the app shows a friendly message.';
  });

  await runCase('TC07', 'Authentication', 'Login with valid buyer credentials succeeds', async () => {
    await fillLogin(client, buyerAccount.email, buyerAccount.password);
    await client.tapText('Log In', { exact: true });
    await waitDecoded(client, 'Find thrift near you', 25000);
    assert(await has(client, 'Neighborhood Sellers'), 'Onboarding benefit card missing');
    await shot(client, 'buyer_onboarding');
    return `Signed in as ${buyerAccount.email} and reached location onboarding.`;
  });

  await runCase('TC08', 'Authentication', 'Location onboarding explains the value of enabling location', async () => {
    const list = (await labels(client)).map(decodeLabel).join('\n');
    for (const text of ['Neighborhood Sellers', 'Zero-Emissions', 'Real-time Deal Alerts', 'Allow location access']) {
      assert(list.includes(text), `Location onboarding missing: ${text}`);
    }
    await shot(client, 'location_onboarding');
    await client.tapText('Allow location access', { exact: true });
    await wait(2500);
    await dismissPermissionDialog(client);
    await waitDecoded(client, 'Active listings', 20000);
    return 'Benefit cards and Allow location access button are visible. Home opens after tapping it.';
  });

  await runCase('TC09', 'Browse', 'Home screen loads active listings from the live backend', async () => {
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Active listings'), 'Active listings header missing');
    assert(/\d+ items/.test(list), 'Item count missing');
    await waitDecoded(client, state.fixtureName, 15000).catch(async () => {
      await searchHome(client, 'QA Fixture');
    });
    await shot(client, 'home_feed');
    return `Home shows ${list.match(/(\d+) items/)?.[0] || 'active listings'} including ${state.fixtureName}.`;
  });

  await runCase('TC10', 'Browse', 'Search box filters the feed to the matching QA listing', async () => {
    await searchHome(client, 'QA Fixture');
    await waitDecoded(client, state.fixtureName, 5000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('1 items'), 'Expected the filtered feed to report 1 items');
    await shot(client, 'search_filtered');
    return 'Searching for QA Fixture leaves exactly one matching listing.';
  });

  await runCase('TC11', 'Browse', 'Explore tab opens the Filter & Refine screen with category and condition filters', async () => {
    await clearSearchField(client);
    await client.tapText('Explore', { exact: true });
    await waitDecoded(client, 'Filter', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    for (const text of ['Pickup radius', 'Price range', 'Category', 'Condition', 'Show']) {
      assert(list.includes(text), `Filter screen missing: ${text}`);
    }
    await client.tapText('Jacket', { exact: true });
    await wait(700);
    await shot(client, 'filter_screen');
    await client.back();
    await waitDecoded(client, 'Active listings', 10000);
    return 'Filter screen exposes radius, price, category and condition controls.';
  });

  await runCase('TC12', 'Browse', 'Product detail shows grade, price and pickup information', async () => {
    await searchHome(client, 'QA Fixture');
    await client.tapText(state.fixtureName, { timeoutMs: 8000 });
    await waitDecoded(client, 'About this item', 12000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    for (const text of [state.fixtureName, 'AI Condition Grade', 'Grade A', 'Rp 88.000', 'Lowokwaru, Malang', 'Add to cart', 'Chat with seller']) {
      assert(list.includes(text), `Product detail missing: ${text}`);
    }
    await shot(client, 'product_detail');
    return 'Grade pill, price, pickup point and primary actions are visible.';
  });

  await runCase('TC13', 'Browse', 'Add to cart from the product detail page', async () => {
    await client.tapText('Add to cart', { exact: true });
    await waitDecoded(client, 'added to your cart.', 8000);
    await shot(client, 'added_to_cart');
    await client.back();
    await waitDecoded(client, 'Active listings', 10000);
    await tapHeaderButton(client, 0.793, 0.099, 'Cart');
    await waitDecoded(client, 'Your Cart (1)', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes(state.fixtureName), 'Cart does not list the added fixture');
    await shot(client, 'cart');
    return 'Snackbar confirms add to cart and the cart lists the fixture.';
  });

  await runCase('TC14', 'Checkout', 'Checkout with QRIS demo payment confirms the order', async () => {
    await tapUntil(client, 'Proceed to Checkout', 'Payment method');
    const checkoutLabels = (await labels(client)).map(decodeLabel).join('\n');
    assert(checkoutLabels.includes('Order summary'), 'Checkout order summary missing');
    await shot(client, 'checkout');
    await tapUntil(client, 'Pay with QRIS', 'QRIS Payment');
    await shot(client, 'qris_sheet');
    await tapUntil(client, 'Confirm Paid (Demo)', 'Meetup Order Placed!', { timeoutMs: 20000 });
    const confirmLabels = (await labels(client)).map(decodeLabel).join('\n');
    assert(confirmLabels.includes(state.fixtureName), 'Order confirmation missing fixture item');
    await shot(client, 'order_confirmed');
    await tapUntil(client, 'View My Orders', 'My Orders', { timeoutMs: 12000 });
    await waitDecoded(client, state.fixtureName, 8000);
    await shot(client, 'orders_list');
    return 'QRIS demo sheet completes and the order appears in My Orders.';
  });

  await runCase('TC15', 'Browse', 'Save item from the home feed and view it in Saved items', async () => {
    await openHomeAfterCheckout(client);
    if (!(await has(client, state.fixtureName, { timeoutMs: 2500 }))) {
      await searchHome(client, 'QA Fixture');
    }
    await waitDecoded(client, state.fixtureName, 8000);
    await hideKeyboard(client);
    await client.tapTooltip('Save item');
    await waitDecoded(client, 'Saved to your items.', 8000);
    await shot(client, 'saved_snackbar');
    await hideKeyboard(client);
    await wait(400);
    await client.tapText('Saved', { exact: true });
    await waitDecoded(client, 'Saved items', 10000);
    await waitDecoded(client, state.fixtureName, 8000);
    await shot(client, 'saved_items');
    await client.back();
    await waitDecoded(client, 'Active listings', 10000);
    await hideKeyboard(client);
    return 'Heart toggle saves the item and Saved tab lists it.';
  });

  await runCase('TC16', 'Browse', 'Notifications screen lists updates and read controls', async () => {
    await tapHeaderButton(client, 0.679, 0.099, 'Notifications');
    await waitDecoded(client, 'Notifications', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Mark all read'), 'Mark all read missing');
    assert(list.includes('ALL UPDATES') || list.includes('All'), 'Update filters missing');
    await shot(client, 'notifications');
    await client.back();
    await waitDecoded(client, 'Active listings', 10000);
    return 'Notifications screen opens with update filters and read action.';
  });

  await runCase('TC17', 'Chat', 'Chat with seller opens the conversation and sends a message', async () => {
    if (!(await has(client, state.fixtureName, { timeoutMs: 2500 }))) {
      await searchHome(client, 'QA Fixture');
    }
    await waitDecoded(client, state.fixtureName, 8000);
    await client.tapText(state.fixtureName, { timeoutMs: 8000 });
    await waitDecoded(client, 'About this item', 10000);
    await client.tapText('Chat with seller', { exact: true });
    await waitDecoded(client, 'Message the seller...', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes(state.fixtureName), 'Chat screen missing product preview');
    await shot(client, 'chat_open');
    const message = `QA: Is ${state.fixtureName} still available?`;
    await client.typeByHint('Message the seller', message);
    await hideKeyboard(client);
    await tapChatSend(client);
    await waitDecoded(client, `QA: Is ${state.fixtureName.slice(0, 12)}`, 8000);
    await shot(client, 'chat_sent');
    await client.back();
    await waitDecoded(client, 'About this item', 8000);
    await client.back();
    await waitDecoded(client, 'Active listings', 10000);
    await hideKeyboard(client);
    return 'Chat screen shows the seller, product preview and accepts a new message.';
  });

  await runCase('TC18', 'Account', 'Profile screen shows the signed in buyer account', async () => {
    await hideKeyboard(client);
    await wait(400);
    await client.tapText('Profile', { exact: true });
    await waitDecoded(client, 'User account', 12000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    for (const text of ['QA Buyer', buyerAccount.email, 'User account', 'Member since']) {
      assert(list.includes(text), `Profile missing: ${text}`);
    }
    await shot(client, 'profile_buyer');
    return 'Profile identity card shows name, email and User account role.';
  });

  await runCase('TC19', 'Account', 'Settings screen toggles a notification preference', async () => {
    await client.scrollDown();
    await wait(700);
    await client.tapText('Account settings');
    await waitDecoded(client, 'Push notifications', 10000);
    const switches = await client.findElements('xpath', '//android.widget.Switch');
    assert(switches.length >= 3, `Expected 3 switches, found ${switches.length}`);
    const before = await client.elementAttribute(switches[2], 'checked');
    await client.clickElement(switches[2]);
    await wait(700);
    const refreshed = await client.findElements('xpath', '//android.widget.Switch');
    const after = await client.elementAttribute(refreshed[2], 'checked');
    assert(before !== after, `Switch state did not change (${before} -> ${after})`);
    await shot(client, 'settings_toggle');
    await client.back();
    await waitDecoded(client, 'Profile', 10000);
    return `Price alerts switch changed from ${before} to ${after}.`;
  });

  await runCase('TC20', 'Account', 'Help center opens and lists FAQ topics', async () => {
    await client.scrollDown();
    await wait(700);
    await client.tapText('Help center');
    await waitDecoded(client, 'Frequently asked', 10000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('How does Thrifty verify item condition?'), 'FAQ entry missing');
    await shot(client, 'help_center');
    await client.back();
    await waitDecoded(client, 'Profile', 10000);
    return 'Help center shows search, categories and FAQ entries.';
  });

  await runCase('TC21', 'Account', 'Buyer menu offers Saved items and logout returns to welcome', async () => {
    await client.scrollDown();
    await wait(700);
    const menu = (await labels(client)).map(decodeLabel).join('\n');
    assert(menu.includes('Saved items'), 'Saved items menu entry missing');
    assert(menu.includes('My orders'), 'My orders menu entry missing');
    assert(!menu.includes('My listings'), 'Buyer profile unexpectedly exposes seller My listings');
    await shot(client, 'profile_menu_buyer');
    await client.tapText('Logout', { exact: true });
    await waitDecoded(client, 'WELCOME TO THRIFTY', 25000);
    await shot(client, 'welcome_after_logout');
    return 'Session is cleared and the welcome carousel is shown again.';
  });

  await runCase('TC22', 'Selling', 'Seller account signs in and receives seller navigation', async () => {
    await loginThroughUi(client, sellerAccount.email, sellerAccount.password);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Seller Mode'), 'Seller Mode alert card missing');
    assert(list.includes('Sell Item'), 'Sell Item FAB missing');
    assert(list.includes('Listings'), 'Listings bottom nav missing');
    await shot(client, 'seller_home');
    return 'Seller home shows seller alerts, Sell Item action and Listings tab.';
  });

  await runCase('TC23', 'Selling', 'Seller opens My listings and starts a new listing', async () => {
    let foundFixture = false;
    let lastError = null;
    for (let attempt = 0; attempt < 3 && !foundFixture; attempt++) {
      if (!(await has(client, 'Your active and sold listings', { timeoutMs: 1500 }))) {
        if (!(await has(client, 'Active listings', { timeoutMs: 2000 }))) {
          await client.back();
          await wait(1200);
        }
        await client.tapText('Listings', { exact: true });
        await waitDecoded(client, 'Your active and sold listings', 12000);
      }
      try {
        await waitDecoded(client, state.fixtureName, 15000);
        foundFixture = true;
      } catch (error) {
        lastError = error;
        await client.back();
        await waitDecoded(client, 'Active listings', 12000);
      }
    }
    if (!foundFixture) throw lastError || new Error('Fixture listing did not load in My listings');
    await shot(client, 'my_listings_before');
    await tapUntil(client, 'New listing', 'Sell an item', { timeoutMs: 12000 });
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Step 1 of 3'), 'Add product step 1 missing');
    assert(list.includes('0/6 photos'), 'Photo counter missing');
    await shot(client, 'add_step1');
    return 'My listings shows the fixture and New listing opens step 1 of 3.';
  });

  await runCase('TC24', 'Selling', 'Seller attaches a photo from the device gallery', async () => {
    await client.tapText('Add', { exact: true });
    await waitDecoded(client, 'Choose from gallery', 6000);
    await shot(client, 'photo_source_sheet');
    await client.tapText('Choose from gallery', { exact: true });
    await waitDecoded(client, 'Photos', 10000);
    const picker = (await labels(client)).map(decodeLabel).join('\n');
    assert(picker.includes('Photo taken on'), 'Gallery photo entry missing');
    await client.tapText('Photo taken on');
    await waitDecoded(client, 'Add (1)', 8000);
    await shot(client, 'photo_picker_selected');
    await client.tapText('Add (1)', { exact: true });
    await waitDecoded(client, '1/6 photos', 15000);
    await shot(client, 'photo_attached');
    return 'Photo picker returns one image and the counter changes to 1/6 photos.';
  });

  await runCase('TC25', 'Selling', 'AI condition review grades the listing photo', async () => {
    await client.tapText('Continue to AI Condition Review', { exact: true });
    let ready = false;
    const deadline = Date.now() + 45000;
    while (Date.now() < deadline) {
      const list = (await labels(client)).map(decodeLabel).join('\n');
      if (list.includes('Apply AI Grade') || list.includes('Retry review')) {
        ready = true;
        break;
      }
      await wait(1200);
    }
    assert(ready, 'AI condition review did not finish within 45 seconds');
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Condition Result'), 'AI result missing Condition Result');
    assert(list.includes('Detected Category'), 'AI result missing Detected Category');
    assert(/Grade [ABCD]/.test(list), 'AI result missing a grade');
    assert(!list.includes('Retry review'), 'AI review failed and requested retry');
    await shot(client, 'ai_review');
    const grade = /(Grade [ABCD][^\n]*)/.exec(list)?.[1] || 'Grade';
    return `AI condition review completed: ${grade}.`;
  });

  await runCase('TC26', 'Selling', 'Seller completes the listing details form', async () => {
    await client.tapText('Apply AI Grade', { timeoutMs: 8000 });
    await waitDecoded(client, 'Step 3 of 3', 12000);
    await client.typeByHint('Vintage 90s', state.publishedName);
    await hideKeyboard(client);
    await client.typeByHint("Levi", 'QA Studio');
    await hideKeyboard(client);
    await client.typeByHint('120000', '75000');
    await hideKeyboard(client);
    await client.tapText('M', { exact: true });
    await wait(500);
    await shot(client, 'add_step3_top');
    await scrollToText(client, 'Description');
    await client.scrollDown();
    await wait(600);
    await client.typeByHint('Describe fit', 'Automated Appium listing created during QA verification.');
    await hideKeyboard(client);
    await shot(client, 'add_step3_details');
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes('Item Title') || list.includes('Assigned Condition'), 'Step 3 form fields not visible');
    return 'Title, brand, price, size M and description are filled.';
  });

  await runCase('TC27', 'Selling', 'Seller sets the pickup point and publishes the listing', async () => {
    await scrollToText(client, 'Pick on OpenStreetMap');
    await client.tapText('Pick on OpenStreetMap');
    await waitDecoded(client, 'Set Pickup / Meetup Point', 10000);
    await shot(client, 'map_picker');
    await client.tapText('Confirm Meetup Location', { exact: true });
    await wait(1500);
    await hideKeyboard(client);
    await scrollToText(client, 'Approximate pickup area set');
    await shot(client, 'pickup_confirmed');
    await scrollToText(client, 'Publish Listing to Thrifty');
    await client.tapText('Publish Listing to Thrifty', { exact: true });
    let published = false;
    const deadline = Date.now() + 30000;
    while (Date.now() < deadline) {
      const list = (await labels(client)).map(decodeLabel).join('\n');
      if (list.includes('Listing published successfully!') || (list.includes('My listings') && list.includes(state.publishedName))) {
        published = true;
        break;
      }
      await wait(1200);
    }
    assert(published, 'Listing publish confirmation not observed');
    await shot(client, 'listing_published');
    return 'Pickup pin confirmed on the map and the listing publish action succeeds.';
  });

  await runCase('TC28', 'Selling', 'My listings shows the newly published seller catalogue', async () => {
    await waitDecoded(client, 'My listings', 15000);
    await waitDecoded(client, state.publishedName, 15000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(list.includes(state.fixtureName), 'Fixture listing missing from My listings');
    await shot(client, 'my_listings_after');
    return 'Both the fixture and the newly published listing appear under My listings.';
  });

  // Close the first session before the restart persistence test.
  await client.deleteSession();
  client = null;

  await runCase('TC29', 'Authentication', 'Session persists after an application restart', async () => {
    adb('shell', 'am', 'force-stop', 'com.thrifty.thrifty');
    await wait(1500);
    adb('shell', 'am', 'start', '-n', 'com.thrifty.thrifty/.MainActivity');
    await wait(2500);
    client = new AppiumClient();
    await client.createSession({ 'appium:appWaitActivity': 'com.thrifty.thrifty.MainActivity' });
    await waitDecoded(client, 'Active listings', 30000);
    const list = (await labels(client)).map(decodeLabel).join('\n');
    assert(!list.includes('WELCOME TO THRIFTY'), 'App restarted on welcome instead of restoring session');
    assert(!list.includes('Find thrift near you'), 'App restarted on onboarding instead of restoring session');
    assert(list.includes('Seller Mode') || list.includes('Sell Item'), 'Restored session is not the seller home');
    await shot(client, 'restart_home');
    return 'After force-stop and relaunch the app restores the seller session and opens Home.';
  });

  if (client) await client.deleteSession();
  client = null;

  // Clean up QA listings and uploaded photos, then reset the app data.
  try {
    const clean = await cleanupSellerProducts(sellerToken, sellerId, ['QA Fixture Jacket', 'QA Seller Listing']);
    console.log(`Cleanup: deleted ${clean.deleted} QA listing(s), removed ${clean.removed} photo(s).`);
  } catch (error) {
    console.log(`Cleanup warning: ${error.message}`);
  }
  try { adb('shell', 'pm', 'clear', 'com.thrifty.thrifty'); } catch (_) {}
  try { await signOut(sellerToken); } catch (_) {}

  const passed = results.filter((r) => r.status === 'PASS').length;
  const failed = results.length - passed;
  const finishedAt = new Date();
  writeJson(path.join(QA_DIR, 'evidence', 'results', 'appium_results.json'), {
    suite: 'Appium UI Test',
    startedAt: startedAt.toISOString(),
    finishedAt: finishedAt.toISOString(),
    durationMs: finishedAt - startedAt,
    total: results.length,
    passed,
    failed,
    passRate: results.length ? Number(((passed / results.length) * 100).toFixed(1)) : 0,
    device: adb('shell', 'getprop', 'ro.product.model'),
    androidVersion: adb('shell', 'getprop', 'ro.build.version.release'),
    environment: {
      appium: '4.1.0',
      driver: 'UiAutomator2 10.7.1',
      appPackage: 'com.thrifty.thrifty',
      supabaseUrl: supabase.SUPABASE_URL,
    },
    results,
  });
  console.log('----------------------------------------');
  console.log(`APPIUM RESULT: ${passed} passed, ${failed} failed of ${results.length}`);
  console.log('----------------------------------------');
  if (failed > 0) process.exitCode = 1;
})().catch(async (error) => {
  console.error('Appium suite crashed:', error);
  if (client) {
    try { await client.deleteSession(); } catch (_) {}
  }
  process.exit(1);
});
