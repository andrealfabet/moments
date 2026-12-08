# Tech Stack — moments

| Item | Nilai |
|---|---|
| Terakhir diupdate | 2026-12-08 |
| Dokumen terkait | [REQUIREMENTS.md](../REQUIREMENTS.md), [docs/specs/](specs/) |

Dokumen ini menjelaskan teknologi yang dipakai, alasannya, dan aturan teknis proyek. Setiap kali ada dependensi atau tool baru, dokumen ini diperbarui.

---

## 1. Ringkasan

| Lapisan | Pilihan |
|---|---|
| Framework | **Flutter 3.50.2** (channel stable) |
| Bahasa | **Dart 3.14.2** |
| Platform | **Android** (rilis pertama), **iOS** (disiapkan, menyusul) |
| UI kit | `material_ui` (Material 3, dipisah dari SDK sejak Flutter 3.47) dengan tema custom |
| Database lokal | **SQLite** via `sqflite` (SQL langsung, tanpa code generation) |
| Penyimpanan file | Direktori privat aplikasi (`path_provider`) |
| State management | `ChangeNotifier` / `ValueNotifier` bawaan Flutter + `ListenableBuilder` — tanpa library tambahan |
| Navigasi | `Navigator` bawaan (imperatif, `MaterialPageRoute`) |
| Font | Space Grotesk (judul, dibundel, variable 134 KB) + font sistem (Roboto) untuk teks isi |
| Ikon aplikasi | Adaptive icon **full vector** (VectorDrawable), tanpa PNG |

**Prinsip pemilihan:** ringan (NFR-11 s.d. 14), offline-first, dependensi seminimal mungkin, tidak ada SDK analytics/iklan/tracking.

---

## 2. Lingkungan Pengembangan

| Tool | Versi / Lokasi |
|---|---|
| Flutter SDK | 3.50.2 di `%USERPROFILE%\dev\flutter` (ada di PATH user) |
| Dart | 3.14.2 (bawaan Flutter) |
| Java (JDK) | 21 LTS (Gradle memakai target JVM 17) |
| Android SDK | `%LOCALAPPDATA%\Android\Sdk` (env `ANDROID_HOME`), platform android-36.1, build-tools 37.0.0 |
| Gradle | Wrapper bawaan proyek (Kotlin DSL, `build.gradle.kts`) |
| OS dev | Windows 11 |

### Setup dari nol
```bash
git clone <repo> moments && cd moments
flutter pub get
flutter run            # ke HP Android/emulator yang terhubung
```

### Perintah harian
| Tujuan | Perintah |
|---|---|
| Analisis statis | `flutter analyze` |
| Unit/widget test | `flutter test` |
| Build debug APK | `flutter build apk --debug` |
| Build rilis (Play Store) | `flutter build appbundle --release` |
| Cek ukuran | `flutter build apk --release --analyze-size --target-platform android-arm64` |

---

## 3. Dependensi

### 3.1 Dipakai sekarang
| Paket | Versi | Fungsi | Alasan dipilih |
|---|---|---|---|
| `material_ui` | ^1.1.0 (lock 1.13.0) | Komponen Material 3 | Bawaan resmi Flutter |
| `camera` | ^0.12.2 | Preview kamera, ambil foto, rekam video | Plugin resmi; kontrol penuh untuk capture berulang dalam satu layar (FR-01) |
| `image_picker` | ^1.2.4 | Pilih banyak foto/video dari galeri | Plugin resmi; di Android memakai **Photo Picker** sistem → tidak perlu izin penyimpanan |
| `sqflite` | ^2.4.6 | Database SQLite | Ringan, matang, tanpa build_runner |
| `path_provider` | ^2.1.6 | Lokasi direktori dokumen aplikasi | Plugin resmi |
| `path` | ^1.9.1 | Utilitas path file | Paket Dart resmi |
| `video_player` | ^2.14.1 | Memutar video di viewer | Plugin resmi; hanya diinisialisasi saat video dibuka |
| `intl` | ^0.20.3 | Format tanggal Bahasa Indonesia | Paket Dart resmi |
| `record` | ^7.2.0 | Merekam voice note (AAC `.m4a`) | Native MediaRecorder, ringan; pemutaran memakai `video_player` yang sudah ada |
| `gal` | ^3.0.1 | Simpan ekspor halaman ke galeri | MediaStore; tanpa izin di Android 11+ |
| `share_plus` | ^13.3.1 | Bagikan ekspor halaman lewat share sheet | Plugin komunitas Flutter yang paling umum |

