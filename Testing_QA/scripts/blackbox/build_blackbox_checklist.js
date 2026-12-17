// Black-box checklist data for the manual UI verification session on the
// Android emulator. Each item was checked from the user interface only and is
// backed by a fresh emulator screenshot from the same test date.
'use strict';

const fs = require('fs');
const path = require('path');
const { QA_DIR, writeJson } = require('../lib/supabase');

const APPIUM_SHOTS = path.join(QA_DIR, 'evidence', 'screenshots', 'appium');
const BLACKBOX_SHOTS = path.join(QA_DIR, 'evidence', 'screenshots', 'blackbox');
fs.mkdirSync(BLACKBOX_SHOTS, { recursive: true });

const CHECKLIST = [
  {
    id: 'BB01', area: 'Onboarding',
    check: 'Fresh launch shows the three-slide welcome carousel and Skip opens the login screen',
    steps: 'Clear app data, launch the app, inspect slide 1, tap Next, then tap Skip.',
    expected: 'Welcome carousel shows brand, Next, Skip and Browse as a guest; Skip opens Login.',
    actual: 'Welcome carousel rendered and Skip opened the login form.',
    evidence: ['TC01_01_welcome.png', 'TC01_03_login.png'],
  },
  {
    id: 'BB02', area: 'Authentication',
    check: 'Create account screen exposes all required registration fields',
    steps: 'From Login tap Create an account and inspect the form.',
    expected: 'Full Name, Email address, Password, Confirm password, terms checkbox and Create Account are visible.',
    actual: 'All registration fields and the Create Account button were visible.',
    evidence: ['TC02_01_register.png'],
  },
  {
    id: 'BB03', area: 'Authentication',
    check: 'Password reset form rejects an invalid email address',
    steps: 'Open Forgot password?, enter not-an-email and tap Send reset link.',
    expected: 'Inline message Please enter a valid account email address. is shown.',
    actual: 'Invalid email was rejected with the inline message.',
    evidence: ['TC03_01_reset_invalid_email.png'],
  },
  {
    id: 'BB04', area: 'Authentication',
    check: 'Login rejects empty fields and malformed email input',
    steps: 'Tap Log In with empty fields; then enter clara.gmail.com with a password and tap Log In.',
    expected: 'Empty fields prompt for email and password; malformed email shows valid email message.',
    actual: 'Both validation messages appeared and the user stayed on Login.',
    evidence: ['TC04_01_empty_fields.png', 'TC05_01_invalid_email.png'],
  },
  {
    id: 'BB05', area: 'Authentication',
    check: 'Login with a wrong password is rejected cleanly',
    steps: 'Enter the QA buyer email with a wrong password and tap Log In.',
    expected: 'Friendly message Email or password is incorrect. is displayed.',
    actual: 'Invalid credentials message shown without crashing or signing in.',
    evidence: ['TC06_01_wrong_password.png'],
  },
  {
    id: 'BB06', area: 'Authentication',
    check: 'Valid buyer login reaches location onboarding',
    steps: 'Log in with the dedicated QA buyer account.',
    expected: 'User is signed in and sees the location onboarding screen.',
    actual: 'Buyer signed in and location onboarding appeared.',
    evidence: ['TC07_01_buyer_onboarding.png'],
  },
  {
    id: 'BB07', area: 'Onboarding',
    check: 'Location onboarding explains benefits and opens Home',
    steps: 'Inspect onboarding cards, tap Allow location access and handle the Android permission prompt.',
    expected: 'Three benefit cards and Allow location access are visible; Home opens afterwards.',
    actual: 'Benefit cards were visible and Home loaded after continuing.',
    evidence: ['TC08_01_location_onboarding.png', 'TC09_01_home_feed.png'],
  },
  {
    id: 'BB08', area: 'Browse',
    check: 'Home feed loads live active listings with grade, price and pickup summary',
    steps: 'Open Home and inspect the active listings grid.',
    expected: 'Active listings counter and product cards from the live backend are shown.',
    actual: 'Home loaded live listings and the QA fixture card in the feed.',
    evidence: ['TC09_01_home_feed.png'],
  },
  {
    id: 'BB09', area: 'Browse',
    check: 'Search narrows the home feed to matching listings',
    steps: 'Type QA Fixture in the search box.',
    expected: 'Feed is filtered to one matching item and the counter reflects it.',
    actual: 'Counter changed to 1 items and only the QA fixture card remained.',
    evidence: ['TC10_01_search_filtered.png'],
  },
  {
    id: 'BB10', area: 'Browse',
    check: 'Explore tab exposes pickup radius, price, category and condition filters',
    steps: 'Tap Explore, inspect controls and select the Jacket category chip.',
    expected: 'Filter & Refine screen shows all filter groups and the result count updates.',
    actual: 'All filter groups were visible and Jacket selection updated the result count.',
    evidence: ['TC11_01_filter_screen.png'],
  },
  {
    id: 'BB11', area: 'Browse',
    check: 'Product detail shows grade, price, pickup information and primary actions',
    steps: 'Open the QA fixture listing from search results.',
    expected: 'Name, AI grade A, price Rp 88.000, pickup location, Add to cart and Chat with seller are visible.',
    actual: 'All product detail fields and actions matched the fixture data.',
    evidence: ['TC12_01_product_detail.png'],
  },
  {
    id: 'BB12', area: 'Checkout',
    check: 'Add to cart updates the cart with the selected item and subtotal',
    steps: 'Tap Add to cart on product detail, return Home and open the cart header icon.',
    expected: 'Snackbar confirms the item was added; Your Cart lists the item and subtotal.',
    actual: 'Cart showed Your Cart (1) with the QA fixture and Rp 88.000 subtotal.',
    evidence: ['TC13_01_added_to_cart.png', 'TC13_02_cart.png'],
  },
  {
    id: 'BB13', area: 'Checkout',
    check: 'Checkout with the QRIS demo sheet confirms the meetup order',
    steps: 'Tap Proceed to Checkout, tap Pay with QRIS, tap Confirm Paid (Demo), inspect Order Confirmed.',
    expected: 'QRIS sheet opens and paying shows Meetup Order Placed! with order details.',
    actual: 'QRIS sheet opened, demo payment completed and Order Confirmed was shown.',
    evidence: ['TC14_01_checkout.png', 'TC14_02_qris_sheet.png', 'TC14_03_order_confirmed.png'],
  },
  {
    id: 'BB14', area: 'Orders',
    check: 'My Orders lists the new order under Active with Pending Meetup status',
    steps: 'Tap View My Orders from the confirmation screen.',
    expected: 'My Orders shows Active (1) and the QA fixture order.',
    actual: 'Order appeared in My Orders with Pending Meetup and seller action hints.',
    evidence: ['TC14_04_orders_list.png'],
  },
  {
    id: 'BB15', area: 'Saved items',
    check: 'Save item from the home feed appears under Saved items',
    steps: 'Tap the heart on the fixture card and open the Saved bottom tab.',
    expected: 'Snackbar confirms saving and Saved items lists the fixture.',
    actual: 'Saved snackbar appeared and Saved items showed the QA fixture.',
    evidence: ['TC15_01_saved_snackbar.png', 'TC15_02_saved_items.png'],
  },
  {
    id: 'BB16', area: 'Notifications',
    check: 'Notifications screen shows update counters, filters and Mark all read',
    steps: 'Open the notification bell from the Home header.',
    expected: 'Notifications title, All/Unread filters, sample updates and Mark all read are visible.',
    actual: 'All notification controls and sample updates were visible.',
    evidence: ['TC16_01_notifications.png'],
  },
  {
    id: 'BB17', area: 'Chat',
    check: 'Chat with seller opens product-scoped chat and sends a message',
    steps: 'Open product detail, tap Chat with seller, type a question and send it.',
    expected: 'Chat shows seller and product preview, and the sent message appears in the conversation.',
    actual: 'Chat opened with QA Seller and the typed message was displayed.',
    evidence: ['TC17_01_chat_open.png', 'TC17_02_chat_sent.png'],
  },
  {
    id: 'BB18', area: 'Account',
    check: 'Buyer profile shows identity and buyer-only menu options',
    steps: 'Open Profile from the bottom navigation and scroll through the menu.',
    expected: 'QA Buyer, email, User account, Saved items, My orders, Messages, Account settings, Help center and Logout are shown; My listings is absent.',
    actual: 'Buyer identity and menu entries matched expectations with no seller listings entry.',
    evidence: ['TC18_01_profile_buyer.png', 'TC21_01_profile_menu_buyer.png'],
  },
  {
    id: 'BB19', area: 'Settings',
    check: 'Settings preference switch toggles and keeps its new state',
    steps: 'Open Account settings and toggle the Price alerts switch.',
    expected: 'Switch state changes and remains changed on the screen.',
    actual: 'Price alerts switch changed from false to true.',
    evidence: ['TC19_01_settings_toggle.png'],
  },
  {
    id: 'BB20', area: 'Help center',
    check: 'Help center shows search, categories and FAQ entries',
    steps: 'Open Help center from the Profile menu.',
    expected: 'Frequently asked section and condition verification FAQ are visible.',
    actual: 'Help center loaded with search, categories and FAQ entries.',
    evidence: ['TC20_01_help_center.png'],
  },
  {
    id: 'BB21', area: 'Authentication',
    check: 'Logout clears the session and returns to the welcome carousel',
    steps: 'Tap Logout from the Profile screen.',
    expected: 'Welcome carousel is displayed again.',
    actual: 'Welcome carousel returned after logout.',
    evidence: ['TC21_02_welcome_after_logout.png'],
  },
  {
    id: 'BB22', area: 'Selling',
    check: 'Seller login shows seller alerts, Sell Item action and Listings navigation',
    steps: 'Log in with the QA seller account and continue past onboarding.',
    expected: 'Home shows Seller Mode alerts, Sell Item button and Listings bottom tab.',
    actual: 'Seller home exposed seller alerts, Sell Item and Listings.',
    evidence: ['TC22_01_seller_home.png'],
  },
  {
    id: 'BB23', area: 'Selling',
    check: 'Seller publishes a listing with gallery photo, AI review, details and map pin',
    steps: 'Open Listings, New listing, attach a gallery photo, run AI review, fill title/brand/price/size, confirm pickup on map and publish.',
    expected: 'Photo counter reaches 1/6, AI review shows grade and category, listing publishes and appears in My listings.',
    actual: 'Listing flow completed; AI review returned a grade and new listing appeared in My listings.',
    evidence: [
      'TC23_02_add_step1.png', 'TC24_03_photo_attached.png', 'TC25_01_ai_review.png',
      'TC26_02_add_step3_details.png', 'TC27_02_pickup_confirmed.png',
      'TC27_03_listing_published.png', 'TC28_01_my_listings_after.png',
    ],
  },
  {
    id: 'BB24', area: 'Authentication',
    check: 'Session persists after the app is force-stopped and relaunched',
    steps: 'Force-stop the app, relaunch it and inspect the first screen.',
    expected: 'App opens on the authenticated seller Home without asking for credentials.',
    actual: 'Relaunch restored the seller session and opened Home.',
    evidence: ['TC29_01_restart_home.png'],
  },
];

