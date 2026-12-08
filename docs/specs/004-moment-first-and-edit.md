# 004 — Alur B (Moment-first), Tambah Media ke Momen, Edit Momen

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); build & test via CI |
| Requirement | 5.2 Alur B, 5.4 Menambah media ke momen, FR-02 (tag per media), FR-03 (edit momen, cover, merge) |

## Tujuan
Melengkapi cara membuat dan mengelola momen: membuat momen lebih dulu, menambah media ke momen yang sudah ada, mengubah nama/tanggal (dengan opsi gabung), memilih sampul, dan mengubah tag per media.

## Ruang lingkup
**Termasuk**
- Alur B dari Home ("Buat momen").
- "Tambah media" di detail momen.
- Edit nama + tanggal momen; gabung bila bentrok dengan momen lain.
- Jadikan sampul; edit tag per media (dari viewer).
- Komponen `TagEditor` yang dipakai ulang di semua input tag.

**Tidak termasuk**
- Ubah urutan media, pindah media ke momen lain, split momen.
- Lampiran file non-media.

## Fungsionalitas

### Alur B — Buat momen (`features/moment/new_moment_screen.dart`)
1. Home → tombol **Buat momen** (kanan atas).
2. Form: **Nama momen** (wajib), **Tanggal momen** (default hari ini, date picker), **Tag** (wajib, min. 1).
3. Jika nama + tanggal sudah ada → info: media akan ditambahkan ke momen tersebut.
4. **Lanjut ke kamera** → layar Capture (form diganti oleh Capture). Label "Ke: Nama — tanggal" di atas.
5. Capture/galeri berulang → **Selesai** → langsung disimpan (tanpa langkah tag/momen) → Home lalu detail momen terbuka + snackbar.
- Momen baru dibuat **saat media disimpan**, sehingga form yang dibatalkan tidak meninggalkan momen kosong.

### Tambah media ke momen yang ada (5.4)
1. Detail momen → **Tambah media** → Capture dengan label "Ke: Nama — tanggal".
2. **Selesai** → langkah Tag, **otomatis terisi tag dari media terakhir** momen itu (bisa diubah).
3. **Simpan** → kembali ke detail momen + snackbar "n item ditambahkan".

### Draft yang sudah ada saat memulai Alur B / Tambah media
Dialog "Ada draft yang belum disimpan": **Batal** | **Buang** | **Ikutkan** (draft lama ikut masuk ke momen tujuan).

### Edit momen (`features/moment/edit_moment_screen.dart`)
- Menu detail momen → **Edit momen**: ubah nama dan tanggal. Tombol Simpan aktif hanya jika ada perubahan.
- Jika nama + tanggal baru sudah dipakai momen lain → dialog **Gabungkan**: semua media dipindah ke momen tersebut, momen ini dihapus, lalu detail momen tujuan dibuka.

### Viewer (`features/media/media_viewer_screen.dart`)
- Ikon **Tag** → bottom sheet edit tag item ini (min. 1 tag).
- Menu: **Jadikan sampul momen** (khusus foto), **Hapus**.

## Desain teknis
| File | Perubahan |
|---|---|
| `lib/widgets/tag_editor.dart` | Baru: `TagEditor` + `TagEditorController` (chip, input ternormalisasi, saran, "Buat tag") |
| `lib/features/capture/capture_flow.dart` | Baru: `CaptureTarget` (null / existing / newMoment), `openCapture`, `finishCaptureFlow`, dialog draft |
| `lib/features/capture/capture_screen.dart` | Parameter `target`; logika Selesai per jenis target; label tujuan di top bar |
| `lib/features/capture/tag_step_screen.dart` | Memakai `TagEditor`; `initialTags`; simpan langsung bila `targetMomentId` ada |
| `lib/features/capture/moment_step_screen.dart` | Memakai `finishCaptureFlow` |
| `lib/features/moment/new_moment_screen.dart` | Baru: form Alur B |
| `lib/features/moment/edit_moment_screen.dart` | Baru: edit + merge |
| `lib/features/media/media_tags_sheet.dart` | Baru: bottom sheet tag per media |
| `lib/features/moment/moment_detail_screen.dart` | Tombol Tambah media, menu Edit momen |
| `lib/features/home/home_screen.dart` | Tombol Buat momen |

### Repository (baru)
| Method | Fungsi |
|---|---|
| `findMoment(name, date)` | Cari momen dengan nama (case-insensitive) + tanggal |
| `lastTagsOfMoment(id)` | Tag dari media terakhir di momen |
| `tagsOfMedia(id)` / `setMediaTags(id, tags)` | Baca / ganti tag satu media; tag yatim dibersihkan |
| `updateMoment(id, name, date)` | Ubah nama/tanggal; lempar `MomentConflict` bila bentrok |
| `mergeMoments(fromId, intoId)` | Pindah semua media, hapus momen asal, jaga sampul |
| `setCover(momentId, mediaId)` | Set sampul |

### Navigasi
- Route Capture diberi nama `capture`. `finishCaptureFlow` menutup semua layar di atasnya termasuk Capture, sehingga pengguna kembali ke layar asal (Home atau Detail momen); untuk Alur B detail momen baru dibuka.

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Momen Alur B dibuat saat simpan | Tidak ada momen kosong bila pengguna batal |
| Satu draft aktif, dengan dialog saat konflik | Sesuai keputusan 5.3; mencegah draft lama tersimpan ke momen yang salah tanpa disadari |
| Bentrok nama + tanggal → tawarkan gabung | Identitas momen = nama + tanggal; dua momen identik tidak boleh ada |
| Tag default = tag media terakhir | Sesuai 5.4; menghemat input |

## Cara verifikasi
1. Home → Buat momen → "Makan malam", tag `kuliner` → kamera → 2 foto → Selesai → detail momen terbuka, 2 item.
2. Detail → Tambah media → 1 foto → Selesai → tag terisi `kuliner` → Simpan → 3 item.
3. Edit momen → ubah nama menjadi nama momen lain di tanggal yang sama → Gabungkan → detail momen tujuan berisi semua media.
4. Viewer → Tag → tambah `keluarga` → tab Tag memuat `keluarga`.
5. Viewer → Jadikan sampul → kartu di Home memakai foto itu.
6. Ambil foto lewat tombol rekam lalu tutup (draft) → Buat momen → dialog draft muncul.
