# 008 — Halaman Diary (d): Template (Carousel) & Ekspor Gambar

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); build & test via CI |
| Requirement | FR-11.1 (mode template), FR-11.7 (ekspor), FR-11.8 (template via carousel) |

## Tujuan
Membantu pengguna mulai menghias halaman dengan cepat lewat layout siap pakai, dan menyimpan/membagikan halaman diary sebagai gambar.

## Ruang lingkup
**Termasuk:** 6 template, pemilih carousel dengan pratinjau asli, slot foto & teks placeholder, ganti foto, ekspor PNG utuh, simpan ke galeri, share sheet.

**Tidak termasuk:** template buatan pengguna, ekspor PDF, ekspor dipotong per layar (usulan di FR-11.7).

## Fungsionalitas

### Template
- Dibuka dari tombol **Pilih template** di halaman kosong, atau toolbar **Template** kapan saja.
- Sheet carousel: geser kiri-kanan, kartu tengah sedikit lebih besar, nama template di bawah; ketuk kartu atau **Pakai template ini**.
- Halaman kosong → template ditempatkan di atas. Halaman berisi → template **ditambahkan di bawah** isi yang ada (tidak menimpa) dan halaman otomatis di-scroll ke sana.
- Daftar:
  | Template | Isi |
  |---|---|
  | Satu foto + cerita | 1 slot foto besar, judul, cerita |
  | Kolase 3 foto | 1 foto lebar + 2 foto kotak miring, catatan |
  | Polaroid | 1 foto miring + selotip merah + keterangan |
  | Dua foto berdampingan | 2 foto potret, catatan |
  | Foto + checklist | 1 foto, judul, 3 butir checklist |
  | Teks saja | Judul besar + area tulisan |
- **Slot foto** (foto tanpa media) tampil abu-abu dengan ikon "Ketuk untuk pilih foto" → ketuk → pilih foto momen → slot terisi, bentuk slot tetap (foto di-crop cover).
- **Teks placeholder** tampil pudar → ketuk → editor kosong; setelah diisi menjadi teks biasa. Jika dibiarkan kosong, placeholder tetap.
- Semua elemen template tetap elemen bebas: bisa digeser, diputar, dihapus, dll. (template = titik awal, bukan mode terkunci).
- Foto yang sudah terisi bisa diganti: pilih foto → toolbar **Ganti foto**.

### Ekspor
- Ikon **Ekspor** (app bar) aktif bila halaman tidak kosong.
- Seleksi & mode coret ditutup dulu, lalu seluruh kertas (bukan hanya yang terlihat) dirender ke **satu PNG panjang**:
  - lebar 1440 px (maks. 4× lebar layar),
  - tinggi dibatasi 12.000 px (skala diturunkan untuk halaman sangat panjang).
- Sheet ekspor: pratinjau + **Simpan** (galeri, album "moments") + **Bagikan** (share sheet sistem).
- Nama file: `moments-<nama-momen>.png`.

## Desain teknis
| File | Isi |
|---|---|
| `lib/features/diary/templates.dart` | `PageTemplate`, 6 template (fungsi pembuat elemen dengan id baru) |
| `lib/features/diary/template_sheet.dart` | Carousel `PageView` (viewportFraction 0,68) dengan pratinjau memakai `PageElementView` |
| `lib/features/diary/page_export.dart` | `renderPagePng` (`RepaintBoundary.toImage`), sheet Simpan/Bagikan |
| `lib/features/diary/page_model.dart` | Field `placeholder` (`ph` di JSON), `contentBottom()` |
| `lib/features/diary/page_elements.dart` | Slot foto kosong, teks placeholder pudar |
| `lib/features/diary/diary_page_screen.dart` | Tombol Template/Ekspor/Ganti foto, isi slot, `RepaintBoundary` di sekeliling kertas |
| `android/app/src/main/AndroidManifest.xml` | `WRITE_EXTERNAL_STORAGE` dengan `maxSdkVersion="29"` (hanya Android 8–10) |

### Dependensi baru
| Paket | Fungsi |
|---|---|
| `gal` ^3.0.1 | Simpan gambar ke galeri (MediaStore; tanpa izin di Android 11+) |
| `share_plus` ^13.3.1 | Share sheet sistem |

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Template = elemen awal biasa | Sesuai FR-11.1 (template bisa jadi bebas) tanpa dua mode editor terpisah |
| Template ditambahkan di bawah, tidak menimpa | Tidak ada konten pengguna yang hilang |
| Pratinjau carousel memakai renderer yang sama | Apa yang dilihat = apa yang didapat |
| PNG lebar 1440 px, maks. 12.000 px tinggi | Tajam untuk dibagikan, aman dari batas memori/ukuran tekstur |
| Kertas tetap terang | Hasil ekspor konsisten di light/dark mode |

## Cara verifikasi
- CI: `test/templates_test.dart` (6 template, id baru tiap build, slot tanpa media, placeholder round-trip, `contentBottom`).
- Manual:
  1. Halaman kosong → Pilih template → geser carousel → Polaroid → Pakai.
  2. Ketuk slot foto → pilih foto → terisi. Ketuk "Keterangan foto" → tulis → teks normal.
  3. Toolbar Template → Kolase 3 foto → ditambahkan di bawah, halaman scroll otomatis.
  4. Pilih foto → Ganti foto → foto berubah, bentuk tetap.
  5. Ekspor → pratinjau utuh tanpa garis seleksi → Simpan → ada di galeri album "moments" → Bagikan → share sheet muncul.
