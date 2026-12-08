# 006 — Halaman Diary (b): Sticker & Coretan

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); build & test via CI |
| Requirement | FR-11.2 (sticker, coretan), FR-11.4 (sticker buatan sendiri — cutout manual) |

## Tujuan
Membuat halaman diary lebih ekspresif: menempel sticker (bawaan atau buatan sendiri dari foto) dan mencorat-coret dengan jari.

## Ruang lingkup
**Termasuk**
- 14 sticker bawaan, digambar dengan kode.
- Sticker buatan sendiri: potong objek dari foto dengan lasso (manual), opsi garis tepi putih, tersimpan di koleksi "Punyaku".
- Mode coretan: 6 warna, 3 ketebalan, hapus garis terakhir; hasilnya menjadi satu elemen yang bisa digeser/diputar/diubah ukurannya.

**Tidak termasuk**
- Cutout **otomatis** (deteksi objek) — menunggu keputusan Open Question 25 (ML Kit butuh unduh model via Play Services vs model dibundel yang menambah ukuran app).
- Pack sticker dari Flaticon — mekanisme sudah siap (lihat Lanjutan), aset & atribusi belum dipilih.
- Penghapus (eraser) per titik; hapus koleksi sticker buatan sendiri dari UI.

## Fungsionalitas

### Sticker
- Toolbar halaman → **Stiker** → sheet:
  - **Punyaku**: sticker buatan sendiri (terbaru dulu).
  - **Bawaan**: hati, bintang, matahari, awan, kilau, bunga, senyum, centang, panah, lingkari, balon kata, selotip merah, selotip biru, selotip titik.
  - **Buat dari foto** → pilih foto momen → layar potong.
- Sticker ditempel di tengah layar yang terlihat (lebar 30 %, selotip 50 %), lalu bisa dimanipulasi seperti elemen lain (geser, ukuran, putar, lapisan, duplikat, hapus).

### Buat sticker dari foto (`sticker_cutout_screen.dart`)
1. Foto ditampilkan penuh (di-decode maksimal 1024 px agar ringan).
2. Lingkari objek dengan satu tarikan jari → area di luar seleksi digelapkan.
3. **Garis putih** (default aktif) menambahkan tepi putih seperti sticker sungguhan.
4. **Simpan** → PNG transparan dibuat dengan `dart:ui` (offline), disimpan di `stickers/`, langsung ditempel ke halaman. **Ulangi** untuk menggambar ulang.

### Coretan
- Toolbar → **Coret** → mode gambar (scroll & seleksi dijeda).
- Baris warna (6) + **Tipis/Sedang/Tebal** + **Hapus garis** (garis terakhir) + **Batal** + **Selesai**.
- Garis dihaluskan dengan kurva kuadratik; titik yang terlalu rapat (< 1,5 px) dilewati agar data kecil.
- **Selesai** → semua garis sesi itu menjadi **satu elemen coretan** seukuran area gambarnya; bisa dipindah/diputar/diubah ukuran dan ketebalan garis ikut berskala.

## Desain teknis

### Data
| Tempat | Perubahan |
|---|---|
| SQLite **v2** | Tabel baru `stickers (id, path, created_at)`; migrasi `onUpgrade` dari v1 |
| File | Folder baru `<app documents>/stickers/` berisi PNG |
| `PageElement` | Tipe baru `sticker` (`sticker`: `b:<id>` bawaan / `c:<id>` buatan sendiri, `aspect`) dan `drawing` (`aspect`, `strokes`) |
| `DrawStroke` | `c` (warna), `w` (tebal relatif lebar elemen), `p` (array datar x,y relatif lebar elemen, dibulatkan 4 desimal) |

Contoh:
```json
{"type":"sticker","sticker":"b:heart","aspect":1,"x":0.3,"y":0.5,"w":0.3,"rot":0.1}
{"type":"drawing","aspect":0.42,"x":0.5,"y":1.1,"w":0.6,"rot":0,
 "strokes":[{"c":"red","w":0.03,"p":[0.05,0.1,0.2,0.15,0.4,0.3]}]}
```
- Tipe elemen yang tidak dikenal dibaca sebagai teks (tidak crash) — aman untuk versi aplikasi lama.

### File
| File | Isi |
|---|---|
| `lib/features/diary/stickers.dart` | Paket sticker bawaan (`BuiltinSticker`, `BuiltinStickerPainter`) |
| `lib/features/diary/sticker_cutout_screen.dart` | Layar potong lasso + render PNG |
| `lib/features/diary/diary_sheets.dart` | `showStickerSheet`, `StickerChoice` |
| `lib/features/diary/page_elements.dart` | Render sticker & coretan, `DrawingPainter` |
| `lib/features/diary/page_model.dart` | Tipe & field baru, `DrawStroke` |
| `lib/features/diary/diary_page_screen.dart` | Tombol Stiker/Coret, mode gambar, `_DrawToolbar` |
| `lib/data/database.dart`, `repository.dart`, `models.dart` | Skema v2, `customStickers`, `addSticker`, `deleteSticker`, `CustomSticker` |

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Sticker bawaan digambar dengan kode | 0 KB aset, tajam di semua ukuran, warna sesuai palet brand (NFR-11) |
| Cutout manual dulu | 100 % offline tanpa dependensi/model tambahan; otomatis menunggu keputusan ukuran vs internet |
| Coretan = satu elemen per sesi | Bisa dipindah/diputar seperti tempelan; undo per sesi sederhana |
| Koordinat coretan relatif lebar elemen | Ketebalan & bentuk ikut berskala saat elemen diubah ukurannya |

## Cara verifikasi
- CI: `test/page_model_test.dart` (round-trip sticker & coretan, ukuran, tipe tak dikenal).
- Manual:
  1. Halaman diary → Stiker → Hati → muncul, putar & perbesar.
  2. Stiker → Selotip biru → tempel di sudut foto.
  3. Stiker → Buat dari foto → pilih foto → lingkari wajah → Simpan → sticker muncul; buka sheet lagi → ada di "Punyaku".
  4. Coret → pilih merah, Tebal → gambar lingkaran → Hapus garis → gambar lagi → Selesai → seret coretan, perbesar.
  5. Tutup & buka halaman → semua tersimpan.

## Lanjutan
- Pack sticker Flaticon: tambah PNG/SVG ke `assets/stickers/<pack>/`, daftarkan sebagai referensi `a:<pack>/<file>` dan halaman kredit (atribusi wajib).
- Cutout otomatis (setelah Open Question 25 diputuskan).