Dev: `flutter_test`, `flutter_lints` ^6.0.0.

### 3.2 Direncanakan (fase berikutnya)
| Paket (kandidat) | Untuk | Requirement |
|---|---|---|
| `file_picker` | Lampiran file selain foto/video (PDF, dokumen) | FR-01 |
| `perfect_freehand` | Coretan tangan halus | FR-11.2 |
| `flutter_quill` / `appflowy_editor` | Rich text di dalam kotak teks halaman | FR-11.2 |
| ML Kit Subject Segmentation / TFLite | Sticker cutout otomatis | FR-11.4 |
| `google_sign_in` + `googleapis` (Drive) | Backup & restore | FR-09 |
| `flutter_secure_storage` | Simpan token backup | NFR-03 |

Setiap paket baru wajib dievaluasi dampaknya ke ukuran APK sebelum ditambahkan.

---

## 4. Arsitektur

```
lib/
├── main.dart              # entry point
├── app.dart               # MaterialApp + tema
├── theme.dart             # warna, tipografi (light & dark)
├── core/                  # utilitas murni (tanpa Flutter UI): normalisasi tag, format tanggal
├── data/                  # database, model, repository, penyimpanan file
├── features/              # layar per fitur (home, capture, moment, tag, media)
└── widgets/               # komponen UI yang dipakai ulang (logo, thumbnail)
```

### 4.1 Lapisan
| Lapisan | Tanggung jawab | Aturan |
|---|---|---|
| `core/` | Logika murni, mudah di-unit-test | Tidak import Flutter UI |
| `data/` | SQLite, file media, model | Satu `MomentsRepository` sebagai pintu akses data; UI tidak menulis SQL |
| `features/` | Layar & interaksi | Membaca data lewat repository; refresh lewat `repository.revision` (`ValueNotifier<int>`) |
| `widgets/` | Komponen visual | Stateless sebisa mungkin |

### 4.2 Alur data
1. UI memanggil method repository (mis. `commitDraft`).
2. Repository menjalankan transaksi SQLite + operasi file.
3. Repository menaikkan `revision` → layar yang mendengarkan memuat ulang datanya.

---

## 5. Penyimpanan Data

### 5.1 File
```
<app documents>/
├── moments.db            # database SQLite
├── stickers/             # PNG sticker buatan sendiri (cutout)
└── media/                # semua foto, video, file (nama unik berbasis timestamp)
```
- File dari kamera **dipindah** (bukan disalin) ke `media/` segera setelah diambil → draft aman bila app tertutup.
- File dari galeri **disalin** ke `media/` agar tetap ada walau file asli dihapus.

### 5.2 Skema database (v1)
| Tabel | Kolom penting | Catatan |
|---|---|---|
| `moments` | id, name, name_key, moment_date (yyyy-MM-dd), notes (JSON halaman diary, lihat spec 005), cover_media_id, created_at, updated_at | `UNIQUE(name_key, moment_date)`; `name_key` = nama lowercase + trim |
| `media` | id, moment_id (NULL saat draft), type (photo/video/file), path, original_name, captured_at, created_at, is_draft, sort_order | Index pada `moment_id`, `is_draft` |
| `tags` | id, name (UNIQUE) | Nama sudah dinormalisasi (`a-z0-9-`) |
| `media_tags` | media_id, tag_id | PK gabungan, `ON DELETE CASCADE` |
| `stickers` (v2) | id, path, created_at | Sticker buatan sendiri (PNG di `stickers/`), spec 006 |
| `voice_notes` (v3) | id, moment_id, path, duration_ms, waveform (JSON), created_at | Rekaman suara halaman diary (`.m4a` di `media/`), spec 007 |

Foreign key aktif (`PRAGMA foreign_keys = ON`). Perubahan skema memakai `onUpgrade` dengan nomor versi.

---

## 6. Android

