# PROJECT CHARTER — CyclingCoach

> Dokumen ini disusun berdasarkan analisis langsung repositori `cycling_coach_flutter`
> (README, `pubspec.yaml`, struktur `lib/src`, AndroidManifest, dan riwayat git).
> Bagian bertanda `«...»` perlu diisi/dikonfirmasi manual (nama asli, dosen, jadwal akademik).

---

## 1. Informasi Umum Proyek

| Item | Keterangan |
|---|---|
| Nama Proyek | Pengembangan Aplikasi **CyclingCoach** — Pelatih Sepeda Pribadi & Perekam GPS |
| Nama Aplikasi/Sistem | **CyclingCoach** (package `cycling_coach`, versi 1.0.0+1, App ID `com.apipppx.cyclingcoach`) |
| Pemilik Proyek / Project Owner | «Nama dosen pembimbing / ketua kelompok» |
| Project Manager | «Nama PM» |
| Anggota Tim | 1. Rafiadnan — «peran» (`Rafiadnan0666`) · 2. «Nama» (`ApipppX`) · 3. «dst.» |
| Bidang/Area Proyek | Aplikasi Mobile Kesehatan & Olahraga (sport-tech), pengembangan perangkat lunak |
| Predecessor | Tidak ada (proyek baru) — hanya riset pembanding: Strava, Garmin Connect, TrainingPeaks (semua berbayar/butuh akun) |
| Successor | Rencana lanjutan: sinkronisasi cloud, integrasi Strava API, sensor BLE (HR/power meter), versi publik di Google Play |

---

## 2. Latar Belakang / Permasalahan

**Format: Kondisi saat ini → Masalah → Dampak → Kebutuhan → Solusi**

- **Kondisi saat ini**: Pesepeda pemula/komuter ingin berlatih terukur, tetapi aplikasi populer (Strava, TrainingPeaks, Garmin Connect) berlangganan, wajib akun/internet, dan metrik sport-science (TRIMP/CTL/ATL/TSB) umumnya terkunci di paket premium. Pencatatan manual (buku/Excel) masih lazim dilakukan.
- **Masalah**:
  1. Data latihan dicatat manual → rawan lupa/salah hitung.
  2. Aplikasi gratis tidak punya analisis beban latihan dan rekomendasi harian.
  3. Perekaman GPS di HP sering mati saat layar dikunci (kebijakan hemat baterai OS).
  4. Peta/navigasi/aplikasi rute sepeda yang layak hampir selalu butuh API key berbayar atau akun.
  5. Data pengguna tersimpan di server pihak ketiga → tidak sepenuhnya milik pengguna.
- **Dampak**: Latihan tidak terukur, overtraining/cedera tidak terdeteksi, sesi GPS hilang saat HP dikantongi, dan biaya berlangganan membebani pesepeda kasual.
- **Kebutuhan**: Satu aplikasi **gratis, offline-first, tanpa akun** yang mampu merekam GPS dengan andal di latar belakang, menghitung beban latihan otomatis, memberi rekomendasi harian, dan membantu persiapan event — dengan seluruh data tersimpan lokal dan bisa diekspor.
- **Solusi**: Membangun **CyclingCoach** berbasis Flutter: perekam GPS foreground-service (tetap jalan saat layar mati + pemulihan anti-kehilangan data), analisis TRIMP/CTL/ATL/TSB, Coach AI harian, planner event + kalkulator Anti-COT, peta OpenStreetMap tanpa API key, dan backup/ekspor (JSON/GPX/CSV/PDF) sepenuhnya di perangkat.

---

## 3. Deskripsi Produk / Servis

Aplikasi mobile (satu codebase Flutter untuk Android/iOS/Web/Desktop) dengan **7 tab utama**:

