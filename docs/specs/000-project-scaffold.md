# 000 — Scaffold Proyek Flutter

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai |
| Requirement | Bagian 11 (Platform & Teknologi), NFR-11 |

## Tujuan
Menyiapkan proyek Flutter untuk Android (utama) dan iOS (disiapkan), dengan konfigurasi build yang ringan.

## Ruang lingkup
- Termasuk: `flutter create`, dependensi dasar, konfigurasi Gradle, font, git.
- Tidak termasuk: fitur aplikasi.

## Desain teknis
- Perintah: `flutter create --org com.momentsdiary --project-name moments --platforms android,ios --empty .`
- Dependensi ditambahkan: `camera`, `image_picker`, `sqflite`, `path_provider`, `path`, `video_player`, `intl` (rincian di [TECH_STACK.md](../TECH_STACK.md)).
- `android/app/build.gradle.kts`:
  - `minSdk = 26`
  - release: `isMinifyEnabled = true`, `isShrinkResources = true`
- Font: `assets/fonts/SpaceGrotesk-Variable.ttf` (+ lisensi OFL) dari repositori Google Fonts.
- Git: `main`, remote `origin` dari `.env.local` (`REPO`). `.gitignore` menambahkan `.env`, `.env.*`, `*.local`.

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Template `--empty` | Tidak membawa kode contoh yang tidak dipakai |
| minSdk 26 | Ikon full vector, tanpa PNG legacy → APK lebih kecil |
| Hanya Space Grotesk yang dibundel | Teks isi memakai font sistem → hemat ukuran |

## Cara verifikasi
- `flutter pub get` berhasil.
- `git check-ignore .env.local` mengembalikan path (file ter-ignore).
