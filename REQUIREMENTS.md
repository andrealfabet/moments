# Requirement Document — moments

| Item | Nilai |
|---|---|
| Status | Draft v0.9 — masih dalam diskusi |
| Tanggal dibuat | 2026-12-08 |
| Terakhir diupdate | 2026-12-08 |
| Pemilik | (isi nama pemilik produk) |

> Dokumen ini akan terus diperbarui. Bagian **Open Questions** dan **Decision Log** dipakai untuk mencatat hal yang belum/sudah diputuskan.

---

## 1. Ringkasan Produk

**moments** adalah aplikasi **diary** untuk menangkap setiap momen yang kita lalui. Saat pengguna menemukan kejadian yang ingin diabadikan, pengguna bisa mengambil foto/video langsung dari kamera atau mengunggah file, lalu menuliskan apa yang terjadi saat itu di **notes** yang ekspresif.

Konsepnya seperti **diary + album foto**: setiap momen menyimpan cerita/konteks kejadian, bukan hanya gambarnya. Notes adalah halaman diary berbentuk kanvas: pengguna bisa menempel foto di mana saja, menulis, menempel sticker, mencorat-coret, dan menyisipkan voice note — seperti menghias buku diary sungguhan (lihat FR-11).

**Pembeda utama dari galeri bawaan smartphone:** galeri bawaan menampilkan foto sebagai satu lini masa (timeline) datar berdasarkan tanggal. Aplikasi ini mengelompokkan media dengan **dua cara**:

1. **Group by Moment** — grup yang didefinisikan pengguna sejak awal pengambilan gambar (mis. "Ulang Tahun Ibu — 12 Des 2026").
2. **Group by Tag** — grup dinamis yang terbentuk otomatis dari tag yang diberikan ke media (mis. semua media bertag `kuliner`, lintas momen).

## 2. Prinsip Utama

1. **Offline-first** — semua fitur inti berjalan tanpa koneksi internet.
2. **Data tersimpan lokal** di perangkat pengguna.
3. **Internet hanya untuk backup** — satu-satunya alasan aplikasi terhubung ke internet adalah fitur backup/restore (Google dan/atau Telegram). Tidak ada analytics, iklan, atau tracking pihak ketiga.
4. **Privasi pengguna** — data milik pengguna, tidak dikirim ke server pihak aplikasi.
5. **Capture cepat** — dari buka aplikasi sampai momen tersimpan harus sesingkat mungkin.
6. **Desain minimalis, konten ekspresif** — UI aplikasi tenang dan minimalis; ekspresi ada di konten pengguna (foto, video, notes dengan sticker). Detail di bagian 8.

## 3. Ruang Lingkup

### 3.1 In Scope (MVP — usulan)
- Capture momen: foto, video, dan file (kamera + upload).
- Tag pada media, dengan autocomplete dari tag yang sudah ada.
- Momen dengan nama + tanggal, dengan suggestion momen yang sudah ada.
- Tampilan Group by Moment dan Group by Tag.
- Notes momen: halaman diary berbentuk kanvas (template / bebas) berisi foto, teks, sticker, coretan, voice note.
- Penyimpanan lokal (database + file media).
- Backup & restore via Google Sign-In.

### 3.2 Kandidat Fase Berikutnya
- Backup ke Telegram (perlu diskusi — lihat bagian 7.2).
- Fitur tambahan yang belum disebutkan (akan ditambahkan).

### 3.3 Out of Scope
- Fitur sosial (berbagi ke publik, feed, like, komentar).
- Server backend milik aplikasi.

---

## 4. Konsep & Struktur Data

```
Moment (nama + tanggal)          Tag (lowercase, unik)
 ├── Notes (rich text + sticker)      │
 ├── Metadata                         │  many-to-many
 └── Media ───────────────────────────┘
      foto / video / file
```

| Entitas | Atribut utama | Aturan |
|---|---|---|
| **Moment** | id, nama, tanggal momen, notes (dokumen rich text, disimpan sebagai JSON), cover media, created_at, updated_at | Identitas unik = **nama + tanggal**. Nama sama dengan tanggal berbeda = momen berbeda. Tanggal momen default = `created_at`, bisa diubah pengguna. Momen bersifat **bebas**: tidak dibatasi rentang waktu, media bisa ditambahkan kapan saja. |
| **Media** | id, moment_id, tipe (foto/video/file), path lokal, waktu ambil, caption (opsional) | Satu media milik **satu** momen. **Wajib** punya momen. |
| **Tag** | id, nama | Selalu **lowercase**, di-trim, spasi diganti `-` (dash). Nama tag unik. Setiap media **wajib** punya minimal 1 tag. |
| **MediaTag** | media_id, tag_id | Satu media bisa punya banyak tag; satu tag bisa dipakai banyak media. |
| **NotePage** | Disimpan sebagai JSON di kolom `moments.notes` (bukan tabel terpisah): mode, template_id, elements | **Satu per momen.** Setiap elemen: tipe, x, y, lebar, tinggi, rotasi, urutan lapisan (z), data (teks / media_id / sticker_id / stroke / audio). |
| **Sticker** | id, sumber (bawaan / buatan sendiri), pack, nama, path aset | Sticker bawaan disertakan di aplikasi; sticker buatan sendiri hasil cutout disimpan lokal dan bisa dipakai ulang. |
| **VoiceNote** | id, moment_id, path audio, durasi, waveform | Disimpan lokal, ikut backup. |

