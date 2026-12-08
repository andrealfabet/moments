# 003 — CI: Build Android di GitHub Actions

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (aktif setelah di-push ke GitHub) |
| Requirement | TECH_STACK bagian 11 (kendala lingkungan), NFR-11 |

## Tujuan
Endpoint security (App Control) di laptop pengembang memblokir executable engine Flutter, sehingga `flutter build` dan `flutter test` tidak bisa jalan lokal. Build, test, dan APK dibuat di server GitHub.

## Fungsionalitas
- Workflow `.github/workflows/android.yml` berjalan saat:
  - push ke `main`
  - pull request
  - manual (`workflow_dispatch`, tombol **Run workflow** di tab Actions)
- Langkah: `flutter pub get` → `flutter analyze` → `flutter test` → `flutter build apk --release --split-per-abi` → tampilkan ukuran APK → upload artifact.
- Artifact `moments-apk-<nomor run>` berisi:
  - `app-arm64-v8a-release.apk` — untuk hampir semua HP Android modern
  - `app-armeabi-v7a-release.apk` — untuk HP 32-bit lama
- Artifact disimpan 14 hari.
- Run lama di branch yang sama dibatalkan otomatis bila ada push baru.

## Desain teknis
| Item | Nilai |
|---|---|
| Runner | `ubuntu-latest` |
| Java | Temurin 21 (cache Gradle) — lint Android Gradle Plugin butuh JDK 21 (`List.removeLast`) |
| Flutter | 3.50.2 stable via `subosito/flutter-action@v2` (cache aktif) |
| Signing | Release memakai debug key (lihat `build.gradle.kts`) — bisa dipasang langsung, **belum** untuk Play Store |

## Cara memakai
1. Push ke GitHub (dilakukan pemilik repo).
2. Buka repo → tab **Actions** → run "Android build" terbaru.
3. Setelah hijau, unduh artifact di bagian bawah halaman run → ekstrak ZIP.
4. Kirim `app-arm64-v8a-release.apk` ke HP → buka → izinkan "Install unknown apps" → pasang.

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| APK release, bukan debug | Ukuran realistis (minify + shrink), performa sesuai produksi |
| Split per ABI | APK lebih kecil; cukup unduh yang arm64 |
| Debug signing sementara | Belum ada keystore rilis; keystore nanti disimpan di GitHub Secrets, tidak di repo |

## Cara verifikasi
- Run workflow hijau; log langkah "APK sizes" menampilkan ukuran APK.
- APK terpasang dan terbuka di HP.

## Lanjutan
- Keystore rilis via GitHub Secrets + build `.aab` untuk Play Store.
- Job iOS (runner macOS) saat fase iOS dimulai.

## Riwayat perbaikan
| Tanggal | Masalah | Perbaikan |
|---|---|---|
| 2026-12-08 | Run pertama gagal di `lintVitalAnalyzeRelease` (`image_picker_android`, `camera_android_camerax`): `NoSuchMethodError: java.util.List.removeLast()` — lint berjalan di JDK 17, sedangkan method itu baru ada di Java 21 | CI memakai Temurin **JDK 21** (sama dengan mesin dev) |
