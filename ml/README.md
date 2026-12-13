# Thrifty — AI Condition Grading & Classification Workspace

Workspace Machine Learning untuk aplikasi **Thrifty (Location-Based Secondhand Fashion Marketplace with AI-Powered Clothing Condition Grading)**.

---

## 🎯 Ringkasan & Perbandingan Kinerja Model

Model dilatih ulang dalam mode **`real_labels`** menggunakan **545 foto pakaian bekas asli** (`273` item, tampilan depan & belakang) di `ml/data/drive_download/` dengan manifest `ml/data/labels.csv`:
- **Tugas AI/ML:**
  1. **Klasifikasi Kategori Pakaian:** 4 Kategori (`Shirt`, `T-Shirt`, `Pants`, `Jacket`).
  2. **Grading Kondisi Pakaian:** 4 Tingkatan Kondisi (`Grade A`, `Grade B`, `Grade C`, `Grade D`).
- **Arsitektur:** **MobileNetV2** Pretrained ImageNet (Dual-Head Multi-Task, `GlobalAveragePooling2D + GlobalMaxPooling2D`, 2-Stage Transfer Learning + Cross-Category Minority Grade Debiasing).
- **Perbandingan Akurasi pada Data Uji Foto Riil (Unseen Test Split — 42 item / 84 foto):**
  - **Sebelum (baseline sintetik poligon):**
    - Kategori: **35.00%** (`34.50%` keseluruhan), dan **490/545** foto kolaps ke `Grade D`.
  - **Sesudah (2-Stage Transfer Learning + Real Labels + TTA + Split per Item):**
    - **Kategori (Single-View):** **78.57%**
    - **Kategori (4-View TTA & Gabungan Depan+Belakang):** **85.71%** (Macro F1: **84.53%**; **95.96%** di seluruh 545 foto)
    - **Condition Grade (4-Kelas, Per-Foto / Gabungan Depan+Belakang):** **71.43%** / **73.81%** (**87.52%** di seluruh 545 foto)
    - **Condition Grade Binary (`Grade A/B` Good vs `Grade C/D` Worn):** **84.52%**
    - **Condition Grade Toleransi ±1 Tingkat:** **95.24%**

> *Catatan transparansi:* Label kondisi (`Grade A`–`D`) pada 273 item diisi melalui inspeksi visual foto depan & belakang 1280×720 berdasarkan rubrik kondisi Thrifty dan dapat ditinjau/disesuaikan kapan saja lewat `label_tool.py`.

---

## 📊 Hasil Visual Pengujian (Result PNG & Charts)

### 1. Confusion Matrix (Unseen Real Test Split)
![Confusion Matrix](reports/confusion_matrix.png)

### 2. Kurva Pelatihan 2-Tahap (Stage 1 Warmup + Stage 2 Fine-Tuning)
![Training Curves](reports/training_curves.png)

### 3. Sampel Hasil Uji Dataset Google Drive (545 Foto Pakaian Thrift Nyata)
![Drive Test Samples](reports/drive_test_samples.png)

---

## 📁 Struktur Direktori `ml/`

```text
ml/
├── common/
│   └── preprocessing.py        # Praproses seragam (EXIF, border-median pad, TTA)
├── data/
│   ├── drive_download/         # 545 foto pakaian thrift riil dari Google Drive
│   ├── external/               # (Opsional) Tambahan foto kategori riil eksternal
│   └── labels.csv              # Manifest label 273 item (kategori, grade, split)
├── models/
│   ├── metadata.json           # Metadata kelas, mode grade, input_shape, & metrik
│   ├── thrifty_model.keras     # Model TensorFlow/Keras 3 hasil training
│   └── thrifty_model.tflite    # Model TFLite teroptimasi (~3.3 MB)
├── notebooks/
│   └── thrifty_ai_grading_classification.ipynb
├── reports/ (disinkronkan ke results/)
│   ├── confusion_matrix.png
│   ├── training_curves.png
│   ├── drive_test_samples.png
│   ├── evaluation_report.json
│   ├── drive_testing_summary.json
│   └── drive_testing_results.csv
├── service/
│   └── app.py                  # REST API FastAPI (/predict, /predict-multi, /predict-json)
├── training/
│   ├── label_tool.py           # Web UI lokal untuk review/edit Kategori & Grade
│   ├── train.py                # Pipeline training 2-tahap + debiasing + TTA eval
│   ├── test_with_drive_dataset.py
│   └── dataset_generator.py
├── launch_label_tool.bat / .ps1
├── retrain_model.bat / .ps1
└── run_ml_service.bat / .ps1
```

---

## 🏷️ Review / Edit Label dengan Cepat

```powershell
.\ml\launch_label_tool.ps1
```
Buka `http://127.0.0.1:8501` di browser (`1`–`4` Kategori, `A/B/C/D` Grade, `←/→` Navigasi, `N` item berikutnya). Setelah edit, jalankan ulang:
```powershell
.\ml\retrain_model.ps1
```

---

## 🚀 Cara Menjalankan ML Microservice (FastAPI)

```powershell
.\ml\run_ml_service.ps1
```
- API Base URL: `http://localhost:8000`
- Swagger UI: `http://localhost:8000/docs`
- Endpoint:
  - `POST /predict` — inferensi 1 foto dengan 4-view TTA
  - `POST /predict-multi` — menggabungkan beberapa foto (mis. depan + belakang) dari barang yang sama
  - `POST /predict-json` — inferensi base64 JSON

---

## 📱 Integrasi Flutter Frontend

- **`AiGradingService` (`frontend/lib/core/services/ai_grading_service.dart`)**:
  - Otomatis memanggil `POST /predict-multi` saat penjual mengunggah lebih dari 1 foto (atau `/predict` untuk 1 foto), dengan fallback on-device jika service offline.
- **`AiGradingResultScreen` (`frontend/lib/features/ai_grading/presentation/screens/ai_grading_result_screen.dart`)**:
  - Mengirim seluruh foto yang diunggah penjual (`widget.imageBytes`) agar kategori & kondisi dinilai dari tampilan depan dan belakang.