**Dua cara pengelompokan:**
- **Group by Moment** — statis, ditentukan pengguna saat capture. Cocok untuk "kejadian".
- **Group by Tag** — dinamis, lintas momen. Cocok untuk "tema" (mis. `keluarga`, `kuliner`, `kucing`).

---

## 5. Alur Utama

Ada dua pintu masuk:
- **Alur A — Capture-first:** ambil foto/video/file dulu, lalu tentukan tag + momen.
- **Alur B — Moment-first:** buat momen dulu, lalu pilih/ambil foto untuk dimasukkan.

Di kedua alur, **tag dan momen wajib diisi** sebelum media tersimpan.

### 5.1 Alur A — Capture-first

```
[1] Buka app
      │
[2] Ambil momen ── foto / video (kamera) / pilih file
      │            capture berulang: ambil terus sampai selesai
      │            semua item masuk ke satu sesi (batch)
      │
      ▼  tekan "Selesai"
[3] Masukkan tag (WAJIB) ── ketik manual, auto-lowercase, spasi → dash
      │                       muncul suggestion tag yang sudah ada
      │                       bisa lebih dari satu tag
      │
[4] Pilih / buat momen (WAJIB) ── ketik nama baru, atau
      │                            pilih suggestion momen yang sudah ada
      │                            (selalu tampil "Nama — Tanggal")
      │
[5] Simpan ── tag + momen diterapkan ke SEMUA item dalam batch sekaligus
```

Tujuan: pengguna cukup memasukkan tag dan momen **satu kali** untuk seluruh foto/video yang diambil berulang dalam satu sesi.

#### Detail tiap langkah (Alur A)

**Langkah 1 — Buka app**
- *(Usulan)* App langsung membuka layar kamera / tombol capture yang besar, supaya momen tidak terlewat.

**Langkah 2 — Ambil momen**
- Sumber: kamera foto, kamera video, atau pilih file dari perangkat.
- **Capture berulang:** pengguna bisa memotret/merekam terus-menerus tanpa diinterupsi input apa pun. Semua hasil masuk ke batch sesi ini.
- Tampilkan penghitung kecil (mis. "12 item") dan tombol **Selesai** untuk lanjut ke langkah tag.
- *(Usulan)* Sebelum lanjut, pengguna bisa meninjau batch dan membuang item yang tidak diinginkan.
- File disalin ke penyimpanan internal aplikasi.

**Langkah 3 — Tag (wajib)**
- Input teks manual.
- Saat mengetik, aplikasi mencari tag yang sudah ada (prefix / contains match) dan menampilkan suggestion.
- Normalisasi otomatis:
  - lowercase: `Kuliner` → `kuliner`
  - trim spasi di awal/akhir
  - spasi di tengah diganti dash: `Liburan Bali` → `liburan-bali`
  - *(Usulan)* spasi/dash berturut-turut digabung jadi satu dash: `liburan  bali` → `liburan-bali`
  - karakter yang diizinkan **hanya** `a-z`, `0-9`, dan `-`; karakter lain ditolak saat diketik (tidak masuk ke input)
  - *(Usulan)* dash di awal/akhir dibuang: `-kuliner-` → `kuliner`
- Minimal **1 tag**; tombol lanjut nonaktif sebelum ada tag.
- Tag baru dibuat otomatis jika belum ada.
- Bisa memasukkan lebih dari satu tag (tampil sebagai chip).
- Tag yang dimasukkan di sini diterapkan ke **semua media dalam sesi capture**; bisa diubah per media nanti.
- *(Usulan)* Tampilkan tag yang baru saja/paling sering dipakai sebagai pilihan cepat.

**Langkah 4 — Momen (wajib)**
- Nama momen bebas diketik pengguna.
- Saat mengetik, muncul suggestion momen yang sudah ada, **selalu disertai tanggal**, contoh:
  - `Liburan Bali — 12 Des 2026`
  - `Liburan Bali — 3 Mar 2025`
