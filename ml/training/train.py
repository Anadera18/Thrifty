"""
Thrifty Dual-Head Multi-Task Training Pipeline (2-Stage Transfer Learning):
1. Clothing Category Classification (Shirt, T-Shirt, Pants, Jacket)
2. Condition Grading (Grade A, Grade B, Grade C, Grade D)

Key upgrades over baseline:
- Trains on real clothing photos from ml/data/labels.csv (drive_download/)
  plus optional external category photos in ml/data/external/<Category>/.
- Strict item-level train/val/test splits (front & back of the same item never leak).
- Consistent aspect-preserving square padding via ml/common/preprocessing.py.
- Strong orientation/lighting/cutout augmentation (including 90-deg rotations so
  horizontal flat-lay photos generalize to vertical mobile photos).
- Masked sample weights + balanced class weights per task.
- 2-stage training: frozen head warmup (1e-3) -> fine-tuning top backbone layers (3e-5).
- Per-image, TTA, and front+back per-item evaluation on unseen test items.
"""

from __future__ import annotations

import argparse
import collections
import json
import os
import random
import shutil
import sys
from typing import Dict, List, Optional, Tuple

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
import seaborn as sns
import tensorflow as tf
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter
from sklearn.metrics import classification_report, confusion_matrix, f1_score
from sklearn.utils.class_weight import compute_class_weight
from tensorflow.keras import layers, models, regularizers

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)

from ml.common.preprocessing import (
    CATEGORIES,
    GRADES,
    load_labels_manifest,
    make_tta_batch,
    preprocess_image_path,
    preprocess_pil_image,
)

SEED = 42
random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)