| Modul / Fitur | Deskripsi |
|---|---|
| **Beranda (Dashboard)** | Target mingguan, riwayat latihan + cari/sort (Terbaru/Terjauh/Tercepat)/hapus massal, badge 🗺 GPS, impor/ekspor CSV + contoh CSV, tombol cepat Rekam GPS / Manual / Impor CSV |
| **Rekam GPS (Ahli/Utama)** | Perekaman ala Strava: peta live OSM, statistik live (jarak, waktu, kecepatan, elevasi gain, max, avg gerak, akurasi), auto-pause, filter anti GPS-jump, **foreground service** (tetap rekam saat layar mati), **backup disk tiap ±15 dtk** + pemulihan rekaman terputus, dialog simpan (nama/HR/catatan/kalori otomatis), penyederhanaan rute Douglas-Peucker |
| **Detail Sesi** | Semua metrik otomatis: tile Jarak/Durasi/Waktu gerak/Avg/Avg gerak/Max + KM tercepat/Elevasi naik-turun/Kalori, banner ⚡ Terkencang, grafik profil elevasi, split per km, peta rute (start/finish), **ekspor GPX** (impor ke Strava/Garmin), TRIMP + evaluasi sesi |
| **Jelajah (Explore)** | Pengganti GMaps tanpa API key: kolom Dari (default posisi saya) + Ke (search Nominatim / tap peta + reverse-geocode), tukar ⇅, rute sepeda OSRM profil *bicycle* + fallback FOSSGIS, **navigasi in-app** (follow + sisa jarak/ETA + auto-sampai), GPX rencana, Rekam rute, buka GMaps eksternal |
| **Coach AI** | Rekomendasi latihan hari ini (rest/easy/interval/tempo/long/taper/event), CTL/ATL/TSB, freshness, mix sesi, peringatan overreach/monotoni/deload, **laporan PDF mingguan** yang bisa dibagikan |
| **Statistik** | Lifetime totals, grafik 8 minggu / 6 bulan / 3 tahun, tren performa, distribusi zona HR, rekor & streak |
| **Event** | Target event (satu aktif), **Kesiapan: %**, progres plan latihan, jadwal latihan (checklist), **Kalkulator ETA Anti-COT** (verdict AMAN/WASPADA/OVER + pace dibutuhkan + checkpoint) dengan timer live |
| **Profil** | Nama/umur/berat/target, MaxHR (otomatis `220−umur`), tema terang/gelap, backup/restore JSON (termasuk rute GPS), bagikan aplikasi, hapus data |
| **CyclingCoach Pro (freemium nol-rupiah)** | Aktivasi via kode donasi: PDF tanpa footer promo, peta gaya Gelap (gowes malam), lencana PRO. Fitur inti (rekam/coach/statistik) tetap gratis |
| **Onboarding** | Isi nama + umur + berat → preview MaxHR otomatis → Mulai Berlatih |
| **Data & Integrasi** | DB lokal Drift/SQLite (tabel `cycling_activities`, `event_goals`, `plan_checks`, skema v7), backup JSON v1, GPX 1.1, CSV 7/8/9 kolom legacy, PDF mingguan |

---

## 4. Tujuan Proyek

Setelah proyek selesai, hal berikut berhasil dicapai:

1. **Mengembangkan aplikasi mobile Flutter** "CyclingCoach" yang berjalan di Android (utama), iOS, Web, dan Desktop dari satu codebase.
2. **Mengotomatisasi pencatatan latihan sepeda**: jarak, waktu, kecepatan, elevasi, kalori, dan split dihitung otomatis dari GPS tanpa input manual.
3. **Menyediakan analisis beban latihan tingkat sport-science secara gratis dan offline**: TRIMP, CTL, ATL, TSB, freshness, serta evaluasi tiap sesi.
4. **Memberikan rekomendasi latihan harian otomatis (Coach AI)** dan peringatan dini overreach/monotoni.
5. **Meningkatkan keandalan perekaman GPS**: tetap berjalan saat layar mati/HP dikantongi, dengan pemulihan data bila aplikasi/HP mati mendadak.
6. **Mempermudah perencanaan & monitoring event**: readiness, progres plan, dan prediksi finis Anti-COT.
7. **Menghilangkan ketergantungan layanan berbayar**: peta OSM, pencarian Nominatim, dan rute OSRM/FOSSGIS — semua tanpa API key; data 100% lokal milik pengguna.
8. **Mengurangi proses manual**: impor CSV, ekspor GPX/JSON/PDF untuk interoperabilitas dengan Strava/Garmin.

---

## 5. Hasil yang Diinginkan / Deliverables