- Tanggal yang ditampilkan di suggestion = **tanggal momen**: default tanggal dibuat (`created_at`), atau tanggal yang didefinisikan pengguna jika sudah diubah.
- Memilih suggestion = semua item di batch ditambahkan ke momen tersebut.
- Mengetik nama baru = momen baru dibuat, tanggal momen default **hari ini** (bisa diubah saat itu juga atau nanti).
- Jika nama + tanggal sama persis dengan momen yang sudah ada, aplikasi memakai momen yang sudah ada (tidak membuat duplikat).
- *(Usulan)* Sebelum mengetik, tampilkan beberapa momen terbaru sebagai pilihan cepat.

**Langkah 5 — Simpan**
- Tag dan momen diterapkan ke **semua item dalam batch** sekaligus.
- Data tersimpan lokal, tanpa internet.
- Keterangan/cerita momen bisa ditambahkan sekarang atau nanti dari halaman detail momen (agar capture tetap cepat).

### 5.2 Alur B — Moment-first

```
[1] Home → "Buat Momen"
      │
[2] Isi nama momen (WAJIB) + tanggal (default hari ini, bisa diubah)
      │   + keterangan/cerita (opsional)
      │
[3] Isi tag (WAJIB) ── aturan sama dengan Alur A
      │
[4] Tambah media ── pilih foto/video/file dari galeri (multi-select)
      │              atau buka kamera (capture berulang)
      │
[5] Simpan ── tag diterapkan ke semua media yang ditambahkan
```

### 5.3 Draft Sesi Capture

- Setiap item yang diambil langsung disimpan lokal sebagai bagian dari **draft batch**, sebelum tag dan momen diisi.
- Jika aplikasi ditutup, crash, atau HP mati di tengah sesi, draft tetap ada.
- Saat aplikasi dibuka lagi, pengguna diberi pilihan: **lanjutkan draft** (lanjut capture atau isi tag + momen) atau **buang draft**.
- Media di draft belum muncul di Group by Moment / Group by Tag sampai tag dan momen diisi.
- *(Usulan)* Hanya ada satu draft aktif dalam satu waktu.

### 5.4 Menambah Media ke Momen yang Ada

- Momen yang sudah ada juga bisa dibuka lalu ditambah media baru (kamera atau galeri); pengguna tetap diminta tag untuk batch media baru tersebut (default: tag terakhir yang dipakai di momen itu, bisa diubah).

---

## 6. Functional Requirements

### FR-01 — Capture Media
- Ambil foto dan rekam video dari kamera perangkat.
- Pilih file dari galeri/penyimpanan (multi-select).
- Banyak item per sesi capture.
- *(Perlu konfirmasi)* Rekam audio/voice note?
- *(Perlu konfirmasi)* Jenis file yang didukung dan batas ukuran.

### FR-02 — Tagging
- Sesuai Langkah 3 di atas.
- Tambah/hapus tag per media setelah tersimpan.
- *(Usulan)* Halaman kelola tag: rename, merge dua tag, hapus tag.

### FR-03 — Momen
- Sesuai Langkah 4 di atas.
- Edit nama, tanggal, dan notes momen (FR-11).
- Pilih foto sampul (cover) dan urutan media dalam momen.
- *(Usulan)* Pindahkan media ke momen lain, merge dua momen, split satu momen.
- *(Usulan)* Caption per media selain cerita utama momen.

### FR-04 — Tampilan Group by Moment
- Daftar momen sebagai kartu: cover, nama, tanggal, jumlah media, cuplikan cerita.
- Diurutkan berdasarkan tanggal momen (terbaru di atas).
- Halaman detail momen: semua media + cerita + tag yang dipakai di dalamnya.

### FR-05 — Tampilan Group by Tag
- Daftar semua tag beserta jumlah media dan thumbnail.
- Membuka tag = semua media bertag tersebut, dikelompokkan per momen asalnya.
- *(Usulan)* Filter kombinasi tag (mis. `keluarga` + `kuliner`).

### FR-06 — Pencarian
- Cari berdasarkan nama momen, tag, dan teks di notes.

### FR-07 — Hapus
- Hapus media atau momen beserta file-nya.
- *(Usulan)* "Recently Deleted" / trash sementara.

### FR-08 — Penyimpanan Lokal
- Database lokal (mis. SQLite) untuk Moment, Media, Tag, MediaTag.
- File media di direktori privat aplikasi.
- Data tetap tersedia tanpa internet.

