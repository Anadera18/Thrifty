"""Shared image preprocessing and label manifest helpers for Thrifty ML."""

from __future__ import annotations

import csv
import os
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image, ImageOps

CATEGORIES = ['Shirt', 'T-Shirt', 'Pants', 'Jacket']
GRADES = ['Grade A', 'Grade B', 'Grade C', 'Grade D']
DEFAULT_IMG_SIZE = (224, 224)


def _border_median_color(img: Image.Image) -> Tuple[int, int, int]:
    """Computes a neutral border median color so square padding blends naturally."""
    arr = np.asarray(img, dtype=np.uint8)
    if arr.ndim != 3 or arr.shape[2] < 3:
        return (240, 240, 240)
    top = arr[0, :, :3]
    bottom = arr[-1, :, :3]
    left = arr[:, 0, :3]
    right = arr[:, -1, :3]
    border = np.concatenate([top, bottom, left, right], axis=0)
    med = np.median(border, axis=0)
    return (int(med[0]), int(med[1]), int(med[2]))


def preprocess_pil_image(
    img: Image.Image,
    img_size: Tuple[int, int] = DEFAULT_IMG_SIZE,
) -> Tuple[np.ndarray, Image.Image]:
    """
    Applies consistent aspect-preserving square padding and normalization:
    1. Respects EXIF camera orientation (important for mobile uploads).
    2. Converts to RGB.
    3. Pads to square using border median color (prevents cutting sleeves/cuffs
       on 16:9 photos and prevents aspect-ratio distortion).
    4. Resizes to target img_size and normalizes pixels to [0, 1] float32.
    """
    transposed = ImageOps.exif_transpose(img).convert('RGB')
    max_dim = max(transposed.size)
    bg_color = _border_median_color(transposed)
    squared = ImageOps.pad(
        transposed,
        (max_dim, max_dim),
        method=Image.Resampling.BILINEAR,
        color=bg_color,
        centering=(0.5, 0.5),
    )
    resized = squared.resize(img_size, Image.Resampling.BILINEAR)
    tensor = np.asarray(resized, dtype=np.float32) / 255.0
    return tensor, resized


def preprocess_image_path(
    img_path: str,
    img_size: Tuple[int, int] = DEFAULT_IMG_SIZE,
) -> Tuple[np.ndarray, Image.Image]:
    """Loads an image from disk and preprocesses it consistently."""
    with Image.open(img_path) as img:
        return preprocess_pil_image(img, img_size=img_size)


def make_tta_batch(
    tensor: np.ndarray,
    include_rotations: bool = True,
) -> np.ndarray:
    """
    Builds a small Test-Time Augmentation batch (H, W, 3) -> (N, H, W, 3).
    Includes horizontal flip and 90/270 degree rotations so upright mobile photos
    and horizontal flat-lay photos produce consistent predictions.
    """
    base = tensor[0] if tensor.ndim == 4 else tensor
    views = [
        base,
        np.fliplr(base),
    ]
    if include_rotations:
        views.extend([
            np.rot90(base, k=1),
            np.rot90(base, k=3),
        ])
    return np.stack(views, axis=0).astype(np.float32)


def load_labels_manifest(csv_path: str) -> List[Dict[str, str]]:
    """Loads item-level label rows from ml/data/labels.csv if present."""
    if not os.path.exists(csv_path):
        return []
    with open(csv_path, 'r', encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))