| # | Deliverable | Bentuk / Bukti |
|---|---|---|
| 1 | **Aplikasi/software** | Build Flutter v1.0.0 (APK Android utama; iOS/Web/Desktop opsional), ter-install dan berjalan di HP fisik |
| 2 | **Database** | Drift SQLite skema v7 (`cycling_activities`, `event_goals`, `plan_checks`) + migrasi v3→v7 aman |
| 3 | **UI/UX** | 7 tab Material 3, tema terang/gelap, responsif (rail tablet/bar HP), splash screen oranye |
| 4 | **Source code** | Repo git `cycling_coach_flutter` (riwayat 12+ commit, 2 kontributor) |
| 5 | **Dokumentasi sistem** | README lengkap (fitur, panduan A–F, laporan & dokumentasi, arsitektur, alur data GPS, skema DB, file-by-file, troubleshooting) + Project Charter ini |
| 6 | **Manual penggunaan** | Panduan langkah-demi-langkah README bagian A–E (install → rekam GPS → CSV → Jelajah → backup → event) |
| 7 | **Hasil testing** | `flutter analyze` = No issues; `flutter test` = 67 tes hijau (24 inti/Coach + 21 GPS + 9 GPX + 4 PlannedRoute + 9 places/premium) |
| 8 | **Laporan proyek** | Laporan akhir + laporan PDF mingguan bawaan aplikasi |
| 9 | **Hasil integrasi data** | File GPX valid (terimpor di Strava/Garmin), CSV ekspor/impor, backup/restore JSON termasuk rute |

---

## 6. Scope / Ruang Lingkup Proyek

### In Scope (akan dibuat)
- Onboarding profil (nama/umur/berat → MaxHR otomatis), target mingguan, tema.
- CRUD latihan (tambah manual, edit tanpa menghapus rute, hapus massal), cari/sort riwayat.
- **Rekam GPS background** (foreground service, auto-pause, filter akurasi/jump, resume, backup anti-hilang).
- Peta OpenStreetMap (live + rute tersimpan), grafik elevasi, split/km, max/avg-gerak, kalori, TRIMP.
- Ekspor **GPX** + bagikan; impor/ekspor **CSV**; backup/restore **JSON**.
- **Jelajah**: pencarian tempat (Nominatim), rute sepeda (OSRM bicycle + fallback FOSSGIS), navigasi in-app, rute ke GMaps eksternal.
- **Coach AI** harian + warning + **laporan PDF** mingguan.
- Statistik (grafik 8 minggu/6 bulan/3 tahun, zona HR, rekor, streak).
- **Event planner** + kesiapan + jadwal + **Kalkulator ETA Anti-COT** + timer live.
- Freemium Pro via **kode donasi** (tanpa pembayaran nyata).
- UI Bahasa Indonesia, mode offline-first, lisensi peta dengan atribusi OSM (ODbL).

### Out of Scope (tidak dibuat)
- Akun pengguna, login multi-user, dan sinkronisasi/cloud server.
- Integrasi resmi API Strava/Garmin (interop hanya via file GPX/CSV).
- Pairing langsung sensor eksternal (BLE/ANT+ HR strap, power meter) — HR diisi manual/estimasi.
- Payment gateway nyata (Pro diaktifkan dengan kode donasi, bukan transaksi komersial).
- Aplikasi smartwatch (Wear OS/watchOS) dan aplikasi native terpisah per platform.
- Fitur sosial (feed, kudos, klub, live segment).
- Navigasi turn-by-turn bersuara (peta mengikuti + banner ETA saja).
- AI/ML berbasis server (Coach AI = mesin aturan lokal, bukan model ML terlatih).

> Tujuan scope ini: mencegah **scope creep** — setiap permintaan di luar daftar In Scope harus melalui persetujuan PM/Owner.

---

## 7. Faktor Penentu Keberhasilan (terukur)

1. **100% fitur inti 7 tab berfungsi** tanpa error kritis saat demo di HP fisik.
2. **`flutter analyze` = "No issues found!"** dan **67/67 tes otomatis hijau**.
3. **Rekaman GPS tahan ≥1 jam dengan layar mati** tanpa kehilangan lebih dari interval backup (maks. ±15 detik data terakhir).
4. **Pemulihan bencana terbukti**: HP/app dibunuh di tengah rekam → sesi masih bisa disimpan/pulihkan (jarak tidak hilang total).
5. **File GPX hasil ekspor berhasil diimpor** ke Strava atau Garmin (validasi interoperabilitas), CSV bolak-balik (ekspor→impor) konsisten.
6. **Perhitungan sport-science tervalidasi**: TRIMP/CTL/ATL/TSB dan split dihitung benar pada data uji (unit test + sampel manual).
7. **Aplikasi selesai sesuai timeline** semester dan seluruh dokumentasi (README, charter, laporan) rampung.
8. **Zero-cost**: berjalan penuh tanpa API key dan tanpa layanan berbayar (Rp 0).