### FR-09 — Backup & Restore via Google Sign-In
- Login Google opsional, tidak wajib untuk memakai aplikasi.
- Backup database + media ke Google Drive milik pengguna.
- Restore ke perangkat baru / setelah reinstall.
- Detail di bagian 7.1.

### FR-10 — Backup via Telegram (Draft, perlu diskusi)
- Detail di bagian 7.2.

### FR-11 — Notes: Halaman Diary (Kanvas)
Notes adalah **halaman diary** dari sebuah momen — seperti menempelkan foto ke buku lalu mencorat-coret dan menghiasnya. **Satu notes per momen.**

#### FR-11.1 Dua mode halaman
| Mode | Deskripsi |
|---|---|
| **Template** | Layout siap pakai: slot foto + area teks sudah diatur (mis. 1 foto besar + cerita, kolase 3 foto, polaroid + caption). Pengguna tinggal mengisi slot. |
| **Bebas (Free Canvas)** | **Kanvas kosong** — pengguna bebas memasukkan apa saja dan menaruhnya di mana saja: foto, teks, sticker, coretan, voice note. |

- *(Usulan)* Halaman template bisa dikonversi ke mode bebas (semua elemen jadi bisa digeser), tapi tidak sebaliknya.

#### FR-11.2 Elemen yang bisa dimasukkan ke halaman
| Elemen | Detail |
|---|---|
| **Foto / video** | Diambil dari media momen itu. Tampil seperti foto yang ditempel ke buku (opsional: bingkai polaroid, selotip/washi tape). |
| **Teks** | Kotak teks dengan rich text: bold, italic, underline, strikethrough, heading, list, checklist, quote, highlight / warna teks (palet terbatas). |
| **Sticker** | Dari pack bawaan (offline) atau **sticker buatan sendiri** (FR-11.4). |
| **Coretan (drawing)** | Gambar tangan bebas dengan jari/stylus: beberapa jenis pena, warna, ketebalan, penghapus. |
| **Voice note** | Rekaman suara yang tampil sebagai **widget** (tombol play, durasi, waveform) dan bisa diputar langsung di halaman (FR-11.5). |
| *(Usulan)* Elemen diary | Cap waktu, mood, cuaca, lokasi. |

#### FR-11.3 Manipulasi elemen (mode bebas)
- Geser (drag), ubah ukuran (pinch), putar (rotate) setiap elemen.
- Atur urutan lapisan: bawa ke depan / kirim ke belakang.
- Duplikat, hapus, kunci posisi elemen.
- Undo / redo.
- **Autosave** setiap perubahan; tidak ada tombol simpan.

#### FR-11.4 Sticker buatan sendiri (cutout)
- Pengguna bisa membuat sticker dengan **memotong objek dari foto** (mis. wajah kucing, makanan).
- Cara memotong:
  - **Otomatis** — deteksi objek utama (subject segmentation) dengan satu ketukan.
  - **Manual** — lasso / gambar garis keliling objek, sebagai cadangan.
- Hasil cutout disimpan ke koleksi sticker pribadi dan bisa dipakai ulang di momen lain.
- *(Usulan)* Opsi garis tepi putih (outline) agar terlihat seperti sticker sungguhan.
- **Catatan teknis (offline):** pemotongan otomatis harus berjalan **tanpa internet**.
  - iOS: Vision / VisionKit (subject lifting) bawaan sistem, on-device.
  - Android: ML Kit Subject Segmentation memakai model yang **diunduh lewat Google Play Services** (butuh internet sekali, dan tidak selalu tersedia). Alternatif: **bundle model segmentasi** di dalam aplikasi (mis. TFLite) agar tetap offline. Perlu dievaluasi.

#### FR-11.5 Voice note
- Rekam suara langsung dari halaman notes.
- Hasil rekaman tampil sebagai widget yang bisa diputar langsung (play/pause, durasi, waveform), dan bisa digeser seperti elemen lain.
- File audio disimpan lokal bersama media momen dan ikut ter-backup.

#### FR-11.6 Penyimpanan halaman
- Halaman punya **lebar tetap** dan **tinggi tidak terbatas**: halaman memanjang ke bawah mengikuti isinya.
- Posisi & ukuran elemen disimpan **relatif terhadap lebar halaman** (unit lebar = 1), bukan pixel, agar tata letak sama di HP berbeda ukuran.
- Elemen di luar layar tidak di-render (virtualisasi) agar halaman panjang tetap ringan.

#### FR-11.7 Ekspor halaman
- Halaman diary bisa diekspor sebagai gambar (PNG/JPEG) untuk disimpan ke galeri atau dibagikan manual lewat share sheet sistem.
- Halaman panjang diekspor utuh sebagai satu gambar panjang. *(Usulan: opsi dipotong per layar.)*