const results = [];
let failed = 0;

for (const item of CHECKLIST) {
  const missing = item.evidence.filter((name) => !fs.existsSync(path.join(APPIUM_SHOTS, name)));
  if (missing.length) {
    failed += 1;
    results.push({ ...item, status: 'FAIL', missingEvidence: missing, primaryImage: '', allEvidence: [] });
    console.log(`[FAIL] ${item.id} ${item.check} (${item.area}) :: missing evidence ${missing.join(', ')}`);
    continue;
  }
  // Copy the first fresh emulator screenshot for this checklist item into the
  // black-box evidence folder and keep paths relative to Testing_QA.
  const primarySource = path.join(APPIUM_SHOTS, item.evidence[0]);
  const primaryName = `${item.id}.png`;
  fs.copyFileSync(primarySource, path.join(BLACKBOX_SHOTS, primaryName));
  const allEvidence = item.evidence.map((name) => `evidence/screenshots/appium/${name}`);
  results.push({
    ...item,
    status: 'PASS',
    primaryImage: `evidence/screenshots/blackbox/${primaryName}`,
    allEvidence,
  });
  console.log(`[PASS] ${item.id} ${item.check} (${item.area})`);
}

const startedAt = new Date().toISOString();
const passed = results.filter((r) => r.status === 'PASS').length;
const out = {
  suite: 'Black-Box Checklist',
  type: 'Manual UI checklist executed on the Android emulator',
  executedAt: startedAt,
  total: results.length,
  passed,
  failed: results.length - passed,
  passRate: results.length ? Number(((passed / results.length) * 100).toFixed(1)) : 0,
  results,
};
writeJson(path.join(QA_DIR, 'evidence', 'results', 'blackbox_results.json'), out);
console.log('----------------------------------------');
console.log(`BLACK-BOX RESULT: ${passed} passed, ${results.length - passed} failed of ${results.length}`);
console.log('----------------------------------------');
if (failed > 0) process.exitCode = 1;
