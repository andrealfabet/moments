# 002 — Capture Flow (Alur A), Draft, Group by Moment & Tag

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); `flutter test` & build tertunda — executable engine Flutter diblokir endpoint security |
| Requirement | FR-01, FR-02, FR-03, FR-04, FR-05, FR-07 (sebagian), FR-08, 5.1 Alur A, 5.3 Draft, NFR-01, NFR-13 |

## Tujuan
Fitur inti pertama: pengguna bisa mengambil foto/video berulang, memberi tag dan momen sekali untuk seluruh batch, lalu menjelajah hasilnya per momen dan per tag. Semua offline.

## Ruang lingkup
**Termasuk**
- Database SQLite (skema v1) + repository.
- Layar: Home, Capture, Tag step, Moment step, Detail momen, Detail tag, Viewer foto/video.
- Draft sesi capture yang bertahan walau aplikasi ditutup.
- Hapus media dan hapus momen.

**Tidak termasuk (task berikutnya)**
- Alur B (Moment-first) dan menambah media ke momen yang sudah ada.
- Lampiran file non-media (PDF, dokumen) → butuh `file_picker`.
- Notes / halaman diary (FR-11), pencarian (FR-06), backup (FR-09/10).
- Edit nama/tanggal momen, pilih cover, ubah urutan, edit tag per media.

## Fungsionalitas

### Home (`features/home/home_screen.dart`)
- Header: logo + wordmark "moments".
- Tab teks **Momen | Tag** (indikator garis bawah).
- **Momen:** daftar kartu — cover 4:3, nama, "tanggal · n item"; urut tanggal momen terbaru.
- **Tag:** grid 2 kolom — thumbnail, nama tag, jumlah item; urut tag yang terakhir dipakai.
- **Banner draft** jika ada draft: "n item belum disimpan" + tombol **Lanjutkan** / **Buang** (dengan konfirmasi).
- Tombol rekam bulat di bawah tengah (zona jempol) → layar Capture.
- Empty state teks sederhana.

### Capture (`features/capture/capture_screen.dart`)
- Kamera belakang, `ResolutionPreset.high`, preview memenuhi area (crop cover).
- Mode **FOTO / VIDEO**. Foto: ketuk shutter. Video: ketuk untuk mulai/berhenti; indikator merah + timer.
- **Capture berulang:** setiap hasil langsung dipindah ke penyimpanan app dan dicatat sebagai draft (`is_draft = 1`).
- Tombol galeri: pilih banyak foto/video (Photo Picker, tanpa izin) → disalin sebagai draft.
- Strip thumbnail draft (terbaru di kanan) dengan tombol hapus per item.
- **Selesai (n)** → Tag step. Tombol tutup (X) kembali ke Home; draft tetap ada.
- Lifecycle: kamera dilepas saat app tidak aktif, dibuka lagi saat kembali.
- Izin kamera ditolak → pesan + galeri tetap bisa dipakai.

### Tag step (`features/capture/tag_step_screen.dart`)
- Input dinormalisasi **saat mengetik**: huruf kecil, spasi → `-`, hanya `a-z0-9-`.
- Enter atau ketuk saran → jadi chip. Chip bisa dihapus.
- Saran: query kosong = tag terakhir dipakai; ada teks = prefix match dulu, lalu contains, urut paling sering dipakai.
- "Buat tag "x"" muncul jika belum ada.
- **Lanjut** aktif jika minimal 1 tag (teks yang belum di-enter ikut ditambahkan).

### Moment step (`features/capture/moment_step_screen.dart`)
- Input nama momen bebas.
- Saran momen yang ada, selalu dengan tanggal (subtitle "12 Des 2026"); kosong = momen terbaru.
- Memilih saran = batch masuk ke momen itu (tanda centang).
- Nama baru → opsi "Buat momen "x"" dengan tanggal default hari ini, bisa **Ubah tanggal**.
- Nama + tanggal sama dengan momen yang ada → otomatis memakai momen itu (tidak duplikat).
- **Simpan** → transaksi `commitDraft` → kembali ke Home + snackbar "n item tersimpan ke "x"".

### Detail momen (`features/moment/moment_detail_screen.dart`)
- Nama, "tanggal · n item", chip tag (ketuk → detail tag), grid 3 kolom.
- Menu: **Hapus momen** (konfirmasi) — menghapus momen, media, file, dan tag yatim.