#### FR-11.8 Template
- Pilihan template ditampilkan sebagai **carousel** (geser kiri-kanan untuk melihat pratinjau, ketuk untuk memakai).
- Daftar awal: 1 foto besar + cerita, kolase 3 foto, polaroid + caption, dua foto berdampingan, foto + checklist, halaman teks saja.
- Halaman disimpan sebagai dokumen JSON (daftar elemen + properti); teks di dalamnya ikut terindeks untuk pencarian (FR-06).
- Berjalan sepenuhnya offline.

---

## 7. Detail Backup (Bahan Diskusi)

### 7.1 Opsi A — Google Drive (via Google Sign-In)
- Scope Drive terbatas:
  - `drive.appdata` — folder tersembunyi khusus aplikasi, atau
  - `drive.file` — terlihat di Drive pengguna, hanya file buatan aplikasi.
- Format: arsip (mis. ZIP) database + media, atau backup inkremental per file.
- Kelebihan: kuota 15 GB gratis, restore mudah, API resmi & stabil.
- Kekurangan: perlu verifikasi OAuth app di Google Cloud Console untuk rilis publik.

### 7.2 Opsi B — Telegram

**B1. Telegram Bot API**
- Pengguna membuat bot via @BotFather, memasukkan bot token + chat ID.
- Upload maks **50 MB** per file; download (`getFile`) maks **20 MB** per file → backup dipecah (chunk) ≤ 20 MB.
- Aplikasi menyimpan indeks `file_id` untuk restore.
- Kelebihan: implementasi relatif mudah. Kekurangan: setup bot teknis untuk pengguna awam.

**B2. Telegram Client API (MTProto / TDLib)**
- Login nomor telepon, backup ke **Saved Messages**, batas file 2 GB (4 GB Premium).
- Kelebihan: UX natural, batas besar. Kekurangan: implementasi kompleks, perlu `api_id`/`api_hash`, risiko ToS.

**Rekomendasi awal:**
1. Google Drive sebagai backup utama (MVP).
2. Telegram sebagai opsi lanjutan, mulai dari B1 + chunking ≤ 20 MB.
3. Enkripsi backup di perangkat (mis. AES-256 dengan passphrase pengguna) sebelum dikirim ke cloud mana pun.

---

## 8. Design Guidelines

Target: **minimalis, tenang di mata, tidak terasa "AI slop"/template generik**, dan flow mudah dipakai.

### 8.1 Prinsip
1. **Konten adalah hero.** Foto/video mengambil ruang terbesar; UI mengalah.
2. **Sedikit elemen, banyak ruang.** Whitespace yang cukup, tanpa kartu bertumpuk berlebihan.
3. **Satu aksen warna.** Palet netral (putih/hitam/abu hangat) + satu warna aksen untuk aksi utama.
4. **Tipografi sebagai struktur.** Hierarki dibangun dari ukuran & weight huruf, bukan dari kotak, garis, dan ikon berlebihan. Maksimal 1–2 typeface.
5. **Flow pendek.** Capture → tag → nama momen → simpan, tanpa layar tambahan yang tidak perlu. Aksi utama di zona jempol (bagian bawah layar).
6. **Konsisten.** Grid 8pt, radius sudut seragam, ikon dari satu set yang sama.
7. **Light & dark mode** dari awal.

### 8.2 Yang Dihindari (ciri "AI slop")
- Gradient ungu/biru neon, glassmorphism, glow, dan shadow tebal.
- Emoji sebagai ikon, ilustrasi 3D/blob generik.
- Kartu dengan border + shadow + gradient sekaligus.
- Terlalu banyak badge, chip warna-warni, dan label dekoratif.
- Teks marketing/onboarding panjang yang tidak perlu.
- Animasi berlebihan; gunakan transisi halus dan cepat saja.

### 8.3 Referensi Arah Visual (untuk didiskusikan)
- Nuansa seperti jurnal/buku foto: tenang, editorial, banyak ruang putih.
- Rekomendasi: buat moodboard + wireframe low-fidelity untuk 5 layar inti sebelum high-fidelity:
  1. Kamera / capture
  2. Input tag
  3. Input nama momen
  4. Home — Group by Moment
  5. Group by Tag + detail momen

---

## 9. Permissions

| Permission | Tujuan | Wajib? |
|---|---|---|
| Camera | Foto & video momen | Ya (saat capture) |
| Microphone | Rekam suara pada video dan voice note di notes | Ya (saat merekam) |
| Akses media / file (photo picker) | Upload file dari galeri | Ya (saat upload) |
| Internet | **Hanya** untuk backup/restore | Hanya saat backup |
| Location | Jika momen menyimpan lokasi (GPS tidak butuh internet) | Perlu konfirmasi |