---

## 8. Keuntungan yang Diharapkan

| Penerima Manfaat | Keuntungan |
|---|---|
| **Pengguna (pesepeda)** | Latihan terukur gratis; rekomendasi harian; rekaman GPS andal; data milik sendiri (lokal + ekspor) |
| **Pengguna pemula** | Onboarding sederhana, semua metrik dihitung otomatis, tanpa istilah rumit/akun |
| **Tim pengembang (mahasiswa)** | Pengalaman nyata Flutter/Riverpod/Drift/GIS, portofolio produk siap pakai, publikasi v1.0.0 |
| **Institusi/kampus (stakeholder)** | Produk tugas akhir berfungsi penuh yang bisa didemokan dan dikembangkan lanjut |
| **Komunitas/klub sepeda** | Alternatif zero-cost untuk pembinaan latihan; interoperabilitas GPX dengan alat yang sudah dipakai |
| **Ekosistem (Strava/Garmin)** | Data latihan pengguna tetap bisa masuk lewat standar GPX — tidak terisolasi |
| **Manajemen/pembimbing proyek** | Proyek terukur: scope jelas, tes otomatis, dokumentasi lengkap, risiko teridentifikasi |

---

## 9. Teknologi yang Digunakan

| Kategori | Teknologi | Peran |
|---|---|---|
| Bahasa Pemrograman | **Dart** (SDK ^3.13.4) | Seluruh aplikasi |
| Framework | **Flutter 3 + Material 3** | UI multi-platform (Android/iOS/Web/Desktop) |
| State Management | **flutter_riverpod ^3.4.3** | Injeksi dependensi & state reaktif |
| Database | **Drift ^2.35.1** (SQLite) + `drift_flutter` | DB lokal offline-first, skema v7, `watch()` reaktif; Web via WASM (`sqlite3.wasm`, `drift_worker.js`) |
| Preferensi | `shared_preferences` | Profil, target, MaxHR, tema, backup rekaman berjalan |
| Peta | **flutter_map 8.3.2** + `latlong2` | Render tile **OpenStreetMap tanpa API key** (primer Esri WorldStreetMap, fallback HOT, gelap Esri Canvas Dark Gray) |
| GPS/Lokasi | `geolocator ^13` + **`flutter_background_service` ^5.1** + `permission_handler` | Stream lokasi `bestForNavigation`, **foreground service** isolate (jalan saat layar mati), izin lokasi/notifikasi/baterai |
| Geocoding & Routing | HTTP ke **Nominatim** + **OSRM** (fallback **FOSSGIS**) via `http ^1.2.2` | Cari tempat, reverse-geocode, rute sepeda — semua layanan publik gratis |
| Grafik | `fl_chart ^1.2.0` + `flutter_animate` | Bar/line statistik, profil elevasi, animasi UI |
| Dokumen & Berbagi | `pdf`, `share_plus`, `path_provider`, `file_picker`, `intl` | Laporan PDF, share CSV/GPX/JSON, impor file, format angka/tanggal |
| Splash | `flutter_native_splash` | Splash oranye (#FC4C02) saat cold start |
| Development Tools | **VS Code / Android Studio**, Git (+ GitHub), `build_runner`/`drift_dev` (codegen), `flutter_lints ^6` | Editor, versi kontrol, generasi kode Drift, linting |
| OS Pengembangan/Target | Windows 10/11 (dev), **Android** (target utama, min sesuai Flutter), iOS/Web/Windows/Linux/macOS (dukungan sekunder) | Platform build & deploy |
| Server | **Tidak ada server sendiri** — hanya layanan publik gratis (OSM tiles, Nominatim, OSRM/FOSSGIS) tanpa API key | Biaya Rp 0 |

---

## 10. Jadwal Proyek

Asumsi durasi **1 semester (±16 minggu)**, minggu kerja fleksibel. Tabel ini dapat langsung dikembangkan menjadi **Gantt Chart**.

| Aktivitas | Durasi | Output |
|---|---|---|
| Analisis kebutuhan (riset Strava/Garmin, studi sport-science TRIMP/CTL/ATL/TSB, survei kebutuhan pesepeda) | 2 minggu | Dokumen requirement, referensi formula & praktik terbaik |
| Perancangan (arsitektur Flutter/Riverpod/Drift, wireframe 7 tab, skema DB, alur data GPS) | 2 minggu | Desain UI/UX, skema DB v1–v7, diagram alur (UML/flow) |
| Development iterasi 1 — inti: onboarding, riwayat CRUD, input manual, Coach AI, statistik | 3 minggu | Aplikasi dasar berjalan + DB Drift |
| Development iterasi 2 — GPS: perekam background, peta OSM, elevasi, split, GPX, recovery | 3 minggu | Fitur rekam GPS lengkap ala Strava |
| Development iterasi 3 — Jelajah + Event: routing sepeda, navigasi in-app, ETA Anti-COT, PDF, Pro, backup/restore | 3 minggu | Aplikasi fitur lengkap v1.0.0 |
| Integration (regenerasi Drift `build_runner`, Web WASM, manifest izin, simbol & signing rilis) | 1 minggu | Build debug/release lintas target lolos |
| Testing (67 unit/widget test, uji lapangan GPS di HP fisik termasuk layar mati & pemulihan crash, audit layout) | 1–2 minggu | Test result hijau, catatan bug + perbaikan |
| Dokumentasi (README lengkap, manual penggunaan, charter, laporan, troubleshooting) | 1 minggu | README + PROJECT_CHARTER + laporan akhir |
| Deployment / Maintenance (rilis v1.0.0, distribusi APK, pemantauan bug, rencana rilis lanjutan) | 1 minggu | Sistem final v1.0.0 terdistribusi |

---

## 11. Estimasi Biaya

Pendekatan proyek: **zero-cost** (semua tool open-source / layanan publik gratis).

| Komponen | Biaya | Catatan |
|---|---|---|
| SDM | Rp 0 | Proyek akademik (estimasi nilai waktu tim 5 orang × 16 minggu — bukan pengeluaran) |
| Hardware | Rp 0 | Laptop/PC & HP Android milik tim (nilai aset ± Rp 8.000.000, tanpa pembelian baru) |
| Software | Rp 0 | Flutter, Dart, VS Code, Git, Drift, Flutter packages — semua gratis |
| Server/Hosting | Rp 0 | Tanpa server sendiri; OSM tiles + Nominatim + OSRM/FOSSGIS = layanan publik gratis |
| Domain | Rp 0 | Tidak memerlukan domain (tidak ada web server) |
| API Key (peta/routing) | **Rp 0** | Rancangan sengaja tanpa API key (OSM murni) |
| Testing | Rp 0 | HP fisik & emulator milik tim |
| Publikasi (opsional) | ± Rp 400.000 | Google Play Console US$25 sekali bayar; distribusi APK langsung = Rp 0 |
| Maintenance | Rp 0 | Waktu internal ± 2 jam/minggu (rilis patch) |
| **Total (wajib)** | **Rp 0** | |
| **Total (dengan publikasi Play Store, opsional)** | **± Rp 400.000** | |

---

## 12. Estimasi Sumber Daya

### SDM
| Peran | Tugas Utama | Personel |
|---|---|---|
| Project Owner / Pembimbing | Arah proyek, validasi requirement | «Nama dosen/pembimbing» |
| Project Manager | Jadwal, pembagian task, monitoring git | «Nama» |
| System Analyst | Requirement, formula TRIMP/CTL/ATL/TSB, alur data GPS, skema DB | «Nama» |
| UI/UX Designer | Wireframe 7 tab, tema Material 3, responsif | «Nama» |
| Programmer (Flutter/Dart) | Seluruh modul `lib/src` + codegen Drift | Rafiadnan (`Rafiadnan0666`), «Nama» (`ApipppX`) |
| Tester | 67 unit/widget test, uji lapangan GPS, audit edge-case | «Nama» |
| Dokumentasi | README, manual, charter, laporan | «Nama» |

### Hardware
- Laptop/PC (Windows 10/11) untuk development — 1 per anggota.
- **HP Android fisik dengan GPS** + USB debugging (wajib untuk uji rekam; emulator hanya mock route).
- (Opsional) HR monitor/speed sensor untuk validasi data.

### Software
- VS Code / Android Studio + plugin Flutter & Dart
- Flutter SDK 3.x + Dart, Git, browser Chrome/Edge
- `build_runner` + `drift_dev` (generasi `app_database.g.dart`)
- PowerShell/Git Bash, Windows Developer Mode ON (symlink plugin Windows)
- `flutter_lints` (mutu kode), emulator Android (opsional)

---

## 13. Perencanaan Aktivitas Secara Global (WBS Ringkas)

```
Analisis  →  Perancangan  →  Development (3 iterasi)  →  Integration  →  Testing  →  Deployment  →  Maintenance
```

| Fase | Sub-Aktivitas (WBS) |
|---|---|
| 1. Analisis | Riset aplikasi sepeda pembanding; kumpulkan formula sport-science; tentukan scope & user flow |
| 2. Perancangan | Arsitektur folder `lib/src`; desain 7 tab + onboarding; skema Drift (`cycling_activities`, `event_goals`, `plan_checks`); alur data GPS ujung-ke-ujung; rencana race-condition service latar |
| 3. Development — Iterasi 1 (inti) | Model & util (`geo_utils`, `coach_engine`, `health_stats`, `csv_utils`); DB + migrasi; dashboard CRUD/search/sort/bulk delete; input manual; Coach AI; statistik |
| 4. Development — Iterasi 2 (GPS) | `track_service` foreground isolate; `track_recorder` state machine; peta live + rute; auto-pause & filter; elevasi/split/max/avg-gerak; backup `track_backup_v1`; `restoreInterrupted()`; dialog simpan; detail sesi; GPX |
| 5. Development — Iterasi 3 (lanjutan) | Jelajah (Nominatim/OSRM/FOSSGIS + navigasi in-app); event & ETA Anti-COT; laporan PDF; backup/restore JSON; Pro & paywall; onboarding; tema; splash |
| 6. Integration | Manifest izin Android (lokasi/foreground/notifikasi/baterai, `foregroundServiceType=location` Android 14+); Info.plist iOS; Web WASM drift; signing & app ID rilis; `build_runner` |
| 7. Testing | 67 tes otomatis; uji HP fisik (rekam 1 jam layar mati, pemulihan crash, GPS jump); uji share/picker di HP; uji lintas perangkat; audit layout (Wrap/Flexible); daftar perbaikan |
| 8. Deployment | Build rilis v1.0.0; distribusi (APK/Play Store); verifikasi install bersih |
| 9. Maintenance | Pantau laporan bug; perbaikan patch; dokumentasi troubleshooting; backlog fitur successor (cloud/BLE/Strava API) |

---

## 14. Batasan Proyek

1. **Waktu terbatas 1 semester** (±16 minggu).
2. **Satu codebase Flutter** — Android sebagai target utama; iOS/Web/Desktop best-effort (iOS butuh Mac + Xcode untuk validasi penuh).
3. **Database lokal saja** (SQLite/Drift) — tanpa server, tanpa akun, tanpa sinkronisasi multi-device (pindah HP via backup/restore manual).
4. **Role pengguna tunggal** (single-user lokal) — tidak ada admin/multi-role.
5. **Tanpa aplikasi mobile native tersendiri** dan tanpa smartwatch (Wear OS/watchOS).
6. **Tanpa integrasi API eksternal resmi** (Strava/Garmin) — hanya file GPX/CSV/JSON.
7. **Bergantung pada layanan publik gratis** (OSM, Nominatim, OSRM/FOSSGIS): butuh internet untuk peta/pencarian/rute, dan bisa down (mitigasi: fallback server + rekam GPS tetap offline).
8. **Akurasi GPS & elevasi tergantung perangkat**; sebagian HP menghentikan service latar (butuh pengaturan baterai manual).
9. **HR & kalori estimasi** bila tanpa HR monitor — bukan pengukuran laboratorium.
10. **UI Bahasa Indonesia** saja (belum multi-bahasa) dan Pro tanpa pembayaran nyata (kode donasi).

---

## 15. Asumsi Proyek

1. Tim memiliki perangkat **laptop/PC + HP Android ber-GPS** dan kemampuan Dart/Flutter.
2. **Koneksi internet tersedia** untuk tile peta, pencarian tempat, dan routing (rekam GPS & analisis tetap berjalan offline).
3. **Izin lokasi & notifikasi diberikan** (minimal *WhileUsing*, idealnya *Allow all the time* + pengecualian optimasi baterai).
4. **Layanan publik OSM/Nominatim/OSRM tetap tersedia** selama dan setelah proyek tanpa biaya.
5. Stakeholder (dosen/pembimbing) menyediakan kebutuhan/arahan dan tenggat akademik.
6. Data latihan awal bersifat opsional (bisa impor CSV/contoh CSV) — sistem tidak bergantung data eksternal.
7. Tim mengikuti panduan build pada README (mis. Developer Mode Windows, regenerasi Drift, file WASM web) sehingga lingkungan dev konsisten.
8. Pengguna akhir memahami penggunaan dasar HP/smartphone (izin, GPS, bagikan file).

---

## 16. Risiko Proyek

| Risiko | Probabilitas | Dampak | Mitigasi |
|---|---|---|---|
| Requirement berubah / tambah fitur (scope creep) | Sedang | Timeline mundur | Scope in/out jelas (Bagian 6), kontrol perubahan via PM/Owner, validasi requirement awal |
| OS Android membunuh service GPS latar (Xiaomi/Oppo/Vivo) | Tinggi | Rekaman terputus | Foreground service + WAKE_LOCK + tombol *Buka Pengaturan* baterai + backup disk ±15 dtk (**sudah diimplementasi**) |
| HP mati/app dibunuh saat rekam | Sedang | Data sesi hilang | `track_backup_v1` + `restoreInterrupted()` + banner **Simpan Hasil** (**sudah diimplementasi**) |
| Hujan data/akurasi GPS buruk (jump, noise) | Tinggi | Jarak/kecepatan salah | Filter akurasi >25 m & jump >80 km/jam; max-speed anti-noise; step elevasi ≥2 m (**sudah diimplementasi**) |
| Server publik OSRM/Nominatim down | Sedang | Pencarian/rute gagal sementara | Fallback FOSSGIS, fallback label koordinat, pesan error yang jelas; rekam tetap jalan |
| Bug layout rilis (mis. `Flexible` dalam `Wrap`) hanya muncul di build release | Sedang | Layar rusak/abu-abu di HP | Widget test, audit layout, pull-refresh `AlwaysScrollableScrollPhysics` (**sudah diperbaiki**) |
| Breaking changes dependensi (mis. `file_picker` v13, CARTO berbayar) | Sedang | Build/error runtime | Versi di-pin di `pubspec`, dokumentasi di README, checklist upgrade |
| Kehilangan data pengguna (data lokal, tanpa cloud) | Sedang | Riwayat hilang permanen | Backup/restore JSON + ekspor GPX/CSV + panduan backup rutin |
| Anggota tim tidak aktif / beban tidak merata | Sedang | Produktivitas turun | Monitoring commit/task, pembagian WBS jelas, code review lintas anggota |
| Masalah lingkungan dev (Windows symlink/Developer Mode, JDK/Gradle warning) | Sedang | Dev terhambat | Panduan README + `GRADLE_OPTS`, `--enable-native-access` (**sudah didokumentasikan**) |
| Lisensi/atribusi peta dilanggar (ODbL) | Rendah | Masalah legal | Atribusi `© OpenStreetMap contributors` **wajib tampil** (sudah diimplementasi) |
| Bug ganda aplikasi/FC di Android 14+ (foreground service type) | Rendah | App crash saat mulai rekam | `foregroundServiceType="location"` di manifest (**sudah diperbaiki**) |
| Keterbatasan waktu semester | Tinggi | Deliverable tidak lengkap | Prioritas MoSCoW: inti (rekam/coach/statistik) dulu, fitur Pro/navigasi menyusul; jadwal Bagian 10 |

---

## Persetujuan (Sign-off)

| Peran | Nama | Tanda Tangan | Tanggal |
|---|---|---|---|
| Project Owner / Pembimbing | «...» | | |
| Project Manager | «...» | | |
| Anggota Tim 1 | Rafiadnan | | |
| Anggota Tim 2 | «...» | | |

> Catatan versi: dokumen v1.1 — diperbarui dari kondisi repo Desember 2026
> (CyclingCoach v1.0.0+1, DB skema v7, 67 tes hijau, PlannedRoute + laporan
> PDF lanjutan). Placeholder `«...»` wajib diisi sebelum diserahkan.
