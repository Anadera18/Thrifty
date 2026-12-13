"""
Evaluates the trained Dual-Head model on the Google Drive real secondhand clothing dataset.
Uses consistent square-pad preprocessing and optional 4-view TTA.
If ml/data/labels.csv exists, computes true ground-truth accuracy, Macro F1,
per-item (front+back) accuracy, and unseen test-split metrics.

Outputs (mirrored to ml/results/):
1. ml/reports/drive_testing_results.csv
2. ml/reports/drive_testing_summary.json
3. ml/reports/drive_test_samples.png
"""

from __future__ import annotations

import argparse
import collections
import csv
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image, ImageDraw
import tensorflow as tf
from sklearn.metrics import f1_score

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)

from ml.common.preprocessing import (
    CATEGORIES,
    GRADES,
    load_labels_manifest,
    make_tta_batch,
    preprocess_image_path,
)

INPUT_DIR = os.path.join(ROOT_DIR, 'ml', 'data', 'drive_download')
LABELS_CSV = os.path.join(ROOT_DIR, 'ml', 'data', 'labels.csv')
REPORTS_DIR = os.path.join(ROOT_DIR, 'ml', 'reports')
RESULTS_DIR = os.path.join(ROOT_DIR, 'ml', 'results')
MODELS_DIR = os.path.join(ROOT_DIR, 'ml', 'models')

os.makedirs(REPORTS_DIR, exist_ok=True)
os.makedirs(RESULTS_DIR, exist_ok=True)