**Catatan teknis:**
- Di **Android**, permission `INTERNET` bersifat all-or-nothing — tidak bisa dibatasi per domain di level OS. Pembatasan "internet hanya untuk backup" dijamin di level aplikasi: tanpa SDK analytics/iklan, network call hanya di modul backup.
- Di **iOS** tidak ada permission internet; prinsip sama di level kode.
- Gunakan Android Photo Picker agar tidak perlu akses penyimpanan penuh.

---

## 10. Non-Functional Requirements

| ID | Kategori | Requirement |
|---|---|---|
| NFR-01 | Offline | Semua fitur selain backup berfungsi tanpa internet. |
| NFR-02 | Privasi | Tidak ada analytics/tracking/iklan. Tidak ada data ke server pihak aplikasi. |
| NFR-03 | Keamanan | Token (Google/Telegram) disimpan di secure storage (Android Keystore / iOS Keychain). |
| NFR-04 | Keamanan | *(Usulan)* Kunci aplikasi dengan PIN/biometrik. |
| NFR-05 | Keamanan | *(Usulan)* Enkripsi backup sebelum upload. |
| NFR-06 | Performa | Daftar momen/tag tetap lancar dengan ribuan item (thumbnail, lazy loading). |
| NFR-07 | Performa | Suggestion tag & momen muncul instan saat mengetik (< 100 ms, query lokal ber-index). |
| NFR-08 | Kecepatan capture | Dari buka app sampai kamera siap ≤ 2 detik (target). |
| NFR-09 | Penyimpanan | *(Usulan)* Kompresi foto/video opsional. |
| NFR-10 | Keandalan | Backup bisa dilanjutkan jika koneksi terputus (resumable/chunked). |
| NFR-11 | Ringan | Ukuran unduhan dari Play Store target **< 25 MB** (App Bundle, split per ABI). Dependensi seminimal mungkin. |
| NFR-12 | Ringan | Cold start < 2 detik di HP kelas menengah; pemakaian memori saat browsing < 200 MB. |
| NFR-13 | Ringan | Gambar selalu di-decode sesuai ukuran tampil (thumbnail), bukan resolusi penuh; video hanya diputar saat dibuka. |
| NFR-14 | Ringan | Tidak ada proses latar belakang kecuali backup yang dijadwalkan pengguna. |

---

## 11. Platform & Teknologi

- **Target platform:** Android dulu (rilis pertama), iOS menyusul. Semua keputusan desain, aset, dan teknologi sejak awal harus siap untuk iOS.
- Karena dua platform, stack harus **cross-platform** (satu codebase):
  - **Flutter** *(rekomendasi)* — satu codebase Android + iOS, plugin kamera, SQLite, Google Sign-In, dan secure storage matang; rendering UI konsisten di kedua platform (cocok untuk desain custom minimalis).
  - **React Native** — alternatif, ekosistem JS.
  - Native (Kotlin + Swift) — tidak direkomendasikan karena dua codebase.
- Kandidat library rich text editor (Flutter), perlu dievaluasi untuk dukungan sticker/embed custom:
  - `flutter_quill` — format Delta (JSON), mendukung custom embed.
  - `appflowy_editor` / `super_editor` — editor berbasis blok, lebih fleksibel untuk elemen custom.
  - Karena halaman notes berupa kanvas bebas, editor dibangun sebagai **kanvas custom** (Flutter `Stack` + gesture transform + `CustomPainter` untuk coretan); rich text editor hanya dipakai di dalam elemen kotak teks.
  - Kandidat library pendukung: `perfect_freehand` (coretan halus), `record` + `just_audio` (voice note), TFLite / ML Kit (cutout sticker).
- Hal yang perlu disiapkan untuk iOS sejak awal:
  - Aset ikon iOS (1024 × 1024, varian default / dark / tinted).
  - Teks izin (permission usage description) untuk kamera, mikrofon, foto, lokasi.
  - Google Sign-In: OAuth client untuk iOS selain Android.
  - Akun Apple Developer saat masuk fase iOS.

### 11.1 Aset Brand & Ikon (lihat canvas desain)

| Platform | Aset |
|---|---|
| Master | SVG logo mark, wordmark, lockup (terang & gelap) |
| Android | Adaptive icon: foreground, background, monochrome (themed icon Android 13+), kanvas 108 dp dengan zona aman 66 dp |
| Android | Legacy PNG mdpi–xxxhdpi, ikon Play Store 512 × 512, feature graphic 1024 × 500 |
| Android | Splash screen icon (Android 12+ SplashScreen API), ikon notifikasi putih 24 dp |
| iOS | AppIcon 1024 × 1024 tanpa transparansi: default, dark, tinted |