### Detail tag (`features/tag/tag_detail_screen.dart`)
- Nama tag, "n item · m momen".
- Media dikelompokkan per momen asal (header momen bisa diketuk).

### Viewer (`features/media/media_viewer_screen.dart`)
- Geser kiri/kanan antar item; foto bisa di-zoom (decode 2× lebar layar).
- Video: player dibuat hanya saat halaman video dibuka, ketuk untuk play/pause, progress bar bisa di-scrub.
- Hapus item (konfirmasi); cover momen dipilih ulang otomatis.

## Desain teknis

### File
| File | Isi |
|---|---|
| `lib/main.dart` | Init locale `id`, kunci orientasi portrait |
| `lib/app.dart` | `MaterialApp`, tema light/dark, `showAppMessage` |
| `lib/theme.dart` | Palet & tipografi (Space Grotesk untuk judul) |
| `lib/core/tag_normalizer.dart` | `normalizeTag`, `normalizeTagWhileTyping` |
| `lib/core/dates.dart` | Format tanggal `yyyy-MM-dd` ↔ "12 Des 2026" |
| `lib/data/database.dart` | Skema SQLite v1 |
| `lib/data/models.dart` | `Moment`, `MediaItem`, `MediaType`, `MomentSummary`, `TagSummary`, `MomentGroup` |
| `lib/data/repository.dart` | `MomentsRepository` (singleton) |
| `lib/widgets/brand_mark.dart` | Logo Buku 1 via `CustomPainter` |
| `lib/widgets/media_thumb.dart`, `media_grid.dart` | Thumbnail hemat memori & grid |

### Repository API
| Method | Fungsi |
|---|---|
| `addDraft(path, {type, move, originalName})` | Pindah/salin file ke `media/`, insert `is_draft = 1` |
| `draftItems()`, `removeDraftItem()`, `discardDraft()` | Kelola draft |
| `commitDraft({tags, existingMomentId \| newMomentName + newMomentDate})` | Satu transaksi: cari/buat momen, upsert tag, pindahkan draft ke momen, relasi tag, set cover |
| `suggestTags(query)`, `suggestMoments(query)` | Saran autocomplete |
| `momentSummaries()`, `tagSummaries()` | Data Home |
| `moment()`, `mediaOfMoment()`, `tagsOfMoment()`, `mediaByTag()` | Data detail |
| `deleteMedia()`, `deleteMoment()` | Hapus + bersihkan tag yatim + file |
| `revision` | `ValueNotifier<int>`, naik setiap ada perubahan → layar memuat ulang |

### Aturan data
- Momen unik per `(name_key, moment_date)`; `name_key` = nama lowercase.
- Cover = foto pertama momen (fallback media pertama); dipilih ulang saat cover dihapus.
- Tag tanpa media dihapus otomatis.

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Tanpa library state management | Ringan; `ValueNotifier` cukup untuk skala ini |
| SQL langsung (`sqflite`) | Tanpa code generation, startup cepat |
| File kamera **dipindah**, galeri **disalin** | Draft aman; file asli galeri tidak diubah |
| Thumbnail video = placeholder | Hindari decode frame / paket thumbnail tambahan (NFR-13) |
| `ResolutionPreset.high` | Kualitas cukup, file & memori lebih kecil dari `max` |
| Orientasi portrait | Fokus satu layout, lebih sederhana |

## Cara verifikasi
- `flutter analyze` → tanpa issue.
- `flutter test` → test normalisasi tag lulus.
- Manual di HP Android:
  1. Rekam → ambil 3 foto + 1 video → tutup app → buka lagi → banner draft "4 item" muncul.
  2. Lanjutkan → Selesai (4) → ketik `Liburan Bali` → jadi `liburan-bali` → Lanjut.
  3. Nama "Pantai Kuta" → Simpan → kartu muncul di Home.
  4. Ulangi dengan tag `liburan-bali` → saran tag muncul; pilih momen "Pantai Kuta" dari saran.
  5. Tab Tag → `liburan-bali` → media dikelompokkan per momen.
  6. Hapus item di viewer, hapus momen dari menu.

## Lanjutan
- Task 004: Alur B + tambah media ke momen yang ada + edit momen.
- Task berikutnya: Halaman diary (FR-11).