def apply_wear_proxy_transform(img: Image.Image, grade: str, rng: random.Random) -> Image.Image:
    """
    Creates realistic wear degradations on a REAL clothing photo when real grade
    labels in ml/data/labels.csv are not yet provided.
    Only used for training-set grade warmup until real grade labels are filled.
    """
    out = img.copy()
    w, h = out.size

    if grade == 'Grade A':
        out = ImageEnhance.Sharpness(out).enhance(rng.uniform(1.05, 1.25))
        out = ImageEnhance.Color(out).enhance(rng.uniform(1.02, 1.12))
    elif grade == 'Grade B':
        out = ImageEnhance.Color(out).enhance(rng.uniform(0.90, 0.98))
        out = ImageEnhance.Contrast(out).enhance(rng.uniform(0.92, 0.99))
    elif grade == 'Grade C':
        out = ImageEnhance.Color(out).enhance(rng.uniform(0.72, 0.84))
        out = ImageEnhance.Contrast(out).enhance(rng.uniform(0.80, 0.90))
        overlay = Image.new('RGBA', out.size, (0, 0, 0, 0))
        odraw = ImageDraw.Draw(overlay)
        for _ in range(rng.randint(1, 2)):
            cx = rng.randint(w // 4, 3 * w // 4)
            cy = rng.randint(h // 4, 3 * h // 4)
            rx = rng.randint(8, 18)
            ry = rng.randint(8, 18)
            odraw.ellipse(
                [cx - rx, cy - ry, cx + rx, cy + ry],
                fill=(175, 155, 125, rng.randint(55, 95)),
            )
        out = Image.alpha_composite(out.convert('RGBA'), overlay).convert('RGB')
        out = out.filter(ImageFilter.GaussianBlur(radius=0.5))
    elif grade == 'Grade D':
        out = ImageEnhance.Color(out).enhance(rng.uniform(0.55, 0.72))
        out = ImageEnhance.Contrast(out).enhance(rng.uniform(0.70, 0.84))
        overlay = Image.new('RGBA', out.size, (0, 0, 0, 0))
        odraw = ImageDraw.Draw(overlay)
        for _ in range(rng.randint(3, 6)):
            x1 = rng.randint(w // 4, 3 * w // 4)
            y1 = rng.randint(h // 4, 3 * h // 4)
            x2 = x1 + rng.randint(-24, 24)
            y2 = y1 + rng.randint(-24, 24)
            odraw.line([(x1, y1), (x2, y2)], fill=(95, 85, 75, 160), width=rng.randint(2, 4))
        for _ in range(rng.randint(2, 3)):
            cx = rng.randint(w // 4, 3 * w // 4)
            cy = rng.randint(h // 4, 3 * h // 4)
            r = rng.randint(10, 20)
            odraw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(135, 115, 90, 125))
        out = Image.alpha_composite(out.convert('RGBA'), overlay).convert('RGB')
        out = out.filter(ImageFilter.GaussianBlur(radius=0.7))

    return out


def load_real_dataset(
    labels_csv: str,
    images_dir: str,
    img_size: Tuple[int, int],
    external_dir: Optional[str] = None,
) -> Dict[str, List[dict]]:
    """Loads item-level splits from ml/data/labels.csv + optional external category folder."""
    rows = load_labels_manifest(labels_csv)
    if not rows:
        raise FileNotFoundError(
            f'Manifest not found or empty: {labels_csv}. Run python ml/training/label_tool.py --init-only first.'
        )

    splits: Dict[str, List[dict]] = {'train': [], 'val': [], 'test': []}
    for r in rows:
        iid = (r.get('item_id') or '').strip()
        sp = (r.get('split') or 'train').strip()
        if sp not in splits:
            sp = 'train'
        cat = (r.get('category') or '').strip()
        grade = (r.get('grade') or '').strip()

        cat_idx = CATEGORIES.index(cat) if cat in CATEGORIES else -1
        grade_idx = GRADES.index(grade) if grade in GRADES else -1

        for view_key, col in (('front', 'front_file'), ('back', 'back_file')):
            fname = (r.get(col) or '').strip()
            if not fname:
                continue
            fpath = os.path.join(images_dir, fname)
            if not os.path.isfile(fpath):
                continue
            tensor, pil_sq = preprocess_image_path(fpath, img_size=img_size)
            splits[sp].append({
                'item_id': iid,
                'view': view_key,
                'filename': fname,
                'tensor': tensor,
                'pil_sq': pil_sq,
                'cat_idx': cat_idx,
                'grade_idx': grade_idx,
                'source': 'drive_real',
            })

    # Optional external category photos (e.g. ml/data/external/Shirt/*.jpg)
    if external_dir and os.path.isdir(external_dir):
        rng = random.Random(SEED)
        ext_count = 0
        for cat_name in CATEGORIES:
            cat_folder = os.path.join(external_dir, cat_name)
            if not os.path.isdir(cat_folder):
                continue
            cat_idx = CATEGORIES.index(cat_name)
            ext_files = sorted([
                f for f in os.listdir(cat_folder)
                if f.lower().endswith(('.jpg', '.jpeg', '.png', '.webp'))
            ])
            rng.shuffle(ext_files)
            n_val = max(1, int(len(ext_files) * 0.15)) if len(ext_files) >= 10 else 0
            for idx, fname in enumerate(ext_files):
                fpath = os.path.join(cat_folder, fname)
                try:
                    tensor, pil_sq = preprocess_image_path(fpath, img_size=img_size)
                    sp = 'val' if idx < n_val else 'train'
                    splits[sp].append({
                        'item_id': f'EXT_{cat_name}_{idx:04d}',
                        'view': 'single',
                        'filename': fname,
                        'tensor': tensor,
                        'pil_sq': pil_sq,
                        'cat_idx': cat_idx,
                        'grade_idx': -1,
                        'source': 'external_real',
                    })
                    ext_count += 1
                except Exception as e:
                    print(f'Skipping external image {fpath}: {e}')
        if ext_count:
            print(f'Loaded {ext_count} external real category images from {external_dir}')

    return splits


def build_tf_dataset(
    samples: List[dict],
    img_size: Tuple[int, int],
    batch_size: int,
    training: bool,
    grade_mode: str,
    cat_class_weights: Dict[int, float],
    grade_class_weights: Dict[int, float],
) -> tf.data.Dataset:
    """Builds a tf.data.Dataset with masked sample weights and domain augmentation."""
    X = np.stack([s['tensor'] for s in samples], axis=0).astype(np.float32)

    cat_raw = np.array([max(0, s['cat_idx']) for s in samples], dtype=np.int32)
    y_cat = tf.keras.utils.to_categorical(cat_raw, num_classes=len(CATEGORIES)).astype(np.float32)
    w_cat = np.array(
        [cat_class_weights.get(s['cat_idx'], 1.0) if s['cat_idx'] >= 0 else 0.0 for s in samples],
        dtype=np.float32,
    )

    grade_raw = np.array([max(0, s['grade_idx']) for s in samples], dtype=np.int32)
    y_grade = tf.keras.utils.to_categorical(grade_raw, num_classes=len(GRADES)).astype(np.float32)
    w_grade = np.array(
        [grade_class_weights.get(s['grade_idx'], 1.0) if s['grade_idx'] >= 0 else 0.0 for s in samples],
        dtype=np.float32,
    )

    ds = tf.data.Dataset.from_tensor_slices((
        X,
        {'category_output': y_cat, 'grade_output': y_grade},
        {'category_output': w_cat, 'grade_output': w_grade},
    ))

    if training:
        h, w = img_size

        def augment_single(img, labels, weights):
            # Discrete 90-degree rotations bridge horizontal flat-lay & vertical mobile shots
            k = tf.random.uniform([], minval=0, maxval=4, dtype=tf.int32)
            img = tf.image.rot90(img, k=k)
            img = tf.image.random_flip_left_right(img)
            img = tf.image.random_flip_up_down(img)

            # Diverse lighting & exposure augmentation (warm/cool cast, brightness, contrast, gamma)
            # so indoor store lights, shadows, and daylight don't skew category or condition grade.
            if grade_mode == 'real_labels':
                img = tf.image.random_brightness(img, max_delta=0.14)
                img = tf.image.random_contrast(img, lower=0.82, upper=1.18)
                img = tf.image.random_saturation(img, lower=0.85, upper=1.15)
                img = tf.image.random_hue(img, max_delta=0.03)
                gamma = tf.random.uniform([], 0.85, 1.18)
                img = tf.pow(tf.clip_by_value(img, 1e-5, 1.0), gamma)
            else:
                img = tf.image.random_brightness(img, max_delta=0.16)
                img = tf.image.random_contrast(img, lower=0.80, upper=1.20)
                img = tf.image.random_saturation(img, lower=0.82, upper=1.18)
                img = tf.image.random_hue(img, max_delta=0.04)

            # Random cutout box (35% chance) to reduce reliance on background grid
            do_cutout = tf.random.uniform([]) < 0.35
            if do_cutout:
                box_h = tf.random.uniform([], int(h * 0.08), int(h * 0.18), dtype=tf.int32)
                box_w = tf.random.uniform([], int(w * 0.08), int(w * 0.18), dtype=tf.int32)
                y0 = tf.random.uniform([], 0, h - box_h, dtype=tf.int32)
                x0 = tf.random.uniform([], 0, w - box_w, dtype=tf.int32)
                mask_y = tf.logical_and(tf.range(h) >= y0, tf.range(h) < y0 + box_h)
                mask_x = tf.logical_and(tf.range(w) >= x0, tf.range(w) < x0 + box_w)
                box_mask = tf.cast(tf.logical_and(mask_y[:, None], mask_x[None, :]), tf.float32)[:, :, None]
                fill_val = tf.random.uniform([1, 1, 3], 0.35, 0.85)
                img = img * (1.0 - box_mask) + fill_val * box_mask

            img = tf.clip_by_value(img, 0.0, 1.0)
            return img, labels, weights

        def augment_batch(imgs, labels, weights):
            # Gentle vectorized zoom + shift so silhouettes (pants waist/cuffs) stay intact
            bsz = tf.shape(imgs)[0]
            scale = tf.random.uniform([bsz], 0.92, 1.0)
            max_off = 1.0 - scale
            y1 = tf.random.uniform([bsz], 0.0, max_off)
            x1 = tf.random.uniform([bsz], 0.0, max_off)
            boxes = tf.stack([y1, x1, y1 + scale, x1 + scale], axis=1)
            box_indices = tf.range(bsz, dtype=tf.int32)
            imgs = tf.image.crop_and_resize(imgs, boxes, box_indices, [h, w], method='bilinear')
            imgs = tf.clip_by_value(imgs, 0.0, 1.0)
            return imgs, labels, weights

        ds = ds.shuffle(buffer_size=len(samples), seed=SEED, reshuffle_each_iteration=True)
        ds = ds.map(augment_single, num_parallel_calls=tf.data.AUTOTUNE)
        ds = ds.batch(batch_size)
        ds = ds.map(augment_batch, num_parallel_calls=tf.data.AUTOTUNE)
        return ds.prefetch(tf.data.AUTOTUNE)

    return ds.batch(batch_size).prefetch(tf.data.AUTOTUNE)


def build_multitask_model(
    backbone_name: str = 'mobilenetv2',
    img_size: Tuple[int, int] = (224, 224),
):
    """
    Builds Dual-Head Multi-Task network with Avg+Max pooling and dedicated task heads.
    Inputs are always [0, 1] float32 (H, W, 3) for consistent Keras & TFLite serving.
    """
    input_shape = (img_size[0], img_size[1], 3)
    inputs = layers.Input(shape=input_shape, name='clothing_image_input')

    if backbone_name == 'efficientnetb0':
        base_model = tf.keras.applications.EfficientNetB0(
            input_shape=input_shape,
            include_top=False,
            weights='imagenet',
        )
        # EfficientNetB0 includes its own Rescaling(1./255) -> expects [0, 255]
        x = layers.Rescaling(scale=255.0, offset=0.0, name='input_scaling')(inputs)
    else:
        base_model = tf.keras.applications.MobileNetV2(
            input_shape=input_shape,
            include_top=False,
            weights='imagenet',
        )
        # MobileNetV2 expects [-1, 1]
        x = layers.Rescaling(scale=2.0, offset=-1.0, name='input_scaling')(inputs)

    base_model.trainable = False
    features = base_model(x, training=False)
    # Drop correlated spatial regions so heads cannot memorize background grid/hanger artifacts
    features = layers.SpatialDropout2D(0.20, name='spatial_dropout')(features)

    # Combine global average (silhouette/color) and max pooling (collars/buttons/defects)
    gap = layers.GlobalAveragePooling2D(name='global_avg_pooling')(features)
    gmp = layers.GlobalMaxPooling2D(name='global_max_pooling')(features)
    pooled = layers.Concatenate(name='feature_concat')([gap, gmp])
    pooled = layers.BatchNormalization(name='pooled_bn')(pooled)
    pooled = layers.Dropout(0.45, name='pooled_dropout')(pooled)

    reg = regularizers.l2(2.5e-4)

    # Head 1: Compact Category Classification head
    cat_branch = layers.Dense(64, activation='relu', kernel_regularizer=reg, name='category_dense')(pooled)
    cat_branch = layers.BatchNormalization(name='category_bn')(cat_branch)
    cat_branch = layers.Dropout(0.45, name='category_dropout')(cat_branch)
    cat_output = layers.Dense(len(CATEGORIES), activation='softmax', name='category_output')(cat_branch)

    # Head 2: Strongly regularized Condition Grading head
    grade_branch = layers.Dense(64, activation='relu', kernel_regularizer=reg, name='grade_dense')(pooled)
    grade_branch = layers.BatchNormalization(name='grade_bn')(grade_branch)
    grade_branch = layers.Dropout(0.50, name='grade_dropout')(grade_branch)
    grade_output = layers.Dense(len(GRADES), activation='softmax', name='grade_output')(grade_branch)

    model = models.Model(
        inputs=inputs,
        outputs={'category_output': cat_output, 'grade_output': grade_output},
        name=f'Thrifty_{backbone_name}_MultiTask',
    )
    return model, base_model


def compile_model(model: tf.keras.Model, learning_rate: float, grade_loss_weight: float) -> None:
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=learning_rate, clipnorm=1.0),
        loss={
            'category_output': tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.08),
            'grade_output': tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.08),
        },
        loss_weights={
            'category_output': 1.0,
            'grade_output': grade_loss_weight,
        },
        weighted_metrics={
            'category_output': ['accuracy'],
            'grade_output': ['accuracy'],
        },
    )


def _balanced_weights(indices: List[int], n_classes: int) -> Dict[int, float]:
    valid = [i for i in indices if 0 <= i < n_classes]
    if not valid:
        return {c: 1.0 for c in range(n_classes)}
    present = np.unique(valid)
    cw = compute_class_weight('balanced', classes=present, y=np.array(valid))
    # Smooth & cap weights so rare classes don't trigger spurious category shortcuts
    cw = np.clip(np.sqrt(cw), 0.75, 1.8)
    weights = {int(c): float(w) for c, w in zip(present, cw)}
    for c in range(n_classes):
        weights.setdefault(c, 1.0)
    return weights


def predict_with_tta(model: tf.keras.Model, tensors: np.ndarray, use_tta: bool = True) -> Tuple[np.ndarray, np.ndarray]:
    """Runs single-view or batched 4-view TTA inference and returns averaged probabilities."""
    if not use_tta:
        preds = model.predict(tensors, batch_size=64, verbose=0)
        return preds['category_output'], preds['grade_output']

    n_views = 4
    all_views = np.concatenate([make_tta_batch(t, include_rotations=True) for t in tensors], axis=0)
    preds = model.predict(all_views, batch_size=64, verbose=0)
    cat_probs = preds['category_output'].reshape(len(tensors), n_views, -1).mean(axis=1)
    grade_probs = preds['grade_output'].reshape(len(tensors), n_views, -1).mean(axis=1)
    return cat_probs, grade_probs


def combine_histories(h1: dict, h2: dict) -> dict:
    merged = {}
    keys = set(h1.keys()) | set(h2.keys())
    for k in keys:
        merged[k] = list(h1.get(k, [])) + list(h2.get(k, []))
    return merged


def main():
    parser = argparse.ArgumentParser(description='Thrifty 2-Stage Multi-Task Model Trainer')
    parser.add_argument('--backbone', choices=['mobilenetv2', 'efficientnetb0'], default='mobilenetv2')
    parser.add_argument('--img-size', type=int, default=224)
    parser.add_argument('--batch-size', type=int, default=24)
    parser.add_argument('--epochs-stage1', type=int, default=10)
    parser.add_argument('--epochs-stage2', type=int, default=16)
    parser.add_argument('--unfreeze-layers', type=int, default=36)
    parser.add_argument('--lr-stage1', type=float, default=6e-4)
    parser.add_argument('--lr-stage2', type=float, default=2e-5)
    parser.add_argument('--no-tta-eval', action='store_true')
    args = parser.parse_args()

    img_size = (args.img_size, args.img_size)
    labels_csv = os.path.join(ROOT_DIR, 'ml', 'data', 'labels.csv')
    images_dir = os.path.join(ROOT_DIR, 'ml', 'data', 'drive_download')
    external_dir = os.path.join(ROOT_DIR, 'ml', 'data', 'external')
    models_dir = os.path.join(ROOT_DIR, 'ml', 'models')
    reports_dir = os.path.join(ROOT_DIR, 'ml', 'reports')
    results_dir = os.path.join(ROOT_DIR, 'ml', 'results')
    os.makedirs(models_dir, exist_ok=True)
    os.makedirs(reports_dir, exist_ok=True)
    os.makedirs(results_dir, exist_ok=True)

    print('=' * 70)
    print(f'Thrifty AI 2-Stage Training Pipeline | Backbone: {args.backbone} | Size: {img_size}')
    print('=' * 70)

    splits = load_real_dataset(labels_csv, images_dir, img_size=img_size, external_dir=external_dir)
    train_samples = splits['train']
    val_samples = splits['val']
    test_samples = splits['test']

    print(f'Loaded real image samples (item-level splits):')
    print(f'  Train: {len(train_samples)} images')
    print(f'  Val:   {len(val_samples)} images')
    print(f'  Test:  {len(test_samples)} images')

    # Determine whether real ground-truth grade labels are available
    real_grade_train = [s for s in train_samples if s['grade_idx'] >= 0]
    real_grade_val = [s for s in val_samples if s['grade_idx'] >= 0]
    real_grade_test = [s for s in test_samples if s['grade_idx'] >= 0]
    train_grade_classes = len(set(s['grade_idx'] for s in real_grade_train))
    eval_grade_classes = len(set(s['grade_idx'] for s in real_grade_val + real_grade_test))

    if len(real_grade_train) >= 24 and train_grade_classes >= 2 and len(real_grade_val) >= 4 and eval_grade_classes >= 2:
        grade_mode = 'real_labels'
        grade_loss_weight = 0.80
        print(f'Grade training mode: REAL LABELS ({len(real_grade_train)} train, {len(real_grade_val)} val, {len(real_grade_test)} test)')

        # Debias rare grades (e.g. Grade D/C) in TRAIN split ONLY by generating wear-augmented
        # examples across underrepresented categories (e.g. Shirt, T-Shirt, Jacket) so the model
        # learns actual defects/fading rather than a spurious "Pants == Grade D" shortcut.
        rng = random.Random(SEED)
        grade_counts_tr = collections.Counter(s['grade_idx'] for s in real_grade_train)
        target_min = 48
        debias_train = []
        clean_train_pool = [s for s in train_samples if s['source'] == 'drive_real' and s['grade_idx'] in (0, 1)]
        for g_idx in range(len(GRADES)):
            cur_n = grade_counts_tr.get(g_idx, 0)
            if cur_n < target_min and clean_train_pool:
                need = target_min - cur_n
                # Prefer categories that have fewer real samples in this grade
                cat_in_g = collections.Counter(s['cat_idx'] for s in real_grade_train if s['grade_idx'] == g_idx)
                sorted_pool = sorted(clean_train_pool, key=lambda s: (cat_in_g.get(s['cat_idx'], 0), rng.random()))
                for i in range(need):
                    src = sorted_pool[i % len(sorted_pool)]
                    cat_in_g[src['cat_idx']] += 1
                    degraded_pil = apply_wear_proxy_transform(src['pil_sq'], GRADES[g_idx], rng)
                    degraded_tensor, _ = preprocess_pil_image(degraded_pil, img_size=img_size)
                    debias_train.append({
                        'item_id': src['item_id'],
                        'view': src['view'],
                        'filename': src['filename'],
                        'tensor': degraded_tensor,
                        'pil_sq': degraded_pil,
                        'cat_idx': -1,  # keep Category strictly supervised on unmodified real photos
                        'grade_idx': g_idx,
                        'source': 'wear_debias_train',
                    })
        if debias_train:
            train_samples = train_samples + debias_train
            print(f'Added {len(debias_train)} train-only minority grade debias samples across Shirt/T-Shirt/Jacket/Pants')
    else:
        grade_mode = 'wear_proxy_pending_real_labels'
        grade_loss_weight = 0.6
        print(
            f'Grade training mode: WEAR PROXY (real grade labels: {len(real_grade_train)} train). '
            'Label real grades with ml/training/label_tool.py to unlock true Grade accuracy.'
        )
        rng = random.Random(SEED)
        proxy_train = []
        proxy_val = []
        proxy_test = []
        # Generate wear-proxy grade samples from real clothes strictly within each split
        # (capped at 160 train / 40 val / 40 test so training stays fast and balanced)
        for sp_src, sp_dst, max_n in (
            (train_samples, proxy_train, 160),
            (val_samples, proxy_val, 40),
            (test_samples, proxy_test, 40),
        ):
            real_items = [s for s in sp_src if s['source'] == 'drive_real']
            rng.shuffle(real_items)
            for idx, s in enumerate(real_items[:max_n]):
                g_idx = idx % len(GRADES)
                degraded_pil = apply_wear_proxy_transform(s['pil_sq'], GRADES[g_idx], rng)
                degraded_tensor, _ = preprocess_pil_image(degraded_pil, img_size=img_size)
                sp_dst.append({
                    'item_id': s['item_id'],
                    'view': s['view'],
                    'filename': s['filename'],
                    'tensor': degraded_tensor,
                    'pil_sq': degraded_pil,
                    'cat_idx': -1,  # keep Category strictly supervised on unmodified real photos
                    'grade_idx': g_idx,
                    'source': 'wear_proxy',
                })
        train_samples = train_samples + proxy_train
        val_samples_grade_proxy = proxy_val
        test_samples_grade_proxy = proxy_test

    cat_cw = _balanced_weights([s['cat_idx'] for s in train_samples if s['cat_idx'] >= 0], len(CATEGORIES))
    grade_cw = _balanced_weights([s['grade_idx'] for s in train_samples if s['grade_idx'] >= 0], len(GRADES))
    print('Category class weights:', {CATEGORIES[k]: round(v, 3) for k, v in cat_cw.items()})
    print('Grade class weights:   ', {GRADES[k]: round(v, 3) for k, v in grade_cw.items()})

    train_ds = build_tf_dataset(
        train_samples, img_size, args.batch_size, training=True,
        grade_mode=grade_mode, cat_class_weights=cat_cw, grade_class_weights=grade_cw,
    )
    val_ds = build_tf_dataset(
        val_samples, img_size, args.batch_size, training=False,
        grade_mode=grade_mode, cat_class_weights=cat_cw, grade_class_weights=grade_cw,
    )

    model, base_model = build_multitask_model(backbone_name=args.backbone, img_size=img_size)

    # ---------------- STAGE 1: Head Warmup ----------------
    print('\n--- Stage 1: Training Task Heads (Backbone Frozen) ---')
    compile_model(model, learning_rate=args.lr_stage1, grade_loss_weight=grade_loss_weight)
    best_ckpt = os.path.join(models_dir, '_best_checkpoint.weights.h5')
    if os.path.exists(best_ckpt):
        os.remove(best_ckpt)
    monitor_metric = 'val_loss'
    cb1 = [
        tf.keras.callbacks.ModelCheckpoint(
            best_ckpt, monitor=monitor_metric, mode='min', save_best_only=True, save_weights_only=True, verbose=1
        ),
        tf.keras.callbacks.EarlyStopping(monitor=monitor_metric, mode='min', patience=4, restore_best_weights=True, verbose=1),
        tf.keras.callbacks.ReduceLROnPlateau(monitor=monitor_metric, mode='min', factor=0.5, patience=2, min_lr=1e-5, verbose=1),
    ]
    h1 = model.fit(train_ds, validation_data=val_ds, epochs=args.epochs_stage1, callbacks=cb1, verbose=1)

    # ---------------- STAGE 2: Backbone Fine-Tuning ----------------
    print(f'\n--- Stage 2: Fine-Tuning Top {args.unfreeze_layers} Backbone Layers ---')
    base_model.trainable = True
    n_layers = len(base_model.layers)
    freeze_until = max(0, n_layers - args.unfreeze_layers)
    for i, layer in enumerate(base_model.layers):
        if i < freeze_until or isinstance(layer, layers.BatchNormalization):
            layer.trainable = False
        else:
            layer.trainable = True

    compile_model(model, learning_rate=args.lr_stage2, grade_loss_weight=grade_loss_weight)
    s2_monitor = 'val_loss' if grade_mode == 'real_labels' else 'val_category_output_accuracy'
    s2_mode = 'min' if s2_monitor == 'val_loss' else 'max'
    cb2 = [
        tf.keras.callbacks.ModelCheckpoint(
            best_ckpt, monitor=monitor_metric, mode='min', save_best_only=True, save_weights_only=True, verbose=1
        ),
        tf.keras.callbacks.EarlyStopping(monitor=s2_monitor, mode=s2_mode, patience=5, restore_best_weights=True, verbose=1),
        tf.keras.callbacks.ReduceLROnPlateau(monitor='val_loss', mode='min', factor=0.5, patience=3, min_lr=1e-6, verbose=1),
    ]
    h2 = model.fit(train_ds, validation_data=val_ds, epochs=args.epochs_stage2, callbacks=cb2, verbose=1)
    if os.path.exists(best_ckpt):
        print(f'Restoring overall best checkpoint across Stage 1+2: {best_ckpt}')
        model.load_weights(best_ckpt)
        os.remove(best_ckpt)
    history = combine_histories(h1.history, h2.history)

    # ---------------- EVALUATION ON UNSEEN TEST SPLIT ----------------
    print('\n--- Evaluating on Unseen Real Test Split ---')
    X_test = np.stack([s['tensor'] for s in test_samples], axis=0).astype(np.float32)
    y_test_cat = np.array([s['cat_idx'] for s in test_samples], dtype=np.int32)

    cat_probs_single, grade_probs_single = predict_with_tta(model, X_test, use_tta=False)
    cat_probs_tta, grade_probs_tta = predict_with_tta(model, X_test, use_tta=not args.no_tta_eval)

    pred_cat_single = np.argmax(cat_probs_single, axis=1)
    pred_cat_tta = np.argmax(cat_probs_tta, axis=1)
    cat_acc_single = float(np.mean(pred_cat_single == y_test_cat))
    cat_acc_tta = float(np.mean(pred_cat_tta == y_test_cat))

    # Item-level combined front + back prediction on test split
    by_item = collections.defaultdict(list)
    for idx, s in enumerate(test_samples):
        by_item[s['item_id']].append((s, cat_probs_tta[idx], grade_probs_tta[idx]))

    item_true_cat, item_pred_cat = [], []
    item_true_grade, item_pred_grade = [], []
    for iid, entries in sorted(by_item.items()):
        avg_cat = np.mean([e[1] for e in entries], axis=0)
        avg_grade = np.mean([e[2] for e in entries], axis=0)
        item_true_cat.append(entries[0][0]['cat_idx'])
        item_pred_cat.append(int(np.argmax(avg_cat)))
        if entries[0][0]['grade_idx'] >= 0:
            item_true_grade.append(entries[0][0]['grade_idx'])
            item_pred_grade.append(int(np.argmax(avg_grade)))

    item_cat_acc = float(np.mean(np.array(item_pred_cat) == np.array(item_true_cat)))
    cat_macro_f1 = float(f1_score(y_test_cat, pred_cat_tta, average='macro'))

    print(f'Real Test Category Accuracy (Single view): {cat_acc_single * 100:.2f}%')
    print(f'Real Test Category Accuracy (4-view TTA):  {cat_acc_tta * 100:.2f}% (Macro F1: {cat_macro_f1 * 100:.2f}%)')
    print(f'Real Test Category Accuracy (Front+Back):  {item_cat_acc * 100:.2f}% ({len(item_true_cat)} unseen items)')

    cat_report = classification_report(y_test_cat, pred_cat_tta, target_names=CATEGORIES, output_dict=True, zero_division=0)

    # Condition Grade Evaluation
    real_grade_eval_available = False
    grade_acc = None
    item_grade_acc = None
    binary_grade_acc = None
    adj_grade_acc = None
    grade_report = {}
    cm_grade = np.zeros((len(GRADES), len(GRADES)), dtype=int)

    if grade_mode == 'real_labels' and len(real_grade_test) > 0:
        real_grade_eval_available = True
        g_indices = [i for i, s in enumerate(test_samples) if s['grade_idx'] >= 0]
        y_test_grade = np.array([test_samples[i]['grade_idx'] for i in g_indices], dtype=np.int32)
        pred_grade_tta = np.argmax(grade_probs_tta[g_indices], axis=1)
        grade_acc = float(np.mean(pred_grade_tta == y_test_grade))
        binary_grade_acc = float(np.mean((pred_grade_tta >= 2) == (y_test_grade >= 2)))
        adj_grade_acc = float(np.mean(np.abs(pred_grade_tta - y_test_grade) <= 1))
        if item_true_grade:
            item_grade_acc = float(np.mean(np.array(item_pred_grade) == np.array(item_true_grade)))
        grade_report = classification_report(
            y_test_grade, pred_grade_tta, labels=list(range(len(GRADES))), target_names=GRADES, output_dict=True, zero_division=0
        )
        cm_grade = confusion_matrix(y_test_grade, pred_grade_tta, labels=list(range(len(GRADES))))
        print(f'Real Test Grade Accuracy:                  {grade_acc * 100:.2f}%')
        print(f'Real Test Grade Accuracy (Front+Back):     {(item_grade_acc or 0) * 100:.2f}%')
        print(f'Real Test Grade Binary (A/B vs C/D):       {binary_grade_acc * 100:.2f}%')
        print(f'Real Test Grade Within +-1 Grade:          {adj_grade_acc * 100:.2f}%')
    else:
        # Evaluate only on held-out wear-proxy test images and explicitly label as proxy
        X_proxy_test = np.stack([s['tensor'] for s in test_samples_grade_proxy], axis=0).astype(np.float32)
        y_proxy_grade = np.array([s['grade_idx'] for s in test_samples_grade_proxy], dtype=np.int32)
        _, gp_proxy = predict_with_tta(model, X_proxy_test, use_tta=False)
        pred_proxy = np.argmax(gp_proxy, axis=1)
        proxy_acc = float(np.mean(pred_proxy == y_proxy_grade))
        grade_report = classification_report(
            y_proxy_grade, pred_proxy, labels=list(range(len(GRADES))), target_names=GRADES, output_dict=True, zero_division=0
        )
        cm_grade = confusion_matrix(y_proxy_grade, pred_proxy, labels=list(range(len(GRADES))))
        print(f'Wear-Proxy Test Grade Accuracy (NOT real ground truth): {proxy_acc * 100:.2f}%')

    # Save Evaluation Report
    report_summary = {
        'model_name': f'Thrifty_{args.backbone}_MultiTask',
        'backbone': args.backbone,
        'img_size': list(img_size),
        'grade_mode': grade_mode,
        'real_grade_eval_available': real_grade_eval_available,
        'real_grade_labeled_items': len({s['item_id'] for s in real_grade_train + real_grade_val + real_grade_test}),
        'metrics': {
            'category_accuracy': cat_acc_tta,
            'category_accuracy_single_view': cat_acc_single,
            'category_accuracy_item_combined': item_cat_acc,
            'category_macro_f1': cat_macro_f1,
            'grade_accuracy': grade_acc if real_grade_eval_available else None,
            'grade_accuracy_item_combined': item_grade_acc,
            'grade_binary_accuracy_ab_vs_cd': binary_grade_acc,
            'grade_within_one_accuracy': adj_grade_acc,
            'grade_proxy_accuracy': None if real_grade_eval_available else proxy_acc,
            'category_report': cat_report,
            'grade_report': grade_report,
        },
    }
    with open(os.path.join(reports_dir, 'evaluation_report.json'), 'w', encoding='utf-8') as f:
        json.dump(report_summary, f, indent=2)

    # Plot Confusion Matrices
    fig, axes = plt.subplots(1, 2, figsize=(14, 5))
    cm_cat = confusion_matrix(y_test_cat, pred_cat_tta, labels=list(range(len(CATEGORIES))))
    sns.heatmap(cm_cat, annot=True, fmt='d', cmap='Blues', xticklabels=CATEGORIES, yticklabels=CATEGORIES, ax=axes[0])
    axes[0].set_title(f'Real Test Category CM (Acc: {cat_acc_tta * 100:.1f}%)')
    axes[0].set_ylabel('True Label')
    axes[0].set_xlabel('Predicted Label')

    sns.heatmap(cm_grade, annot=True, fmt='d', cmap='Greens', xticklabels=GRADES, yticklabels=GRADES, ax=axes[1])
    if real_grade_eval_available:
        axes[1].set_title(f'Real Test Grade CM (Acc: {grade_acc * 100:.1f}%)')
    else:
        axes[1].set_title(f'Wear-Proxy Grade CM (Pending Real Labels: {proxy_acc * 100:.1f}%)')
    axes[1].set_ylabel('True Label')
    axes[1].set_xlabel('Predicted Label')
    plt.tight_layout()
    plt.savefig(os.path.join(reports_dir, 'confusion_matrix.png'), dpi=200)
    plt.close()

    # Plot Training Curves
    fig, axes = plt.subplots(1, 2, figsize=(14, 4))
    cat_acc_key = next((k for k in history if k.endswith('category_output_accuracy') and not k.startswith('val_')), None)
    val_cat_acc_key = next((k for k in history if k.startswith('val_') and k.endswith('category_output_accuracy')), None)
    grade_acc_key = next((k for k in history if k.endswith('grade_output_accuracy') and not k.startswith('val_')), None)
    val_grade_acc_key = next((k for k in history if k.startswith('val_') and k.endswith('grade_output_accuracy')), None)

    if cat_acc_key:
        axes[0].plot(history[cat_acc_key], label='Train Cat Acc')
    if val_cat_acc_key:
        axes[0].plot(history[val_cat_acc_key], label='Val Cat Acc')
    if grade_acc_key:
        axes[0].plot(history[grade_acc_key], label='Train Grade Acc')
    if val_grade_acc_key and real_grade_eval_available:
        axes[0].plot(history[val_grade_acc_key], label='Val Grade Acc')
    stage1_len = len(h1.history.get('loss', []))
    if stage1_len > 0:
        axes[0].axvline(stage1_len - 0.5, color='gray', linestyle='--', alpha=0.6, label='Stage 2 Fine-Tune')
    axes[0].set_title('2-Stage Training & Validation Accuracy')
    axes[0].set_xlabel('Epoch')
    axes[0].set_ylabel('Accuracy')
    axes[0].legend()

    axes[1].plot(history.get('loss', []), label='Total Train Loss')
    axes[1].plot(history.get('val_loss', []), label='Total Val Loss')
    if stage1_len > 0:
        axes[1].axvline(stage1_len - 0.5, color='gray', linestyle='--', alpha=0.6, label='Stage 2 Fine-Tune')
    axes[1].set_title('2-Stage Training & Validation Loss')
    axes[1].set_xlabel('Epoch')
    axes[1].set_ylabel('Loss')
    axes[1].legend()

    plt.tight_layout()
    plt.savefig(os.path.join(reports_dir, 'training_curves.png'), dpi=200)
    plt.close()

    # Save Keras Model + Metadata
    keras_path = os.path.join(models_dir, 'thrifty_model.keras')
    model.save(keras_path)
    print(f'\nSaved Keras model: {keras_path}')

    metadata = {
        'model_name': f'Thrifty {args.backbone} Dual-Head (2-Stage)',
        'backbone': f'{args.backbone} (ImageNet pretrained + fine-tuned)',
        'categories': CATEGORIES,
        'grades': GRADES,
        'grade_descriptions': {
            'Grade A': 'Like New - Clothing appears almost new, with little to no visible sign of use.',
            'Grade B': 'Very Good - Clothing shows minor visible signs of use but remains in very good condition.',
            'Grade C': 'Good / Usable - Clothing shows visible signs of use or minor defects but remains fully usable.',
            'Grade D': 'Significant Wear - Clothing shows noticeable visible defects or substantial signs of wear.',
        },
        'preprocessing': 'exif_transpose + border_median_square_pad + resize + [0,1]_float32',
        'grade_mode': grade_mode,
        'real_grade_eval_available': real_grade_eval_available,
        'test_category_accuracy': round(cat_acc_tta, 4),
        'test_category_accuracy_single_view': round(cat_acc_single, 4),
        'test_category_accuracy_item_combined': round(item_cat_acc, 4),
        'test_grade_accuracy': round(grade_acc, 4) if real_grade_eval_available else None,
        'input_shape': [img_size[0], img_size[1], 3],
    }
    with open(os.path.join(models_dir, 'metadata.json'), 'w', encoding='utf-8') as f:
        json.dump(metadata, f, indent=2)

    # Export Optimized TFLite Model
    print('Exporting Optimized TFLite Model...')
    try:
        converter = tf.lite.TFLiteConverter.from_keras_model(model)
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        tflite_model = converter.convert()
        tflite_path = os.path.join(models_dir, 'thrifty_model.tflite')
        with open(tflite_path, 'wb') as f:
            f.write(tflite_model)
        print(f'Exported TFLite Model: {tflite_path} ({len(tflite_model) / 1024:.1f} KB)')
    except Exception as e:
        print(f'TFLite export error: {e}')

    for rf in ['evaluation_report.json', 'confusion_matrix.png', 'training_curves.png']:
        src = os.path.join(reports_dir, rf)
        if os.path.exists(src):
            shutil.copy2(src, os.path.join(results_dir, rf))
    print('Mirrored evaluation reports to ml/results/')


if __name__ == '__main__':
    main()