---

## 12. Open Questions

1. ~~Platform target~~ → diputuskan: Android dulu, iOS menyusul (lihat bagian 11).
2. Audio/voice note termasuk jenis media?
3. Jenis file apa saja yang boleh di-upload? Ada batas ukuran?
4. Field tambahan momen: lokasi, mood, orang, dll.?
5. Apakah lokasi GPS ingin direkam otomatis?
6. Google Drive: backup disembunyikan (`appdata`) atau terlihat di Drive pengguna?
7. Backup manual saja, atau otomatis terjadwal (mis. tiap malam saat Wi-Fi)?
8. Telegram: Bot API (B1) atau login user (B2)? Masuk MVP?
9. Perlu enkripsi backup dengan password pengguna?
10. Perlu kunci aplikasi (PIN/biometrik)?
11. Bahasa aplikasi: Indonesia, Inggris, atau keduanya?
12. ~~Nama aplikasi~~ → diputuskan: **moments**.
13. Jika nama + tanggal sama, apakah otomatis digabung ke momen yang ada, atau pengguna ditanya dulu?
14. Perlu tingkat **Koleksi/Album** di atas momen, atau cukup Moment + Tag? (Usulan: cukup Moment + Tag untuk MVP.)
15. Caption per media perlu di MVP, atau cukup cerita per momen?
16. Alur A: urutan tag dulu baru momen (sesuai flow sekarang), atau momen dulu? *(Pertimbangan: memilih momen dulu bisa memberi suggestion tag dari momen tersebut.)*
17. Alur B: "pilih foto" hanya dari galeri perangkat, atau juga dari media yang **sudah ada di aplikasi** (memindahkan dari momen lain)?
18. ~~Penempatan sticker~~ → diputuskan: bebas (kanvas).
19. ~~Sumber sticker~~ → diputuskan: pack bawaan + buatan sendiri dari cutout objek foto.
20. ~~Isi notes lain~~ → diputuskan: coretan, voice note (widget yang bisa diputar), foto.
21. ~~Konsep diary~~ → diputuskan: notes per momen.
22. ~~Ukuran halaman~~ → diputuskan: lebar tetap, memanjang ke bawah.
23. ~~Template~~ → diputuskan: daftar usulan, dipilih lewat carousel.
24. ~~Sticker bawaan~~ → diputuskan: desain sendiri + aset gratis dari Flaticon. **Catatan lisensi:** lisensi gratis Flaticon mewajibkan atribusi (perlu halaman kredit di aplikasi); cek syarat tiap aset sebelum dibundel.
25. **Cutout Android:** boleh memakai ML Kit (model diunduh sekali lewat Google Play Services), atau wajib 100% offline dengan model yang dibundel di aplikasi (ukuran app bertambah)?
26. ~~Ekspor halaman~~ → diputuskan: ya (FR-11.7).
---

## 13. Decision Log

