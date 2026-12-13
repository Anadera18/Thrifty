"""
Fast Local Labeling & Verification Studio for Thrifty Real Clothing Dataset.
Reads and writes ml/data/labels.csv while showing front & back photos side-by-side.

Usage:
    python ml/training/label_tool.py
    python ml/training/label_tool.py --port 8501 --no-browser
    python ml/training/label_tool.py --init-only
"""

from __future__ import annotations

import argparse
import collections
import csv
import json
import mimetypes
import os
import random
import sys
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Dict, List

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)

from ml.common.preprocessing import CATEGORIES, GRADES

DATA_DIR = os.path.join(ROOT_DIR, 'ml', 'data', 'drive_download')
LABELS_CSV = os.path.join(ROOT_DIR, 'ml', 'data', 'labels.csv')
FIELDNAMES = [
    'item_id',
    'front_file',
    'back_file',
    'category',
    'grade',
    'category_verified',
    'grade_verified',
    'split',
    'notes',
]


def sync_manifest(csv_path: str = LABELS_CSV, images_dir: str = DATA_DIR) -> List[Dict[str, str]]:
    """
    Ensures ml/data/labels.csv exists and includes every item in drive_download/,
    preserving any existing labels and splits.
    """
    existing: Dict[str, Dict[str, str]] = {}
    if os.path.exists(csv_path):
        with open(csv_path, 'r', encoding='utf-8', newline='') as f:
            for row in csv.DictReader(f):
                iid = (row.get('item_id') or '').strip()
                if iid:
                    existing[iid] = {k: (row.get(k) or '').strip() for k in FIELDNAMES}

    items: Dict[str, Dict[str, str]] = collections.defaultdict(dict)
    if os.path.isdir(images_dir):
        for fname in sorted(os.listdir(images_dir)):
            if not fname.lower().endswith(('.jpg', '.jpeg', '.png', '.webp')):
                continue
            iid = fname.split('_')[0]
            if '_front' in fname.lower():
                items[iid]['front_file'] = fname
            elif '_back' in fname.lower():
                items[iid]['back_file'] = fname
            elif 'front_file' not in items[iid]:
                items[iid]['front_file'] = fname
            else:
                items[iid]['back_file'] = fname

    rng = random.Random(42)
    rows: List[Dict[str, str]] = []
    for iid in sorted(set(existing.keys()) | set(items.keys())):
        prev = existing.get(iid, {})
        found = items.get(iid, {})
        split = prev.get('split') or rng.choices(['train', 'val', 'test'], weights=[0.70, 0.15, 0.15], k=1)[0]
        rows.append({
            'item_id': iid,
            'front_file': found.get('front_file') or prev.get('front_file', ''),
            'back_file': found.get('back_file') or prev.get('back_file', ''),
            'category': prev.get('category', ''),
            'grade': prev.get('grade', ''),
            'category_verified': prev.get('category_verified') or ('true' if prev.get('category') else 'false'),
            'grade_verified': prev.get('grade_verified') or ('true' if prev.get('grade') else 'false'),
            'split': split,
            'notes': prev.get('notes', ''),
        })

    write_manifest(rows, csv_path)
    return rows


def write_manifest(rows: List[Dict[str, str]], csv_path: str = LABELS_CSV) -> None:
    """Atomically writes labels manifest to disk."""
    os.makedirs(os.path.dirname(csv_path), exist_ok=True)
    tmp_path = csv_path + '.tmp'
    with open(tmp_path, 'w', encoding='utf-8', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=FIELDNAMES)
        writer.writeheader()
        for r in rows:
            writer.writerow({k: r.get(k, '') for k in FIELDNAMES})
    os.replace(tmp_path, csv_path)


