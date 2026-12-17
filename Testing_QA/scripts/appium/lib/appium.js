// Minimal W3C WebDriver client for the Appium server that ships with this repo.
// It uses Node's built-in fetch so the Appium suite has no npm dependencies.
'use strict';

const fs = require('fs');
const path = require('path');

const APPIUM_URL = process.env.APPIUM_URL || 'http://127.0.0.1:4723';

class AppiumClient {
  constructor(baseUrl = APPIUM_URL) {
    this.baseUrl = baseUrl.replace(/\/$/, '');
    this.sessionId = null;
  }

  async request(method, endpoint, body) {
    const res = await fetch(`${this.baseUrl}${endpoint}`, {
      method,
      headers: { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    let data;
    try {
      data = text ? JSON.parse(text) : {};
    } catch (_) {
      data = { raw: text };
    }
    if (!res.ok || data.error) {
      const message = data?.value?.message || data?.error || text;
      throw new Error(`${method} ${endpoint} failed (${res.status}): ${message}`);
    }
    return data.value !== undefined ? data.value : data;
  }

  async createSession(caps) {
    const value = await this.request('POST', '/session', {
      capabilities: {
        alwaysMatch: {
          platformName: 'Android',
          'appium:automationName': 'UiAutomator2',
          'appium:deviceName': process.env.ANDROID_DEVICE || 'emulator-5554',
          'appium:appPackage': 'com.thrifty.thrifty',
          'appium:appActivity': 'com.thrifty.thrifty.MainActivity',
          'appium:noReset': true,
          'appium:dontStopAppOnReset': true,
          'appium:autoGrantPermissions': true,
          'appium:newCommandTimeout': 180,
          ...caps,
        },
      },
    });
    this.sessionId = value.sessionId;
    return value;
  }

  async deleteSession() {
    if (!this.sessionId) return;
    try {
      await this.request('DELETE', `/session/${this.sessionId}`);
    } catch (_) {
      // Session may already be gone after an app restart.
    }
    this.sessionId = null;
  }

  async pageSource() {
    return this.request('GET', `/session/${this.sessionId}/source`);
  }

  async screenshotBase64() {
    return this.request('GET', `/session/${this.sessionId}/screenshot`);
  }

  async findElement(using, value, timeoutMs = 15000) {
    const deadline = Date.now() + timeoutMs;
    let lastError;
    while (Date.now() < deadline) {
      try {
        return await this.request('POST', `/session/${this.sessionId}/element`, {
          using,
          value,
        });
      } catch (error) {
        lastError = error;
        await new Promise((r) => setTimeout(r, 400));
      }
    }
    throw new Error(`Element not found: ${using}=${value} (${lastError?.message})`);
  }

  async findElements(using, value) {
    return this.request('POST', `/session/${this.sessionId}/elements`, {
      using,
      value,
    });
  }

  async clickElement(elementId) {
    const id = typeof elementId === 'string' ? elementId : elementId['element-6066-11e4-a52e-4f735466cecf'];
    await this.request('POST', `/session/${this.sessionId}/element/${id}/click`, {});
  }

  async typeInto(elementId, text) {
    const id = typeof elementId === 'string' ? elementId : elementId['element-6066-11e4-a52e-4f735466cecf'];
    await this.request('POST', `/session/${this.sessionId}/element/${id}/value`, {
      text,
      value: Array.from(text),
    });
  }

  async clearElement(elementId) {
    const id = typeof elementId === 'string' ? elementId : elementId['element-6066-11e4-a52e-4f735466cecf'];
    await this.request('POST', `/session/${this.sessionId}/element/${id}/clear`, {});
  }

  async elementText(elementId) {
    const id = typeof elementId === 'string' ? elementId : elementId['element-6066-11e4-a52e-4f735466cecf'];
    return this.request('GET', `/session/${this.sessionId}/element/${id}/text`);
  }

  async elementAttribute(elementId, name) {
    const id = typeof elementId === 'string' ? elementId : elementId['element-6066-11e4-a52e-4f735466cecf'];
    return this.request('GET', `/session/${this.sessionId}/element/${id}/attribute/${name}`);
  }

  async tap(x, y) {
    await this.request('POST', `/session/${this.sessionId}/actions`, {
      actions: [
        {
          type: 'pointer',
          id: 'finger1',
          parameters: { pointerType: 'touch' },
          actions: [
            { type: 'pointerMove', duration: 0, x, y },
            { type: 'pointerDown', button: 0 },
            { type: 'pause', duration: 80 },
            { type: 'pointerUp', button: 0 },
          ],
        },
      ],
    });
  }

  async swipe(x1, y1, x2, y2, durationMs = 400) {
    await this.request('POST', `/session/${this.sessionId}/actions`, {
      actions: [
        {
          type: 'pointer',
          id: 'finger1',
          parameters: { pointerType: 'touch' },
          actions: [
            { type: 'pointerMove', duration: 0, x: x1, y: y1 },
            { type: 'pointerDown', button: 0 },
            { type: 'pause', duration: 100 },
            { type: 'pointerMove', duration: durationMs, x: x2, y: y2 },
            { type: 'pointerUp', button: 0 },
          ],
        },
      ],
    });
  }

  async scrollDown() {
    await this.swipe(540, 1800, 540, 700, 500);
  }

  async back() {
    await this.request('POST', `/session/${this.sessionId}/back`, {});
  }

  async isKeyboardShown() {
    try {
      return await this.request('GET', `/session/${this.sessionId}/appium/device/is_keyboard_shown`);
    } catch (_) {
      return false;
    }
  }

  async hideKeyboard() {
    try {
      await this.request('POST', `/session/${this.sessionId}/appium/device/hide_keyboard`, {});
    } catch (_) {
      // Fallback below.
    }
    await new Promise((r) => setTimeout(r, 250));
    if (await this.isKeyboardShown()) {
      // KEYCODE_BACK closes the IME without leaving the current screen.
      await this.pressKeyCode(4);
      await new Promise((r) => setTimeout(r, 400));
    }
  }

  async pressKeyCode(keycode) {
    await this.request('POST', `/session/${this.sessionId}/appium/device/press_keycode`, { keycode });
  }

  async getClipboard() {
    return this.request('POST', `/session/${this.sessionId}/appium/device/get_clipboard`, { contentType: 'text/plain' });
  }

  // Query helpers based on the accessibility tree that Flutter exposes.
  xpathByText(text, exact = false) {
    if (exact) {
      return `//*[@text="${text}"]|//*[@content-desc="${text}"]`;
    }
    return `//*[contains(@text,"${text}") or contains(@content-desc,"${text}")]`;
  }

  textXPath(text, { exact = false, clickableOnly = false } = {}) {
    const escaped = String(text).replace(/"/g, '\\"');
    const condition = exact
      ? `(@text="${escaped}" or @content-desc="${escaped}")`
      : `(contains(@text,"${escaped}") or contains(@content-desc,"${escaped}"))`;
    return clickableOnly ? `//*[@clickable="true" and ${condition}]` : `//*[${condition}]`;
  }

  async findText(text, { exact = false, timeoutMs = 15000, clickableOnly = false } = {}) {
    return this.findElement('xpath', this.textXPath(text, { exact, clickableOnly }), timeoutMs);
  }

  async hasText(text, { exact = false } = {}) {
    try {
      await this.findText(text, { exact, timeoutMs: 3000 });
      return true;
    } catch (_) {
      return false;
    }
  }

  async waitForText(text, { exact = false, timeoutMs = 20000 } = {}) {
    const element = await this.findText(text, { exact, timeoutMs });
    return element;
  }

  async tapText(text, { exact = false, timeoutMs = 15000 } = {}) {
    // Prefer the clickable semantics node; Flutter sometimes exposes a
    // non-clickable text child alongside the button that owns the tap action.
    try {
      const clickable = await this.findText(text, { exact, timeoutMs: Math.min(timeoutMs, 5000), clickableOnly: true });
      await this.clickElement(clickable);
      return clickable;
    } catch (_) {
      const element = await this.findText(text, { exact, timeoutMs });
      await this.clickElement(element);
      return element;
    }
  }

  async tapTooltip(desc, timeoutMs = 15000) {
    const xpath = `//*[@clickable="true" and (@content-desc="${desc}" or @tooltip="${desc}")]`;
    try {
      const element = await this.findElement('xpath', xpath, Math.min(timeoutMs, 5000));
      await this.clickElement(element);
      return element;
    } catch (_) {
      const fallback = `//*[@content-desc="${desc}" or @tooltip="${desc}"]`;
      const element = await this.findElement('xpath', fallback, timeoutMs);
      await this.clickElement(element);
      return element;
    }
  }

  async saveScreenshot(filePath) {
    const base64 = await this.screenshotBase64();
    fs.mkdirSync(path.dirname(filePath), { recursive: true });
    fs.writeFileSync(filePath, Buffer.from(base64, 'base64'));
    return filePath;
  }

  async editTexts() {
    return this.findElements('xpath', '//android.widget.EditText');
  }

  async editTextInfo() {
    const src = await this.pageSource();
    const rows = [];
    for (const match of src.matchAll(/<[^>]*class="android\.widget\.EditText"[^>]*>/g)) {
      const raw = match[0];
      const attrs = {};
      for (const a of raw.matchAll(/([\w:-]+)="([^"]*)"/g)) attrs[a[1]] = a[2];
      rows.push({
        hint: attrs.hint || '',
        text: attrs.text || '',
        password: attrs.password === 'true',
        bounds: attrs.bounds || '',
      });
    }
    return rows;
  }

  async typeIntoField(index, text) {
    const fields = await this.editTexts();
    if (!fields[index]) {
      throw new Error(`EditText index ${index} not found (found ${fields.length})`);
    }
    await this.clickElement(fields[index]);
    await new Promise((r) => setTimeout(r, 250));
    await this.typeInto(fields[index], text);
    await new Promise((r) => setTimeout(r, 250));
  }

  async typeByHint(hintPart, text) {
    const deadline = Date.now() + 10000;
    let lastInfo = [];
    while (Date.now() < deadline) {
      lastInfo = await this.editTextInfo();
      const index = lastInfo.findIndex((row) => row.hint.includes(hintPart));
      if (index >= 0) {
        const fields = await this.editTexts();
        if (fields[index]) {
          await this.clickElement(fields[index]);
          await new Promise((r) => setTimeout(r, 250));
          await this.typeInto(fields[index], text);
          await new Promise((r) => setTimeout(r, 250));
          return index;
        }
      }
      await new Promise((r) => setTimeout(r, 400));
    }
    throw new Error(`EditText with hint containing "${hintPart}" not found. Visible: ${JSON.stringify(lastInfo)}`);
  }

  // Tap the first visible node whose accessibility label starts with the
  // given text. Useful when several cards share similar labels.
  async tapTextPrefix(prefix, { timeoutMs = 15000 } = {}) {
    const escaped = String(prefix).replace(/"/g, '\\"');
    const xpath = `//*[starts-with(@content-desc,"${escaped}") or starts-with(@text,"${escaped}")]`;
    const element = await this.findElement('xpath', xpath, timeoutMs);
    await this.clickElement(element);
    return element;
  }

  async windowRect() {
    return this.request('GET', `/session/${this.sessionId}/window/rect`);
  }

  // Tap a point expressed as fractions of the window size. Used for header
  // icon buttons that Flutter exposes without an accessibility label.
  async tapFraction(fx, fy) {
    const rect = await this.windowRect();
    const x = Math.round(rect.width * fx);
    const y = Math.round(rect.height * fy);
    await this.tap(x, y);
    return { x, y };
  }

  async clickableNodes() {
    const src = await this.pageSource();
    const nodes = [];
    for (const match of src.matchAll(/<[^>]*clickable="true"[^>]*>/g)) {
      const raw = match[0];
      const attrs = {};
      for (const a of raw.matchAll(/([\w:-]+)="([^"]*)"/g)) attrs[a[1]] = a[2];
      const b = /\[(\d+),(\d+)\]\[(\d+),(\d+)\]/.exec(attrs.bounds || '');
      if (!b) continue;
      const x1 = Number(b[1]), y1 = Number(b[2]), x2 = Number(b[3]), y2 = Number(b[4]);
      nodes.push({
        desc: attrs['content-desc'] || '',
        text: attrs.text || '',
        cls: attrs.class || '',
        bounds: attrs.bounds,
        x1, y1, x2, y2,
        cx: Math.round((x1 + x2) / 2),
        cy: Math.round((y1 + y2) / 2),
      });
    }
    return nodes;
  }

  // Tap the unlabeled clickable element whose center is closest to the given
  // fraction of the screen. Used for header action icons and send buttons.
  async tapNearestUnlabeled(fx, fy, maxDistance = 140) {
    return this.tapNearestClickable(fx, fy, maxDistance, true);
  }

  async tapNearestClickable(fx, fy, maxDistance = 160, unlabeledOnly = false) {
    const rect = await this.windowRect();
    const targetX = rect.width * fx;
    const targetY = rect.height * fy;
    const nodes = (await this.clickableNodes()).filter((n) => !unlabeledOnly || (!n.desc && !n.text));
    if (!nodes.length) throw new Error('No clickable nodes on screen');
    nodes.sort((a, b) => {
      const da = Math.hypot(a.cx - targetX, a.cy - targetY);
      const db = Math.hypot(b.cx - targetX, b.cy - targetY);
      return da - db;
    });
    const best = nodes[0];
    const distance = Math.hypot(best.cx - targetX, best.cy - targetY);
    if (distance > maxDistance) {
      throw new Error(`Nearest clickable is ${Math.round(distance)}px away at ${best.cx},${best.cy}`);
    }
    await this.tap(best.cx, best.cy);
    return best;
  }
}

module.exports = { AppiumClient, APPIUM_URL };