def run_evaluation(use_tta: bool = True):
    print('=' * 65)
    print('Starting Evaluation on Google Drive Real Secondhand Clothing Dataset')
    print(f'Dataset path: {INPUT_DIR} | TTA: {use_tta}')
    print('=' * 65)

    meta_path = os.path.join(MODELS_DIR, 'metadata.json')
    img_size = (224, 224)
    if os.path.exists(meta_path):
        with open(meta_path, 'r', encoding='utf-8') as f:
            meta = json.load(f)
            shape = meta.get('input_shape')
            if isinstance(shape, list) and len(shape) >= 2:
                img_size = (int(shape[0]), int(shape[1]))

    model_path = os.path.join(MODELS_DIR, 'thrifty_model.keras')
    print(f'Loading trained Keras model: {model_path} (img_size={img_size})...')
    model = tf.keras.models.load_model(model_path)

    manifest_rows = load_labels_manifest(LABELS_CSV)
    label_by_item = {r['item_id']: r for r in manifest_rows}

    files = sorted([f for f in os.listdir(INPUT_DIR) if f.lower().endswith(('.jpg', '.jpeg', '.png', '.webp'))])
    print(f'Total test images found: {len(files)}')

    preprocessed = []
    for fname in files:
        fpath = os.path.join(INPUT_DIR, fname)
        try:
            tensor, pil_thumb = preprocess_image_path(fpath, img_size=img_size)
            preprocessed.append((fname, tensor, pil_thumb))
        except Exception as e:
            print(f'Error loading {fname}: {e}')

    if use_tta:
        n_views = 4
        all_inputs = np.concatenate([make_tta_batch(t, include_rotations=True) for _, t, _ in preprocessed], axis=0)
    else:
        n_views = 1
        all_inputs = np.stack([t for _, t, _ in preprocessed], axis=0)

    print(f'Running batched inference on {len(all_inputs)} tensor views...')
    preds_all = model.predict(all_inputs, batch_size=64, verbose=0)
    cat_all = preds_all['category_output']
    grade_all = preds_all['grade_output']

    results = []
    category_counts = {c: 0 for c in CATEGORIES}
    grade_counts = {g: 0 for g in GRADES}
    scores = []
    visual_samples = []
    item_probs = collections.defaultdict(list)

    for idx, (fname, _, pil_thumb) in enumerate(preprocessed):
        start = idx * n_views
        cat_probs = np.mean(cat_all[start:start + n_views], axis=0)
        grade_probs = np.mean(grade_all[start:start + n_views], axis=0)

        pred_cat_idx = int(np.argmax(cat_probs))
        pred_grade_idx = int(np.argmax(grade_probs))
        pred_cat = CATEGORIES[pred_cat_idx]
        pred_grade = GRADES[pred_grade_idx]
        cat_conf = float(cat_probs[pred_cat_idx])
        grade_conf = float(grade_probs[pred_grade_idx])

        score_base = {'Grade A': 92, 'Grade B': 82, 'Grade C': 68, 'Grade D': 45}[pred_grade]
        quality_score = int(np.clip(score_base + (grade_conf - 0.4) * 14, 35, 98))
        scores.append(quality_score)

        category_counts[pred_cat] += 1
        grade_counts[pred_grade] += 1

        item_id = fname.split('_')[0]
        view = 'front' if '_front' in fname else 'back' if '_back' in fname else 'single'
        gt = label_by_item.get(item_id, {})
        true_cat = (gt.get('category') or '').strip()
        true_grade = (gt.get('grade') or '').strip()
        split_name = (gt.get('split') or '').strip()

        item_probs[item_id].append((cat_probs, grade_probs, true_cat, true_grade, split_name))

        res_entry = {
            'filename': fname,
            'item_id': item_id,
            'view': view,
            'split': split_name,
            'true_category': true_cat,
            'predicted_category': pred_cat,
            'category_confidence': round(cat_conf, 4),
            'category_correct': (pred_cat == true_cat) if true_cat else '',
            'true_grade': true_grade,
            'predicted_grade': pred_grade,
            'grade_confidence': round(grade_conf, 4),
            'grade_correct': (pred_grade == true_grade) if true_grade else '',
            'quality_score': quality_score,
            'fabric_integrity': min(98, max(45, quality_score + 2)),
            'color_vibrancy': min(98, max(40, quality_score - 1)),
            'seam_condition': min(99, max(48, quality_score + 3)),
        }
        results.append(res_entry)

        if len(visual_samples) < 12 and idx % max(1, (len(preprocessed) // 12)) == 0:
            visual_samples.append((pil_thumb, res_entry))

    csv_path = os.path.join(REPORTS_DIR, 'drive_testing_results.csv')
    fieldnames = [
        'filename', 'item_id', 'view', 'split',
        'true_category', 'predicted_category', 'category_confidence', 'category_correct',
        'true_grade', 'predicted_grade', 'grade_confidence', 'grade_correct',
        'quality_score', 'fabric_integrity', 'color_vibrancy', 'seam_condition',
    ]
    with open(csv_path, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(results)

    # Compute ground-truth accuracy if labels.csv is populated
    labeled_cat = [r for r in results if r['true_category']]
    test_cat = [r for r in labeled_cat if r['split'] == 'test']
    labeled_grade = [r for r in results if r['true_grade']]
    test_grade = [r for r in labeled_grade if r['split'] == 'test']

    # Front+Back combined item-level metrics
    item_cat_correct = []
    item_test_cat_correct = []
    item_grade_correct = []
    item_test_grade_correct = []
    for iid, entries in item_probs.items():
        avg_cat = np.mean([e[0] for e in entries], axis=0)
        avg_grade = np.mean([e[1] for e in entries], axis=0)
        t_cat = entries[0][2]
        t_grade = entries[0][3]
        sp = entries[0][4]
        if t_cat:
            ok = (CATEGORIES[int(np.argmax(avg_cat))] == t_cat)
            item_cat_correct.append(ok)
            if sp == 'test':
                item_test_cat_correct.append(ok)
        if t_grade:
            ok_g = (GRADES[int(np.argmax(avg_grade))] == t_grade)
            item_grade_correct.append(ok_g)
            if sp == 'test':
                item_test_grade_correct.append(ok_g)

    summary = {
        'total_images_tested': len(results),
        'tta_enabled': use_tta,
        'category_distribution': category_counts,
        'grade_distribution': grade_counts,
        'average_quality_score': round(float(np.mean(scores)), 2) if scores else 0,
        'median_quality_score': int(np.median(scores)) if scores else 0,
        'average_category_confidence': round(float(np.mean([r['category_confidence'] for r in results])), 4) if results else 0,
        'average_grade_confidence': round(float(np.mean([r['grade_confidence'] for r in results])), 4) if results else 0,
        'ground_truth_metrics': {
            'all_images_category_accuracy': round(float(np.mean([bool(r['category_correct']) for r in labeled_cat])), 4) if labeled_cat else None,
            'test_split_category_accuracy': round(float(np.mean([bool(r['category_correct']) for r in test_cat])), 4) if test_cat else None,
            'test_split_category_macro_f1': round(float(f1_score(
                [r['true_category'] for r in test_cat],
                [r['predicted_category'] for r in test_cat],
                average='macro',
            )), 4) if test_cat else None,
            'all_items_combined_category_accuracy': round(float(np.mean(item_cat_correct)), 4) if item_cat_correct else None,
            'test_split_items_combined_category_accuracy': round(float(np.mean(item_test_cat_correct)), 4) if item_test_cat_correct else None,
            'labeled_grade_images': len(labeled_grade),
            'all_images_grade_accuracy': round(float(np.mean([bool(r['grade_correct']) for r in labeled_grade])), 4) if labeled_grade else None,
            'test_split_grade_accuracy': round(float(np.mean([bool(r['grade_correct']) for r in test_grade])), 4) if test_grade else None,
            'test_split_items_combined_grade_accuracy': round(float(np.mean(item_test_grade_correct)), 4) if item_test_grade_correct else None,
        },
        'source_drive_url': 'https://drive.google.com/drive/folders/1pEY_jlbsZB38lIm-cgMwevDShPHvmfiN',
        'qa_scenario': 'TS-15 ML Model Evaluation / TC-28 & TC-29 Varied Real-world Images',
    }

    summary_path = os.path.join(REPORTS_DIR, 'drive_testing_summary.json')
    with open(summary_path, 'w', encoding='utf-8') as f:
        json.dump(summary, f, indent=2)

    create_visual_grid(visual_samples, os.path.join(REPORTS_DIR, 'drive_test_samples.png'))

    for rf in ['drive_testing_results.csv', 'drive_testing_summary.json', 'drive_test_samples.png']:
        src = os.path.join(REPORTS_DIR, rf)
        if os.path.exists(src):
            shutil.copy2(src, os.path.join(RESULTS_DIR, rf))

    print('\n' + '=' * 65)
    print('Evaluation Summary on Real Google Drive Dataset:')
    print(f'  - Total Images: {len(results)}')
    print(f'  - Category Breakdown: {category_counts}')
    print(f'  - Grade Breakdown:    {grade_counts}')
    gt_m = summary['ground_truth_metrics']
    if gt_m['test_split_category_accuracy'] is not None:
        print(f"  - Unseen Test Split Category Acc:      {gt_m['test_split_category_accuracy'] * 100:.2f}%")
        print(f"  - Unseen Test Split Front+Back Cat:    {gt_m['test_split_items_combined_category_accuracy'] * 100:.2f}%")
    if gt_m['test_split_grade_accuracy'] is not None:
        print(f"  - Unseen Test Split Grade Acc:         {gt_m['test_split_grade_accuracy'] * 100:.2f}%")
    print('=' * 65)


def create_visual_grid(samples, out_path):
    """Draws a 3x4 collage of real clothing images with predicted and true labels."""
    cols, rows = 4, 3
    tile_w, tile_h = 250, 300
    grid_img = Image.new('RGB', (cols * tile_w, rows * tile_h), (245, 247, 250))
    draw = ImageDraw.Draw(grid_img)

    for i, (thumb, data) in enumerate(samples[:12]):
        c, r = i % cols, i // cols
        x0, y0 = c * tile_w, r * tile_h
        grid_img.paste(thumb.resize((tile_w - 20, 200)), (x0 + 10, y0 + 10))
        draw.rectangle([x0 + 6, y0 + 6, x0 + tile_w - 6, y0 + tile_h - 6], outline=(215, 220, 228), width=1)

        cat_text = f"{data['predicted_category']} ({data['category_confidence']*100:.0f}%)"
        if data.get('true_category'):
            mark = 'OK' if data['category_correct'] else f"True:{data['true_category']}"
            cat_text += f' [{mark}]'

        grade_text = f"{data['predicted_grade']} | Score: {data['quality_score']}"
        grade_color = {
            'Grade A': (16, 120, 50),
            'Grade B': (14, 116, 144),
            'Grade C': (217, 119, 6),
            'Grade D': (185, 28, 28),
        }.get(data['predicted_grade'], (10, 80, 40))

        draw.rectangle([x0 + 10, y0 + 215, x0 + tile_w - 10, y0 + 245], fill=grade_color)
        draw.text((x0 + 16, y0 + 223), grade_text, fill=(255, 255, 255))
        draw.text((x0 + 14, y0 + 252), f"Item: {data['item_id']} ({data['view']})", fill=(60, 64, 75))
        draw.text((x0 + 14, y0 + 270), f"Cat: {cat_text}", fill=(40, 44, 55))

    grid_img.save(out_path, quality=92)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--no-tta', action='store_true')
    args = parser.parse_args()
    run_evaluation(use_tta=not args.no_tta)