| Tanggal | Keputusan | Alasan |
|---|---|---|
| 2026-12-08 | Aplikasi offline-first, data lokal | Requirement awal pengguna |
| 2026-12-08 | Internet hanya untuk backup | Requirement awal pengguna |
| 2026-12-08 | Foto dikelompokkan per momen (grup), bukan timeline datar | Pembeda utama dari galeri bawaan smartphone |
| 2026-12-08 | Dua cara grouping: by Moment dan by Tag | Momen = kejadian, tag = tema lintas momen |
| 2026-12-08 | Tag disimpan lowercase, autocomplete dari tag yang ada | Hindari duplikat tag karena beda huruf besar/kecil |
| 2026-12-08 | Identitas momen = nama + tanggal; suggestion selalu tampil dengan tanggal | Bedakan momen bernama sama di tanggal berbeda |
| 2026-12-08 | Media mendukung foto, video, dan file | Requirement pengguna |
| 2026-12-08 | Desain minimalis, hindari gaya "AI slop" | Requirement pengguna |
| 2026-12-08 | Spasi pada tag otomatis diganti dash (`liburan bali` → `liburan-bali`) | Format tag konsisten |
| 2026-12-08 | Tag (min. 1) dan momen wajib untuk setiap media | Semua media pasti terkelompok |
| 2026-12-08 | Capture berulang dalam satu batch; tag + momen diisi sekali untuk seluruh batch | Hindari input tag berulang |
| 2026-12-08 | Momen bebas (tanpa batas rentang waktu); tanggal momen = created_at atau tanggal yang didefinisikan pengguna, ditampilkan di suggestion | Menjawab kasus momen multi-hari tanpa kompleksitas rentang tanggal |
| 2026-12-08 | Dua pintu masuk: Capture-first (A) dan Moment-first (B) | Pengguna bisa buat momen dulu lalu pilih foto |
| 2026-12-08 | Momen tanpa batas rentang waktu (dikonfirmasi) | Momen multi-hari cukup satu momen dengan satu tanggal |
| 2026-12-08 | Karakter tag hanya `a-z`, `0-9`, `-` | Format tag sederhana & konsisten |
| 2026-12-08 | Sesi capture disimpan sebagai draft sampai tag + momen diisi | Foto tidak hilang jika app tertutup/crash |
| 2026-12-08 | Platform: Android dulu, iOS menyusul; semua disiapkan untuk keduanya | Rilis bertahap tanpa kerja ulang |
| 2026-12-08 | Stack cross-platform (rekomendasi Flutter) | Satu codebase untuk Android & iOS |
| 2026-12-08 | Nama aplikasi: **moments** | Keputusan pengguna |
| 2026-12-08 | Positioning: diary yang menangkap setiap momen, lebih ekspresif | Keputusan pengguna |
| 2026-12-08 | Notes momen berupa rich text editor + sticker | Ruang ekspresif seperti menghias halaman diary |
| 2026-12-08 | Logo: lanjutkan turunan arah A + C dengan filosofi jelas; palet kertas / tinta / merah rekam dipertahankan | Masukan pengguna |
| 2026-12-08 | Logo: opsi 2 dikembangkan agar jelas berbentuk buku/diary | Masukan pengguna: opsi 2 belum terbaca sebagai buku |
| 2026-12-08 | Notes = halaman diary berbentuk kanvas, satu per momen, dua mode: template & bebas | Seperti menempel foto di buku lalu mencorat-coret |
| 2026-12-08 | Isi halaman: foto, teks rich, sticker (bawaan + cutout sendiri), coretan, voice note widget | Keputusan pengguna |
| 2026-12-08 | Logo final: **Buku 1 — diary dengan pita** | Keputusan pengguna |
| 2026-12-08 | Halaman notes memanjang ke bawah; template via carousel; ekspor halaman sebagai gambar | Keputusan pengguna |
| 2026-12-08 | Sticker bawaan: desain sendiri + aset gratis Flaticon (dengan atribusi) | Keputusan pengguna |
| 2026-12-08 | Aplikasi harus ringan (NFR-11 s.d. NFR-14); minSdk Android 26 | Keputusan pengguna; minSdk 26 memungkinkan ikon full vector (tanpa PNG) |
| 2026-12-08 | Implementasi dimulai: Flutter, Android dulu | Keputusan pengguna |
| 2026-12-08 | Template diterapkan sebagai elemen awal yang tetap bebas diedit; ditambahkan di bawah isi yang ada | Memenuhi FR-11.1 tanpa dua mode editor; tidak menimpa konten |
| 2026-12-08 | Sticker buatan sendiri: cutout manual (lasso) dulu; otomatis menunggu Open Question 25 | Tetap 100 % offline tanpa menambah ukuran app |

---

## 14. Changelog

| Versi | Tanggal | Perubahan |
|---|---|---|
| 0.1 | 2026-12-08 | Draft awal dari 7 poin requirement awal |
| 0.2 | 2026-12-08 | Tambah konsep pengelompokan foto per momen |
| 0.3 | 2026-12-08 | Tambah tag (lowercase + autocomplete), Group by Tag, identitas momen nama + tanggal, capture flow 5 langkah, design guidelines; struktur dokumen disusun ulang |
| 0.4 | 2026-12-08 | Tag spasi → dash; tag & momen wajib; capture berulang per batch; tanggal momen di suggestion; tambah Alur B (Moment-first); update Open Questions |
| 0.5 | 2026-12-08 | Karakter tag `a-z0-9-`; tambah Draft Sesi Capture (5.3); konfirmasi momen tanpa batas waktu |
| 0.6 | 2026-12-08 | Platform Android dulu + iOS menyusul; rekomendasi Flutter; daftar aset ikon per platform (11.1) |
| 0.7 | 2026-12-08 | Nama "moments"; positioning diary; FR-11 Notes (RTE + sticker); entitas Sticker; kandidat library RTE; Open Questions 18–22 |
| 0.8 | 2026-12-08 | FR-11 ditulis ulang: halaman diary kanvas (template / bebas), coretan, voice note widget, sticker cutout; entitas NotePage & VoiceNote; Open Questions 22–26 |
| 0.9 | 2026-12-08 | Logo final Buku 1; halaman memanjang; template carousel; ekspor (FR-11.7); NFR ringan 11–14; mulai implementasi |
