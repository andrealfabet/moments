# 005 — Halaman Diary (a): Kanvas Bebas dengan Foto & Teks

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); build & test via CI |
| Requirement | FR-11.1 (mode bebas), FR-11.2 (foto, teks), FR-11.3 (manipulasi, undo/redo, autosave), FR-11.6 (penyimpanan, halaman memanjang) |

## Tujuan
Setiap momen punya satu **halaman diary**: kanvas kosong selebar layar yang memanjang ke bawah, tempat pengguna menempel foto dari momen itu dan menulis teks di posisi mana pun.

## Ruang lingkup
**Termasuk:** elemen foto & teks, pilih/geser/ubah ukuran/putar, urutan lapisan, duplikat, hapus, undo/redo, autosave, halaman memanjang.

**Tidak termasuk (bagian berikutnya)**
- (b) Sticker (bawaan + cutout) dan coretan tangan.
- (c) Voice note.
- (d) Template (carousel) dan ekspor gambar.
- Rich text per kata (bold/warna di tengah kalimat) — saat ini gaya berlaku per kotak teks.
- Video di halaman; auto-scroll saat menyeret elemen ke tepi layar.
- Pencarian teks halaman (FR-06) — `DiaryPageData.plainText` sudah disiapkan.

## Fungsionalitas

### Masuk
Detail momen → kartu **Halaman diary** ("Masih kosong…" atau "n elemen").

### Kanvas
- Kertas terang `#FCFBF8` dengan bayangan tipis di atas latar "meja"; tetap terang di dark mode (seperti kertas asli).
- Lebar = lebar layar − 32 px. Tinggi = max(1,4 × lebar, tinggi layar, elemen terbawah + ½ lebar) → **memanjang otomatis** saat elemen digeser ke bawah.
- Elemen di luar tepi kertas terpotong (seperti halaman buku).

### Menambah elemen (toolbar bawah, tanpa seleksi)
- **Foto** → sheet berisi foto momen ini → ketuk satu → ditempel di tengah layar yang sedang terlihat, lebar 62 %, berbingkai putih.
- **Teks** → sheet tulis teks → ditempel di tengah layar, lebar 80 %.

### Seleksi & manipulasi
- Ketuk elemen → terpilih (garis merah + pegangan di sudut kanan bawah). Ketuk kertas kosong / **Selesai** → batal pilih.
- Saat ada elemen terpilih, scroll halaman dijeda agar gesture tidak bentrok.
- Geser 1 jari = pindah. 2 jari = ubah ukuran + putar. Pegangan sudut (1 jari) = ubah ukuran + putar terhadap titik tengah.
- Rotasi "menempel" ke 0°/90°/180°/270° bila dalam ±3°.
- Ukuran teks ikut membesar/mengecil bersama lebar kotak.
- Ketuk teks yang sudah terpilih → edit isi. Isi dikosongkan → elemen dihapus.

### Toolbar kontekstual
| Elemen | Aksi |
|---|---|
| Teks | Ubah, Ukuran (S/M/L/XL bergiliran), Warna (6 warna), Tebal, Rata (kiri/tengah/kanan), Huruf (Biasa/Judul) |
| Foto | Bingkai (on/off) |
| Semua | Depan, Belakang, Duplikat, Hapus |

### Undo / redo & autosave
- Ikon **Urungkan** / **Ulangi** di app bar; maksimal 50 langkah. Satu gesture = satu langkah.
- Setiap perubahan disimpan otomatis 0,5 detik setelah berhenti; perubahan yang belum tersimpan di-flush saat layar ditutup.

## Desain teknis

### File
| File | Isi |
|---|---|
| `lib/features/diary/page_model.dart` | `DiaryPageData`, `PageElement`, palet warna, preset ukuran, `elementSize`, `pageHeight` |
| `lib/features/diary/page_elements.dart` | `PageElementView` (render foto/teks), `imageAspect` |
| `lib/features/diary/diary_sheets.dart` | Sheet tulis teks, pilih foto, pilih warna |
| `lib/features/diary/diary_page_screen.dart` | Editor kanvas, gesture, toolbar, history, autosave |
| `lib/features/moment/moment_detail_screen.dart` | Kartu "Halaman diary" |
| `lib/data/models.dart`, `repository.dart` | `Moment.notes`, `saveNotes()` |

### Format penyimpanan (`moments.notes`, JSON)
```json
{
  "v": 1,
  "elements": [
    {"id":"…","type":"photo","x":0.5,"y":0.4,"w":0.62,"rot":0,"mediaId":12,"aspect":1.33,"frame":true},
    {"id":"…","type":"text","x":0.5,"y":0.9,"w":0.8,"rot":0.05,"text":"…","size":0.05,"color":"ink","bold":false,"align":"left","font":"sans"}
  ]
}
```
- Semua koordinat & ukuran dalam **satuan lebar halaman** (x 0–1, y 0–∞) → tata letak identik di semua ukuran layar.
- Urutan array = urutan lapisan (terakhir = paling depan).
- Halaman kosong disimpan sebagai `NULL`.
- Foto yang medianya sudah dihapus dibuang saat halaman dibuka.

### Ukuran & performa
- Teks diukur dengan `TextPainter` memakai gaya yang sama dengan render dan `TextScaler.noScaling` (halaman tidak berubah oleh setelan ukuran huruf sistem).
- Rasio foto dibaca dengan decode versi 32 px (`ResizeImage`) — murah.
- Foto di kanvas di-decode sesuai ukuran tampil, dibulatkan ke kelipatan 160 px agar tidak decode ulang di setiap frame saat diubah ukurannya (NFR-13).

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Simpan di kolom `moments.notes`, bukan tabel `NotePage` terpisah | Satu halaman per momen (keputusan pengguna); tanpa migrasi skema; ikut terhapus bersama momen |
| Satuan relatif lebar halaman | Halaman sama persis di HP berbeda & siap untuk ekspor |
| Gaya teks per kotak (belum per kata) | Cukup untuk menulis & menghias; rich text penuh menyusul tanpa mengubah format (field baru) |
| Scroll dijeda saat ada seleksi | Gesture seret/zoom elemen tidak bentrok dengan scroll |
| Pegangan sudut sebagai overlay terpisah | Tidak ada konflik gesture dengan elemen; bisa diraih 1 jari (target 44 px) |
| Kertas tetap terang di dark mode | Metafora kertas; warna teks konsisten untuk ekspor nanti |

## Cara verifikasi
- CI: `flutter analyze`, `flutter test` (`test/page_model_test.dart`: JSON round-trip, ukuran foto, tinggi halaman).
- Manual:
  1. Detail momen → Halaman diary → Foto → pilih → foto berbingkai muncul.
  2. Geser, cubit-putar dengan 2 jari, tarik pegangan sudut.
  3. Teks → "Hari pertama" → Ukuran, Warna merah, Judul, Rata tengah.
  4. Seret foto jauh ke bawah → halaman memanjang; Selesai → scroll ke bawah.
  5. Urungkan beberapa kali lalu Ulangi.
  6. Kembali lalu buka lagi → semua tersimpan; kartu menampilkan jumlah elemen.
  7. Hapus foto yang dipakai di halaman dari viewer → buka halaman → elemen foto itu hilang.
