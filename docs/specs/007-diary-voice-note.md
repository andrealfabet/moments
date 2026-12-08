# 007 — Halaman Diary (c): Voice Note

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode, `flutter analyze` bersih); build & test via CI |
| Requirement | FR-11.2 (voice note), FR-11.5, NFR-13 |

## Tujuan
Merekam suara langsung dari halaman diary; hasilnya tampil sebagai **widget** (play/jeda, waveform, durasi) yang bisa diputar di tempat dan digeser seperti elemen lain.

## Ruang lingkup
**Termasuk:** rekam (maks. 10 menit), widget pemutar, penyimpanan lokal, pembersihan rekaman yang tidak dipakai, ikut terhapus/tergabung bersama momen.

**Tidak termasuk:** jeda di tengah rekaman, potong/trim rekaman, transkripsi, backup (FR-09).

## Fungsionalitas

### Merekam
1. Halaman diary → toolbar **Suara** → sheet "Rekam suara".
2. Ketuk tombol merah → izin mikrofon diminta (sekali) → merekam; waveform hidup + timer.
3. Ketuk lagi → berhenti; rekaman < 0,5 detik diabaikan.
4. Rekaman ditempel sebagai widget di tengah layar (lebar 66 %). **Batal** membuang rekaman.
- Maksimal 10 menit, berhenti otomatis.
- Format AAC-LC `.m4a`, mono, 44,1 kHz, 64 kbps (≈ 0,5 MB per menit).

### Widget pemutar
- Bentuk pil putih: tombol putar/jeda (lingkaran tinta), 48 batang waveform, durasi.
- Saat diputar: batang yang sudah lewat berwarna tinta, durasi menghitung mundur; selesai → kembali ke awal.
- Tombol putar bisa diketuk walau elemen sedang terpilih; area lain mengikuti gesture elemen (pilih, geser, putar, ukuran, lapisan, duplikat, hapus).
- Player baru dibuat saat tombol putar diketuk (hemat memori).

### Siklus hidup file
- Rekaman dipindah dari folder sementara ke `media/` dan dicatat di tabel `voice_notes`.
- Elemen voice yang dihapus tetap bisa di-**urungkan** selama editor terbuka; saat editor ditutup, rekaman yang tidak dipakai lagi dihapus (file + baris DB).
- Hapus momen → rekaman ikut terhapus. Gabung momen → rekaman pindah ke momen tujuan.

### Gabung momen + halaman diary
Sebelumnya halaman diary momen asal hilang saat digabung. Sekarang elemen halaman asal **ditambahkan di bawah** halaman momen tujuan (`mergeNotesJson`).

## Desain teknis

### Data
| Tempat | Perubahan |
|---|---|
| SQLite **v3** | Tabel `voice_notes (id, moment_id → moments ON DELETE CASCADE, path, duration_ms, waveform JSON, created_at)` + index `moment_id` |
| `PageElement` | Tipe `voice`: `voiceId`, `aspect` (0,2) |
| `VoiceNote` (model) | id, momentId, path, duration, waveform (48 nilai 0..1, dibulatkan 2 desimal) |

Contoh elemen:
```json
{"type":"voice","voiceId":3,"aspect":0.2,"x":0.5,"y":1.4,"w":0.66,"rot":0}
```

### Waveform
Amplitudo (dBFS) dibaca tiap 100 ms selama merekam → dinormalisasi `(dB + 50) / 50` ke 0..1 → diringkas menjadi 48 batang (nilai maksimum per kelompok).

### Dependensi
| Paket | Fungsi | Catatan |
|---|---|---|
| `record` ^7.2.0 (baru) | Merekam audio | Native MediaRecorder; mendeklarasikan izin `RECORD_AUDIO` |
| `video_player` (sudah ada) | Memutar `.m4a` | Tidak menambah paket audio terpisah (NFR-11) |

### File
| File | Isi |
|---|---|
| `lib/features/diary/voice_note.dart` | `VoiceNoteView`, `WaveformPainter`, sheet rekam, `formatDuration` |
| `lib/features/diary/diary_page_screen.dart` | Tombol Suara, `_addVoice`, pembersihan saat ditutup |
| `lib/features/diary/page_elements.dart`, `page_model.dart` | Render & tipe `voice` |
| `lib/data/database.dart` | Skema v3 + migrasi |
| `lib/data/repository.dart` | `addVoiceNote`, `voiceNotesOfMoment`, `deleteUnusedVoiceNotes`, hapus/gabung momen, `mergeNotesJson` |
| `lib/data/models.dart` | `VoiceNote` |

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Putar dengan `video_player` | Sudah ada di app; tidak menambah ukuran |
| AAC 64 kbps mono | Jelas untuk suara, file kecil |
| Hapus rekaman tak terpakai saat editor ditutup | Undo tetap bisa mengembalikan rekaman selama editor terbuka |
| Gabung halaman diary saat merge | Tidak ada konten pengguna yang hilang diam-diam |

## Cara verifikasi
- CI: `test/page_model_test.dart` (round-trip voice), `test/merge_notes_test.dart`.
- Manual:
  1. Halaman diary → Suara → izinkan mikrofon → rekam 5 detik → berhenti → widget muncul.
  2. Ketuk putar → waveform berjalan, durasi mundur; ketuk jeda.
  3. Pilih widget → geser & perbesar → tombol putar tetap bisa diketuk.
  4. Hapus widget → Urungkan → kembali dan bisa diputar.
  5. Hapus widget → tutup editor → buka lagi → tidak ada; file terhapus.
  6. Gabungkan dua momen yang sama-sama punya halaman → elemen keduanya ada, yang kedua di bawah.