HTML_PAGE = r"""<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Thrifty AI · Fast Labeling Studio</title>
  <style>
    :root {
      --bg: #0f172a; --card: #1e293b; --muted: #94a3b8; --text: #f8fafc;
      --green: #16a34a; --teal: #0d9488; --amber: #d97706; --red: #dc2626;
      --border: #334155;
    }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: var(--bg); color: var(--text); }
    header { padding: 14px 20px; border-bottom: 1px solid var(--border); display: flex; flex-wrap: wrap; gap: 14px; align-items: center; justify-content: space-between; background: #0b1220; }
    .title { font-weight: 700; font-size: 16px; }
    .stats { display: flex; gap: 12px; font-size: 13px; color: var(--muted); flex-wrap: wrap; }
    .pill { background: var(--card); border: 1px solid var(--border); padding: 4px 10px; border-radius: 999px; color: var(--text); }
    main { max-width: 1260px; margin: 18px auto; padding: 0 16px 32px; display: grid; grid-template-columns: 1fr 340px; gap: 18px; }
    @media (max-width: 960px) { main { grid-template-columns: 1fr; } }
    .panel { background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 16px; }
    .toolbar { display: flex; gap: 10px; flex-wrap: wrap; align-items: center; justify-content: space-between; margin-bottom: 12px; }
    select, input[type="text"], button {
      background: #0f172a; color: var(--text); border: 1px solid var(--border);
      border-radius: 8px; padding: 7px 11px; font-size: 13px; cursor: pointer;
    }
    button:hover { border-color: #64748b; }
    button.primary { background: var(--green); border-color: var(--green); font-weight: 600; }
    .images { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
    .img-box { background: #0b1220; border: 1px solid var(--border); border-radius: 10px; overflow: hidden; text-align: center; }
    .img-box img { width: 100%; height: 340px; object-fit: contain; display: block; cursor: zoom-in; background: #111827; }
    .img-cap { font-size: 12px; color: var(--muted); padding: 6px; border-top: 1px solid var(--border); }
    .group-label { font-size: 12px; text-transform: uppercase; letter-spacing: .06em; color: var(--muted); margin: 14px 0 8px; }
    .btn-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
    .choice { text-align: left; padding: 10px 12px; font-weight: 600; display: flex; justify-content: space-between; align-items: center; }
    .choice .key { font-size: 11px; opacity: .7; background: #1e293b; padding: 2px 6px; border-radius: 4px; }
    .choice.active-cat { background: #0f766e; border-color: #14b8a6; }
    .choice.active-A { background: #15803d; border-color: #22c55e; }
    .choice.active-B { background: #0369a1; border-color: #38bdf8; }
    .choice.active-C { background: #b45309; border-color: #f59e0b; }
    .choice.active-D { background: #b91c1c; border-color: #ef4444; }
    .rubric { font-size: 12px; color: var(--muted); line-height: 1.5; margin-top: 12px; border-top: 1px solid var(--border); padding-top: 10px; }
    .nav-row { display: flex; gap: 8px; margin-top: 14px; }
    .nav-row button { flex: 1; padding: 10px; font-weight: 600; }
    .status-msg { font-size: 12px; color: #4ade80; min-height: 18px; margin-top: 8px; }
    .modal { display: none; position: fixed; inset: 0; background: rgba(0,0,0,.9); z-index: 50; align-items: center; justify-content: center; padding: 20px; }
    .modal.open { display: flex; }
    .modal img { max-width: 96vw; max-height: 92vh; object-fit: contain; }
  </style>
</head>
<body>
  <header>
    <div class="title">Thrifty AI · Fast Labeling Studio (<code>ml/data/labels.csv</code>)</div>
    <div class="stats" id="statsBar">Loading...</div>
  </header>

  <main>
    <section class="panel">
      <div class="toolbar">
        <div style="display:flex; gap:8px; align-items:center; flex-wrap:wrap;">
          <select id="filterMode">
            <option value="unlabeled_grade">Belum ada Grade</option>
            <option value="all">Semua Item</option>
            <option value="labeled_grade">Sudah ada Grade</option>
            <option value="train">Split: train</option>
            <option value="val">Split: val</option>
            <option value="test">Split: test</option>
          </select>
          <span id="counterLabel" class="pill">0 / 0</span>
          <span id="itemBadge" class="pill">-</span>
        </div>
        <div style="display:flex; gap:8px;">
          <button onclick="jumpNextUnlabeled()">Loncat ke Belum Dilabel (N)</button>
        </div>
      </div>

      <div class="images">
        <div class="img-box">
          <img id="frontImg" alt="Front view" onclick="openZoom(this.src)" />
          <div class="img-cap" id="frontCap">Front</div>
        </div>
        <div class="img-box">
          <img id="backImg" alt="Back view" onclick="openZoom(this.src)" />
          <div class="img-cap" id="backCap">Back</div>
        </div>
      </div>
      <div style="margin-top:10px; font-size:12px; color:var(--muted);">
        Tip: Klik foto untuk zoom resolusi penuh (1280×720) agar cacat kain/noda terlihat jelas.
      </div>
    </section>

    <aside class="panel">
      <div class="group-label">1. Kategori Pakaian</div>
      <div class="btn-grid" id="catButtons">
        <button class="choice" data-cat="Shirt" onclick="setCat('Shirt')">Shirt <span class="key">1</span></button>
        <button class="choice" data-cat="T-Shirt" onclick="setCat('T-Shirt')">T-Shirt <span class="key">2</span></button>
        <button class="choice" data-cat="Pants" onclick="setCat('Pants')">Pants <span class="key">3</span></button>
        <button class="choice" data-cat="Jacket" onclick="setCat('Jacket')">Jacket <span class="key">4</span></button>
      </div>

      <div class="group-label">2. Condition Grade</div>
      <div class="btn-grid" id="gradeButtons">
        <button class="choice" data-grade="Grade A" onclick="setGrade('Grade A')">Grade A <span class="key">A / Q</span></button>
        <button class="choice" data-grade="Grade B" onclick="setGrade('Grade B')">Grade B <span class="key">B / W</span></button>
        <button class="choice" data-grade="Grade C" onclick="setGrade('Grade C')">Grade C <span class="key">C / E</span></button>
        <button class="choice" data-grade="Grade D" onclick="setGrade('Grade D')">Grade D <span class="key">D / R</span></button>
      </div>
      <button style="width:100%; margin-top:8px;" onclick="setGrade('')">Hapus Grade (X)</button>

      <div class="group-label">3. Catatan (opsional)</div>
      <input id="notesInput" type="text" style="width:100%;" placeholder="mis. noda kecil di lengan, ripped jeans..." onchange="saveCurrent(false)" />

      <div class="nav-row">
        <button onclick="move(-1)">← Prev</button>
        <button class="primary" onclick="move(1)">Simpan & Next →</button>
      </div>
      <div class="status-msg" id="statusMsg"></div>

      <div class="rubric">
        <strong>Panduan Grade:</strong><br/>
        • <b>Grade A (Like New):</b> Warna pekat, kain mulus, tanpa noda/robek.<br/>
        • <b>Grade B (Very Good):</b> Bekas pakai ringan, jahitan utuh, tidak ada minus jelas.<br/>
        • <b>Grade C (Good/Usable):</b> Pudar terlihat, kusut berat, noda samar, atau pilling.<br/>
        • <b>Grade D (Significant Wear):</b> Sobek/distressed, noda jelas, resleting/bagian rusak.<br/><br/>
        Setelah selesai melabel minimal ~60–100 item, jalankan <code>.\ml\retrain_model.ps1</code>.
      </div>
    </aside>
  </main>

  <div class="modal" id="zoomModal" onclick="this.classList.remove('open')">
    <img id="zoomImg" alt="Zoomed clothing" />
  </div>

  <script>
    let allRows = [];
    let filtered = [];
    let idx = 0;

    async function loadData() {
      const res = await fetch('/api/items');
      allRows = await res.json();
      applyFilter(false);
      updateStats();
    }

    function applyFilter(resetIdx = true) {
      const mode = document.getElementById('filterMode').value;
      filtered = allRows.filter(r => {
        if (mode === 'unlabeled_grade') return !r.grade;
        if (mode === 'labeled_grade') return !!r.grade;
        if (mode === 'train' || mode === 'val' || mode === 'test') return r.split === mode;
        return true;
      });
      if (resetIdx) idx = 0;
      if (idx >= filtered.length) idx = Math.max(0, filtered.length - 1);
      renderCurrent();
    }

    function updateStats() {
      const total = allRows.length;
      const catDone = allRows.filter(r => r.category).length;
      const gradeDone = allRows.filter(r => r.grade).length;
      const counts = { 'Grade A': 0, 'Grade B': 0, 'Grade C': 0, 'Grade D': 0 };
      allRows.forEach(r => { if (counts[r.grade] !== undefined) counts[r.grade]++; });
      document.getElementById('statsBar').innerHTML = `
        <span class="pill">Kategori: <b>${catDone}/${total}</b></span>
        <span class="pill">Grade: <b>${gradeDone}/${total}</b></span>
        <span class="pill">A:${counts['Grade A']} · B:${counts['Grade B']} · C:${counts['Grade C']} · D:${counts['Grade D']}</span>
      `;
    }

    function renderCurrent() {
      const counter = document.getElementById('counterLabel');
      const badge = document.getElementById('itemBadge');
      if (!filtered.length) {
        counter.textContent = '0 / 0';
        badge.textContent = 'Tidak ada item pada filter ini';
        document.getElementById('frontImg').removeAttribute('src');
        document.getElementById('backImg').removeAttribute('src');
        return;
      }
      const item = filtered[idx];
      counter.textContent = `${idx + 1} / ${filtered.length}`;
      badge.textContent = `${item.item_id} · split: ${item.split}`;

      const fImg = document.getElementById('frontImg');
      const bImg = document.getElementById('backImg');
      if (item.front_file) {
        fImg.src = `/images/${encodeURIComponent(item.front_file)}`;
        document.getElementById('frontCap').textContent = item.front_file;
      } else {
        fImg.removeAttribute('src');
        document.getElementById('frontCap').textContent = 'Tidak ada foto depan';
      }
      if (item.back_file) {
        bImg.src = `/images/${encodeURIComponent(item.back_file)}`;
        document.getElementById('backCap').textContent = item.back_file;
      } else {
        bImg.removeAttribute('src');
        document.getElementById('backCap').textContent = 'Tidak ada foto belakang';
      }

      document.querySelectorAll('#catButtons .choice').forEach(btn => {
        btn.classList.toggle('active-cat', btn.dataset.cat === item.category);
      });
      document.querySelectorAll('#gradeButtons .choice').forEach(btn => {
        btn.classList.remove('active-A', 'active-B', 'active-C', 'active-D');
        if (btn.dataset.grade === item.grade) {
          const letter = item.grade.split(' ')[1];
          btn.classList.add(`active-${letter}`);
        }
      });
      document.getElementById('notesInput').value = item.notes || '';
    }

    async function saveCurrent(advance = false) {
      if (!filtered.length) return;
      const item = filtered[idx];
      item.notes = document.getElementById('notesInput').value.trim();
      item.category_verified = item.category ? 'true' : 'false';
      item.grade_verified = item.grade ? 'true' : 'false';

      const res = await fetch('/api/save', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(item),
      });
      if (res.ok) {
        document.getElementById('statusMsg').textContent = `Tersimpan: ${item.item_id} (${item.category || '-'} / ${item.grade || '-'})`;
        updateStats();
        if (advance) move(1, false);
        else renderCurrent();
      }
    }

    function setCat(cat) {
      if (!filtered.length) return;
      filtered[idx].category = cat;
      saveCurrent(false);
    }

    function setGrade(grade) {
      if (!filtered.length) return;
      filtered[idx].grade = grade;
      saveCurrent(grade !== '');
    }

    function move(delta, autoSave = false) {
      if (!filtered.length) return;
      if (autoSave) saveCurrent(false);
      idx = Math.max(0, Math.min(filtered.length - 1, idx + delta));
      renderCurrent();
    }

    function jumpNextUnlabeled() {
      const nextIdx = filtered.findIndex((r, i) => i > idx && !r.grade);
      if (nextIdx !== -1) {
        idx = nextIdx;
        renderCurrent();
      } else {
        const firstIdx = filtered.findIndex(r => !r.grade);
        if (firstIdx !== -1) { idx = firstIdx; renderCurrent(); }
      }
    }

    function openZoom(src) {
      if (!src) return;
      document.getElementById('zoomImg').src = src;
      document.getElementById('zoomModal').classList.add('open');
    }

    document.getElementById('filterMode').addEventListener('change', () => applyFilter(true));
    document.addEventListener('keydown', (e) => {
      if (e.target.tagName === 'INPUT' || e.target.tagName === 'SELECT') return;
      const k = e.key.toLowerCase();
      if (k === '1') setCat('Shirt');
      else if (k === '2') setCat('T-Shirt');
      else if (k === '3') setCat('Pants');
      else if (k === '4') setCat('Jacket');
      else if (k === 'a' || k === 'q') setGrade('Grade A');
      else if (k === 'b' || k === 'w') setGrade('Grade B');
      else if (k === 'c' || k === 'e') setGrade('Grade C');
      else if (k === 'd' || k === 'r') setGrade('Grade D');
      else if (k === 'x') setGrade('');
      else if (e.key === 'ArrowRight' || e.key === ' ') { e.preventDefault(); move(1); }
      else if (e.key === 'ArrowLeft') { e.preventDefault(); move(-1); }
      else if (k === 'n') jumpNextUnlabeled();
      else if (e.key === 'Escape') document.getElementById('zoomModal').classList.remove('open');
    });

    loadData();
  </script>
</body>
</html>
"""


