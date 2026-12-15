import base64
import io
import os
import sys
import unittest

from fastapi import HTTPException
from PIL import Image

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)
ML_SERVICE_DIR = os.path.join(ROOT_DIR, 'ml', 'service')
if ML_SERVICE_DIR not in sys.path:
    sys.path.insert(0, ML_SERVICE_DIR)

from ml.common.preprocessing import CATEGORIES, GRADES, make_tta_batch, preprocess_pil_image  # noqa: E402
import app as ml_app  # noqa: E402


def _make_jpeg_bytes(width: int = 120, height: int = 80, color=(90, 130, 170)) -> bytes:
    buf = io.BytesIO()
    Image.new('RGB', (width, height), color).save(buf, format='JPEG')
    return buf.getvalue()


class MlPreprocessingTests(unittest.TestCase):
    def test_aspect_preserving_square_padding_and_range(self):
        pil_img = Image.new('RGB', (320, 160), (20, 40, 60))
        tensor, resized = preprocess_pil_image(pil_img, img_size=(224, 224))
        self.assertEqual(tensor.shape, (224, 224, 3))
        self.assertEqual(resized.size, (224, 224))
        self.assertGreaterEqual(float(tensor.min()), 0.0)
        self.assertLessEqual(float(tensor.max()), 1.0)

    def test_tta_batch_generates_expected_views(self):
        pil_img = Image.new('RGB', (224, 224), (100, 110, 120))
        tensor, _ = preprocess_pil_image(pil_img, img_size=(224, 224))
        batch = make_tta_batch(tensor, include_rotations=True)
        self.assertEqual(batch.shape, (4, 224, 224, 3))


class MlServiceEndpointTests(unittest.TestCase):
    def test_health_loads_model_and_metadata(self):
        health = ml_app.health()
        self.assertEqual(health['status'], 'healthy')
        self.assertTrue(health['model_loaded'])
        self.assertEqual(health['categories'], CATEGORIES)
        self.assertEqual(health['grades'], GRADES)

    def test_predict_json_single_and_multi_return_valid_schema(self):
        b64 = base64.b64encode(_make_jpeg_bytes()).decode('ascii')

        single = ml_app.predict_json(ml_app.Base64Request(image_base64=b64))
        self.assertTrue(single['success'])
        self.assertIn(single['category'], CATEGORIES)
        self.assertIn(single['grade'], GRADES)
        self.assertEqual(single['views_analyzed'], 1)

        multi = ml_app.predict_multi_json(
            ml_app.MultiBase64Request(images_base64=[b64, b64])
        )
        self.assertTrue(multi['success'])
        self.assertEqual(multi['views_analyzed'], 2)

    def test_predict_json_rejects_corrupt_bytes(self):
        bad_b64 = base64.b64encode(b'not-an-image').decode('ascii')
        with self.assertRaises(HTTPException) as ctx:
            ml_app.predict_json(ml_app.Base64Request(image_base64=bad_b64))
        self.assertEqual(ctx.exception.status_code, 400)


if __name__ == '__main__':
    unittest.main(verbosity=2)