| Pengaturan | Nilai | Alasan |
|---|---|---|
| `applicationId` | `com.momentsdiary.moments` | Sementara; ganti sebelum rilis Play Store |
| `minSdk` | **26** (Android 8.0) | Ikon adaptive full vector tanpa PNG; menjangkau >95% perangkat aktif |
| `targetSdk` / `compileSdk` | Default Flutter | Mengikuti SDK terbaru |
| Release | `isMinifyEnabled = true`, `isShrinkResources = true` | Ukuran APK kecil (NFR-11) |
| Distribusi | App Bundle (`.aab`) → split per ABI otomatis oleh Play Store | Unduhan kecil |

### 6.1 Izin
| Izin | Sumber | Kapan diminta |
|---|---|---|
| `CAMERA` | plugin `camera` | Saat membuka layar capture |
| `RECORD_AUDIO` | plugin `camera`, `record` | Saat merekam video atau voice note |
| Akses galeri (baca) | Tidak perlu (Photo Picker) | — |
| `WRITE_EXTERNAL_STORAGE` (maxSdk 29) | app manifest, untuk `gal` | Simpan ekspor di Android 8–10 saja |
| `INTERNET` | **Tidak ada di build rilis** | Ditambahkan nanti hanya untuk backup (FR-09) |

### 6.2 Ikon & splash
- `mipmap-anydpi/ic_launcher.xml` → adaptive icon: background warna tinta, foreground vector, monochrome (themed icon Android 13+).
- Splash Android 8–11: `launch_background.xml`; Android 12+: `values-v31/styles.xml` (SplashScreen API).

---

## 7. iOS (disiapkan, belum dikerjakan)
- Folder `ios/` sudah ada dari scaffold.
- Belum: AppIcon 1024 (default/dark/tinted), teks izin di `Info.plist` (`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`), OAuth client iOS untuk backup.

---

## 8. Desain & Tema
| Token | Light | Dark |
|---|---|---|
| Latar | `#FAFAF8` | `#121212` |
| Permukaan (kartu) | `#FFFFFF` | `#1C1B1A` |
| Teks utama (tinta) | `#141414` | `#F3F2EE` |
| Teks sekunder | `#6B6862` | `#A19D95` |
| Garis | `#E7E5E0` | `#2C2A27` |
| Aksen (merah rekam) | `#FF4D2E` | `#FF4D2E` |

Tipografi: Space Grotesk untuk judul (display/headline/title), font sistem untuk teks isi. Tanpa gradient, glassmorphism, emoji sebagai ikon (lihat REQUIREMENTS bagian 8).

---

## 9. Performa (anggaran)
| Metrik | Target | Cara |
|---|---|---|
| Unduhan Play Store | < 25 MB | Minify + shrink, App Bundle, dependensi minimal |
| Cold start | < 2 detik | Tidak ada inisialisasi berat di `main()`; DB dibuka lazy |
| Memori saat browsing | < 200 MB | `Image.file(cacheWidth: …)` — decode sesuai ukuran tampil |
| Scroll | 60 fps | `ListView.builder` / `GridView.builder` (lazy) |
| Video | — | Thumbnail video berupa placeholder; player hanya dibuat saat dibuka |

---

## 10. Kualitas & Konvensi
- **Lint:** `flutter_lints` (analysis_options.yaml).
- **Test:** unit test untuk `core/` (mis. normalisasi tag) dan logika repository.
- **Bahasa:** kode & identifier dalam bahasa Inggris; teks UI dalam Bahasa Indonesia.
- **Git:** satu commit per task, pesan commit hanya berisi perubahan, tidak di-push oleh agent; `.env.local` tidak pernah di-commit.
- **Tech spec:** setiap task punya dokumen di `docs/specs/NNN-nama-task.md`.

---

## 11. Kendala Lingkungan (diketahui)
- **Endpoint security (Symantec/Broadcom) memblokir executable engine Flutter** di `%USERPROFILE%\dev\flutter\bin\cache\artifacts\engine\windows-x64\` (`impellerc.exe`, `gen_snapshot.exe`, `font-subset.exe`, `flutter_tester.exe`) → `flutter build` dan `flutter test` gagal dengan "Access is denied". `flutter analyze` tetap jalan.
- Solusi:
  - **Sekarang:** build, test, dan APK dibuat di GitHub Actions (`.github/workflows/android.yml`, spec [003](specs/003-ci-android-build.md)).
  - **Permanen:** minta IT menambahkan folder Flutter SDK ke allowlist endpoint security agar bisa build & `flutter run` lokal.