def make_handler(rows_ref: List[Dict[str, str]]):
    row_by_id = {r['item_id']: r for r in rows_ref}

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass

        def _send_json(self, status: int, payload) -> None:
            body = json.dumps(payload).encode('utf-8')
            self.send_response(status)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            parsed = urllib.parse.urlparse(self.path)
            if parsed.path == '/':
                body = HTML_PAGE.encode('utf-8')
                self.send_response(200)
                self.send_header('Content-Type', 'text/html; charset=utf-8')
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return

            if parsed.path == '/api/items':
                self._send_json(200, rows_ref)
                return

            if parsed.path.startswith('/images/'):
                fname = urllib.parse.unquote(parsed.path[len('/images/'):])
                if '/' in fname or '\\' in fname or '..' in fname:
                    self.send_error(400, 'Invalid filename')
                    return
                fpath = os.path.join(DATA_DIR, fname)
                if not os.path.isfile(fpath):
                    self.send_error(404, 'Image not found')
                    return
                ctype, _ = mimetypes.guess_type(fpath)
                with open(fpath, 'rb') as f:
                    data = f.read()
                self.send_response(200)
                self.send_header('Content-Type', ctype or 'image/jpeg')
                self.send_header('Content-Length', str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return

            self.send_error(404)

        def do_POST(self):
            if self.path != '/api/save':
                self.send_error(404)
                return
            length = int(self.headers.get('Content-Length', '0'))
            raw = self.rfile.read(length)
            try:
                payload = json.loads(raw.decode('utf-8'))
            except Exception:
                self._send_json(400, {'error': 'Invalid JSON'})
                return

            iid = (payload.get('item_id') or '').strip()
            if iid not in row_by_id:
                self._send_json(404, {'error': f'Unknown item_id: {iid}'})
                return

            cat = (payload.get('category') or '').strip()
            grade = (payload.get('grade') or '').strip()
            if cat and cat not in CATEGORIES:
                self._send_json(400, {'error': f'Invalid category: {cat}'})
                return
            if grade and grade not in GRADES:
                self._send_json(400, {'error': f'Invalid grade: {grade}'})
                return

            target = row_by_id[iid]
            target['category'] = cat
            target['grade'] = grade
            target['category_verified'] = 'true' if cat else 'false'
            target['grade_verified'] = 'true' if grade else 'false'
            target['notes'] = (payload.get('notes') or '').strip()
            write_manifest(rows_ref, LABELS_CSV)
            self._send_json(200, {'ok': True, 'item': target})

    return Handler


def main():
    parser = argparse.ArgumentParser(description='Thrifty ML Fast Labeling Studio')
    parser.add_argument('--port', type=int, default=8501)
    parser.add_argument('--no-browser', action='store_true')
    parser.add_argument('--init-only', action='store_true')
    args = parser.parse_args()

    rows = sync_manifest()
    cat_done = sum(1 for r in rows if r.get('category'))
    grade_done = sum(1 for r in rows if r.get('grade'))
    print(f'Synced {len(rows)} items in {LABELS_CSV} (Category: {cat_done}/{len(rows)}, Grade: {grade_done}/{len(rows)})')

    if args.init_only:
        return

    server = ThreadingHTTPServer(('127.0.0.1', args.port), make_handler(rows))
    url = f'http://127.0.0.1:{args.port}'
    print(f'Labeling Studio running at {url} (Press Ctrl+C to stop)')
    if not args.no_browser:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print('\nLabeling Studio stopped.')
        server.server_close()


if __name__ == '__main__':
    main()
