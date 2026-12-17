// Shared helpers for the Thrifty QA suites: config loading, Supabase Auth,
// PostgREST, Storage and the Express/ML service endpoints.
'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.resolve(__dirname, '..', '..', '..');
const QA_DIR = path.join(ROOT, 'Testing_QA');

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

const supabaseEnv = readJson(path.join(ROOT, 'frontend', 'supabase.env.json'));
const accounts = readJson(path.join(QA_DIR, 'evidence', 'config', 'qa_accounts.json'));

const SUPABASE_URL = supabaseEnv.SUPABASE_URL.replace(/\/$/, '');
const SUPABASE_KEY = supabaseEnv.SUPABASE_PUBLISHABLE_KEY;
const EXPRESS_URL = (process.env.EXPRESS_URL || 'http://127.0.0.1:5000').replace(/\/$/, '');
const ML_URL = (process.env.ML_URL || 'http://127.0.0.1:8001').replace(/\/$/, '');

function account(tag) {
  const row = accounts.find((a) => a.tag === tag);
  if (!row) throw new Error(`Missing QA account "${tag}" in qa_accounts.json`);
  return row;
}

async function http(url, options = {}) {
  const res = await fetch(url, options);
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch (_) {
    // Leave json null for non-JSON responses.
  }
  return { status: res.status, ok: res.ok, headers: res.headers, text, json };
}

function authHeaders(token, extra = {}) {
  const headers = { apikey: SUPABASE_KEY, ...extra };
  if (token) headers.Authorization = `Bearer ${token}`;
  return headers;
}

async function signIn(email, password) {
  const res = await http(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: authHeaders(null, { 'Content-Type': 'application/json' }),
    body: JSON.stringify({ email, password }),
  });
  if (!res.ok) {
    throw new Error(`Sign in failed for ${email}: ${res.status} ${res.text}`);
  }
  return res.json;
}

async function signUp({ email, password, displayName, role }) {
  return http(`${SUPABASE_URL}/auth/v1/signup`, {
    method: 'POST',
    headers: authHeaders(null, { 'Content-Type': 'application/json' }),
    body: JSON.stringify({
      email,
      password,
      data: { display_name: displayName, role },
    }),
  });
}

async function getUser(token) {
  return http(`${SUPABASE_URL}/auth/v1/user`, {
    headers: authHeaders(token),
  });
}

async function refreshSession(refreshToken) {
  return http(`${SUPABASE_URL}/auth/v1/token?grant_type=refresh_token`, {
    method: 'POST',
    headers: authHeaders(null, { 'Content-Type': 'application/json' }),
    body: JSON.stringify({ refresh_token: refreshToken }),
  });
}

async function signOut(token) {
  return http(`${SUPABASE_URL}/auth/v1/logout`, {
    method: 'POST',
    headers: authHeaders(token),
  });
}

function restUrl(pathAndQuery) {
  return `${SUPABASE_URL}/rest/v1/${pathAndQuery}`;
}

async function selectRows(token, pathAndQuery, { anonymous = false } = {}) {
  return http(restUrl(pathAndQuery), {
    headers: authHeaders(anonymous ? null : token),
  });
}

async function insertRow(token, table, row) {
  const res = await http(restUrl(table), {
    method: 'POST',
    headers: authHeaders(token, {
      'Content-Type': 'application/json',
      Prefer: 'return=representation',
    }),
    body: JSON.stringify(row),
  });
  return { ...res, rows: res.json };
}

async function updateRows(token, table, query, patch) {
  const res = await http(restUrl(`${table}?${query}`), {
    method: 'PATCH',
    headers: authHeaders(token, {
      'Content-Type': 'application/json',
      Prefer: 'return=representation',
    }),
    body: JSON.stringify(patch),
  });
  return { ...res, rows: res.json };
}

async function deleteRows(token, table, query) {
  const res = await http(restUrl(`${table}?${query}`), {
    method: 'DELETE',
    headers: authHeaders(token, { Prefer: 'return=representation' }),
  });
  return { ...res, rows: res.json };
}

async function uploadObject(token, objectPath, bytes, contentType) {
  return http(`${SUPABASE_URL}/storage/v1/object/product-images/${objectPath}`, {
    method: 'POST',
    headers: authHeaders(token, {
      'Content-Type': contentType,
      'x-upsert': 'false',
    }),
    body: bytes,
  });
}

async function removeObjects(token, prefixes) {
  return http(`${SUPABASE_URL}/storage/v1/object/product-images`, {
    method: 'DELETE',
    headers: authHeaders(token, { 'Content-Type': 'application/json' }),
    body: JSON.stringify({ prefixes }),
  });
}

function publicObjectUrl(objectPath) {
  return `${SUPABASE_URL}/storage/v1/object/public/product-images/${objectPath}`;
}

function uuidv4() {
  const bytes = crypto.randomBytes(16);
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = bytes.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

function sampleImagePath() {
  return path.join(ROOT, 'frontend', 'assets', 'images', 'drive_samples', 'R0001_front.jpg');
}

function sampleImageBytes() {
  return fs.readFileSync(sampleImagePath());
}

function gradeLetter(gradeText) {
  const match = /Grade\s+([ABCD])/i.exec(String(gradeText || ''));
  return match ? match[1].toUpperCase() : 'A';
}

function writeJson(filePath, value) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, JSON.stringify(value, null, 2));
}

module.exports = {
  ROOT,
  QA_DIR,
  SUPABASE_URL,
  SUPABASE_KEY,
  EXPRESS_URL,
  ML_URL,
  accounts,
  account,
  http,
  authHeaders,
  signIn,
  signUp,
  getUser,
  refreshSession,
  signOut,
  restUrl,
  selectRows,
  insertRow,
  updateRows,
  deleteRows,
  uploadObject,
  removeObjects,
  publicObjectUrl,
  uuidv4,
  sampleImagePath,
  sampleImageBytes,
  gradeLetter,
  writeJson,
};
