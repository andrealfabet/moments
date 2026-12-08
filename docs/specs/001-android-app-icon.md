# 001 — Ikon Aplikasi & Splash Android

| Item | Nilai |
|---|---|
| Tanggal | 2026-12-08 |
| Status | Selesai (kode); verifikasi build tertunda — executable engine Flutter diblokir endpoint security |
| Requirement | Bagian 11.1 (Aset Brand & Ikon), Decision Log: logo final Buku 1 |

## Tujuan
Memasang logo final **"Buku 1 — diary dengan pita"** sebagai ikon launcher dan splash screen Android.

## Ruang lingkup
- Termasuk: adaptive icon (background, foreground, monochrome), splash Android 8–11 dan 12+.
- Tidak termasuk: ikon Play Store 512 px, feature graphic, ikon notifikasi, ikon iOS (task terpisah).

## Desain teknis
| File | Isi |
|---|---|
| `res/mipmap-anydpi/ic_launcher.xml` | `<adaptive-icon>` dengan background, foreground, monochrome |
| `res/values/colors.xml` | `ic_launcher_background` & `ink` = `#141414`, `paper` = `#FAFAF8` |
| `res/drawable/ic_launcher_foreground.xml` | Vector 108dp: tumpukan halaman, pita merah `#FF4D2E`, sampul `#F3F2EE`, punggung buku, huruf m |
| `res/drawable/ic_launcher_monochrome.xml` | Versi garis satu warna untuk themed icon Android 13+ |
| `res/drawable(-v21)/launch_background.xml` | Splash Android 8–11: latar tinta + foreground di tengah |
| `res/values(-night)-v31/styles.xml` | Splash Android 12+: `windowSplashScreenBackground` + `windowSplashScreenAnimatedIcon` |

- Koordinat logo dirancang di kanvas 0–100, lalu diskalakan `0.72` dan digeser (`translateX 15.19`, `translateY 18`) agar seluruh logo masuk **zona aman 66dp** di kanvas 108dp — tidak terpotong oleh mask lingkaran/squircle launcher.
- Folder `mipmap-*dpi` (PNG bawaan Flutter) dihapus karena minSdk 26 memakai adaptive icon.

## Keputusan & alasan
| Keputusan | Alasan |
|---|---|
| Full vector, tanpa PNG | Tajam di semua densitas, ukuran file < 3 KB |
| Latar ikon tinta (gelap) | Kontras tinggi; pita merah paling menonjol di latar gelap |
| Monochrome berupa garis | Sistem themed icon hanya memakai alpha; sampul terisi akan menyembunyikan huruf m |

## Cara verifikasi
- `flutter build apk --debug` sukses.
- Pasang di HP/emulator: ikon tampil di launcher (bentuk lingkaran/squircle), themed icon aktif saat "Themed icons" dinyalakan (Android 13+), splash berlatar gelap dengan logo.

## Catatan / lanjutan
- Ikon Play Store 512 × 512 dan ikon iOS butuh PNG → dibuat saat persiapan rilis.
