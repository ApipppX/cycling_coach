# CyclingCoach — Strava-like GPS Cycling Coach (Flutter, offline-first)

Pelatih sepeda pribadi + **perekam GPS ala Strava**: peta live OpenStreetMap,
auto-pause, rute tersimpan per sesi, ekspor GPX, analisis beban sport-science
(TRIMP / CTL / ATL / TSB), Coach AI harian, planner event, statistik, dan
**laporan PDF mingguan** yang siap dibagikan — semua offline-first, tanpa akun.

## Daftar isi

- [Fitur](#fitur)
- [Cara pakai GPS](#cara-pakai-gps-strava-like-background)
- [Panduan lengkap](#panduan-lengkap-dari-nol-sampai-bisa)
- [Laporan dan dokumentasi](#laporan-dan-dokumentasi)
- [Troubleshooting](#troubleshooting-masalah--sebab--obat)
- [Stack & cara kerja](#stack--cara-kerja)
- [File-by-file](#file-by-file-libsrc)
- [Audit weirdness](#audit-weirdness-diperiksa--diperbaiki)
- [Perintah](#perintah)
- [Skema versi](#skema-versi--kompatibilitas)
- [Catatan build](#catatan-build)

## Fitur

- **Beranda**: target mingguan, riwayat + cari/sort (Terbaru/Terjauh/Tercepat)/
  hapus massal, badge 🗺 GPS, impor & contoh CSV, speed-dial **Rekam GPS** +
  **Manual** + **Impor CSV**.
- **Rekam GPS** (Strava-like, **background service v2 — tetap jalan saat
  layar mati / app di-background**):
  - Peta live **OpenStreetMap via `flutter_map`** (stack yang sama dengan Leaflet.js di web:
    `TileLayer` + `PolylineLayer` + `MarkerLayer`).
  - Stats live **otomatis**: jarak, waktu total, kecepatan kini, **elevasi gain**,
    **Max (km/h)**, **Avg gerak (km/h)**, akurasi ±m, jumlah titik + jam mulai.
  - **Auto-pause** saat diam (lampu merah), filter anti GPS-jump, akurasi buruk dibuang.
  - Foreground service Android (`location` type) + notifikasi permanen
    `● Merekam … km` — **boleh kunci layar / buka app lain**.
  - **Backup anti-hilang** tiap ~15 dtk/50 titik ke disk: bila HP mati / OS
    membunuh service, buka tab Rekam → **Pulihkan rekaman terputus** (paused)
    → Lanjut atau Selesai+Simpan. Data tidak hilang total.
  - Bila service dibunuh tapi titik sudah ada: banner error menawarkan
    **Simpan Hasil (X km)** langsung, bukan cuma "Rekam Lagi".
  - Start → Jeda/Lanjut → Selesai → dialog simpan (nama/HR/catatan,
    kalori otomatis) → masuk DB + evaluasi sesi.
  - Rute disederhanakan (Douglas-Peucker ±4 m) agar DB ringan, tetap start/finish akurat.
  - **Rekam mengikuti rute**: rute GPX/OSRM/event dari Jelajah tampil
    sebagai **garis biru elektrik solid + outline putih** di peta Rekam
    (kontras di tema terang maupun Gelap), lengkap dengan banner nama, jarak,
    elevasi, ETA, dan sumber rute. GPS **tidak** mulai sendiri — tekan
    **Mulai Rekam Rute** saat siap. Lihat §C3.
- **Detail sesi** (semua otomatis dari rute, tanpa input): tile Jarak/Durasi total/
  **Waktu gerak**/Avg/**Avg gerak**/**Max + KM tercepat**/Elevasi naik±turun/**Kalori**,
  banner **⚡ Terkencang KM X**, **grafik profil elevasi** (smoothed, min/max),
  **split per km** (KM tercepat di-highlight ⚡), peta rute (pin start hijau +
  finish), tombol **Bagikan GPX** (impor ke Strava/Garmin), durasi real GPS,
  TRIMP, evaluasi sesi.
- **Jelajah** (pengganti GMaps, tanpa API key): kolom **Dari** (default
  **Posisi saya**) + **Ke**, tukar ⇅, tap peta + reverse-geocode nama jalan,
  rute sepeda OSRM bicycle + fallback FOSSGIS, metadata jarak/elevasi/ETA,
  **Mulai** (navigasi in-app:
  follow + sisa jarak/ETA + auto-sampai), **Rekam** (membawa rute ke layar
  Rekam), **Import GPX**, **Ulangi**, **GMaps** eksternal. Lihat §C2.
- **CyclingCoach Pro** (nol-rupiah via kode donasi di paywall): PDF bersih
  tanpa footer promo, gaya peta Gelap untuk gowes malam (Rekam + Jelajah),
  lencana PRO di Profil. Inti app (rekam/coach/statistik) tetap gratis.
- **Coach AI**: rekomendasi hari ini (rest/easy/interval/tempo/long/taper/event)
  dengan format profesional baku — **Sesi Latihan Berikutnya**, **Catatan Sesi**,
  **Kenapa Sesi Ini?**, dan **Struktur Minggu**. Metrik beban: TRIMP/CTL/ATL/TSB
  plus **TSS/NP/IF/VI** (proxy power tanpa power meter), skor keyakinan data,
  peringatan overreach/monotoni/deload.
- **Evaluasi Sesi**: **Kesimpulan Utama** (maks. 3 kata), **Kekuatan**, dan
  **Perhatian** berbasis fisiologi — termasuk saran glikogen pasca-sesi (TSS).
- **Laporan PDF mingguan**: Coach AI → **Bagikan Laporan PDF** — identitas +
  target + event, ringkasan 7 hari, TSS/CTL/ATL/TSB + NP/IF/VI, zona HR,
  rekor, daftar sesi GPS, rekomendasi 4 bagian, dan peringatan. PRO = PDF
  bersih tanpa footer promo. Panduan lengkap di
  [Laporan dan dokumentasi](#laporan-dan-dokumentasi).
- **Statistik**: lifetime totals, grafik 8 minggu / 6 bulan / 3 tahun, tren,
  distribusi zona HR, rekor & streak.
- **Event**: **Kesiapan: %**, **Progres plan**, **Jadwal latihan**, **rute
  GPX panitia** (impor `.gpx` → preview peta → buka langsung di Jelajah),
  tombol **Kalkulator ETA Anti-COT** + Timer live.
- **Profil**: nama/umur/berat/target, MaxHR, tema, **CyclingCoach Pro**,
  backup/restore JSON (termasuk rute GPS), bagikan app, hapus data.

## Cara pakai GPS (Strava-like, background)

1. Buka tab **Rekam** (atau tombol **Rekam GPS** di Beranda).
2. Izinkan **Location** saat diminta, lalu setujui **Allow all the time /
   Selalu izinkan** + **Notifikasi** (diminta otomatis saat Mulai Rekam).
   Nyalakan GPS HP.
3. Tunggu chip akurasi `±… m` kecil (<15 m ideal), tekan **Mulai Rekam**.
   Muncul notifikasi permanen `● Merekam … km` = service latar hidup.
4. Gowes. Peta mengikuti (tombol lokasi untuk on/off follow). Diam = auto-pause.
   **Boleh kunci layar / buka WA / kantongi HP** — rekaman tetap jalan.
5. **Jeda** bila istirahat warung, **Lanjut** setelahnya, **Selesai** di finish.
6. Isi nama/HR/catatan (jarak/waktu/elevasi/kalori/max/avg-gerak sudah
   otomatis) → **Simpan**. Sesi muncul di Beranda dengan badge 🗺 GPS;
   buka Detail untuk peta + banner Terkencang + ekspor GPX.
7. **HP Xiaomi/Oppo/Vivo masih putus?** Di layar Rekam ketuk
   **Buka Pengaturan** → Battery → *No restrictions / Jangan optimalkan* +
   kunci app di Recent (🔒). Ini perilaku OS, bukan bug app.
8. **HP mati / app dibunuh tiba-tiba?** Buka lagi tab Rekam →
   **Pulihkan rekaman terputus** (atau banner error → **Simpan Hasil**).
   Backup ditulis tiap ~15 dtk, maksimal rugi 15 dtk terakhir.

> v2: tracking memakai **foreground service** (`track_service.dart`), bukan
> foreground-only. Elapsed dihitung di service sehingga akurat walau UI
> dibekukan OS saat layar mati. Jeda manual benar-benar menghentikan jarak.

## Panduan lengkap (dari nol sampai bisa)

### A. Install & jalan pertama kali — dari mana ke mana

| Dari (kondisi) | Ke (hasil) | Caranya |
|---|---|---|
| Belum ada Flutter | Flutter 3.47+ terpasang | Ikuti [flutter.dev/install](https://flutter.dev/install), lalu `flutter doctor` |
| Repo baru di-clone | Depedensi siap | `flutter pub get` |
| Tabel DB berubah | Kode Drift regenerasi | `dart run build_runner build` |
| Kode siap dites | Yakin tak ada error | `flutter analyze` (harus No issues) + `flutter test` (67 hijau) |
| Mau coba di HP | App jalan di Android | Colok HP (USB debugging ON) → `flutter run` → pilih device |
| Tak ada HP | Coba di laptop | `flutter run` → pilih **Chrome** (peta + DB jalan; GPS = lokasi kasar browser) atau **Windows** (butuh Developer Mode ON untuk symlink plugin) |
| Buka app pertama kali | Onboarding selesai | Isi nama + umur + berat → preview `MaxHR otomatis: X bpm` (`220−umur`) → **Mulai Berlatih** → Beranda |

### B. Rekam gowes pakai GPS — langkah demi langkah

Beranda → **Rekam GPS** (atau tab **Rekam**): tekan **Mulai Rekam** → gowes →
**Jeda** saat istirahat → **Lanjut** → **Selesai** → isi nama/HR/catatan (kalori
& elevasi sudah dihitung otomatis) → **Simpan**. Hasilnya:

- Masuk riwayat Beranda dengan badge 🗺 GPS,
- Detail berisi **tile statistik + grafik elevasi + split/km + peta + GPX**,
- Otomatis masuk hitungan Coach (TRIMP/CTL/ATL/TSB), Statistik, dan PDF.

### C. Catat manual / impor CSV — apa ke apa

- **Manual**: tombol **Manual** → isi 2 dari 3 (jarak, durasi, kecepatan) →
  sisanya otomatis → Simpan & Evaluasi.
- **CSV**: Beranda → **Impor CSV**. Format header:
  `id,nama,tanggal,jarak_km,elevasi_m,kecepatan_kmh,hr_bpm,catatan`
  (HR & catatan boleh kosong; file contoh via **Contoh CSV**). CSV = ringkasan
  tanpa rute — rute hanya dari rekaman GPS / restore JSON.
- **Contoh baris**: `,Gowes Pagi,2026-09-01,25.50,150,25.0,140,"Rute biasa"`

### C2. Cari rute & navigasi (tab Jelajah — pengganti GMaps, tanpa API key)

Tab **Jelajah** = GMaps mini khusus sepeda, semua gratis tanpa key
(peta OSM + cari Nominatim + rute OSRM profil bicycle):

1. Kolom **Dari** otomatis = **Posisi saya** (tombol 📍 untuk isi ulang);
   kolom **Ke** = ketik nama tempat / jalan / kota, atau **tap peta**
   (chip di atas peta nunjukin tap mengisi Dari atau Tujuan — ketuk ikon
   pin di tiap kolom untuk ganti target; tap jalan langsung jadi nama
   jalan via reverse-geocode).
2. Tombol **⇅** menukar Dari–Tujuan; **🧹** membersihkan.
3. Rute sepeda **ramah gowes** (profil bicycle: hindari tol/motorway)
   otomatis digambar + metadata jarak, elevasi (bila GPX punya data),
   dan estimasi waktu. Server primer OSRM, fallback FOSSGIS bila primer
   down. Kamera otomatis memuat seluruh rute dengan padding aman untuk
   layar pendek.
4. **Mulai** = navigasi DI DALAM app (peta mengikuti posisimu, banner sisa
   jarak + ETA live, berhenti otomatis saat sampai <50 m di bagian akhir
   rute — aman untuk rute loop start/finish sama, tombol **Berhenti** untuk
   batal). Tak perlu GMaps.
5. **Rekam** = buka layar Rekam GPS sambil membawa rute yang sedang tampil
   (GPX/OSRM) sebagai jalur **biru elektrik solid + outline putih**. Banner
   rute menampilkan nama, jarak, elevasi (GPX), ETA, sumber, dan jumlah titik.
   GPS **tidak** merekam otomatis — tekan **Mulai Rekam Rute** saat siap.
6. **Import GPX** = impor file `.gpx` (langsung jadi rute + endpoint
   navigasi), atau bagikan rute rencana ke Strava/Garmin/head unit. File cukup
   dipilih dari WhatsApp/Downloads — tanpa koneksi ke server.
7. **Ulangi** = hitung ulang rute; **GMaps** = buka rute di Google Maps
   (opsi eksternal bila butuh turn-by-turn suara). Untuk rute GPX impor,
   tombol berubah menjadi **Lihat** (kembali ke tampilan seluruh rute).

### C3. Rekam sambil mengikuti rute (GPX / OSRM / event)

1. Pilih rute di **Jelajah** (cari Dari–Tujuan, impor **GPX**, atau buka
   rute event dari layar Event), lalu tekan **Rekam**.
2. Layar Rekam menampilkan banner rute: nama, jarak, elevasi (GPX),
   estimasi waktu, sumber (GPX/OSRM/Event), dan jumlah titik. Jalur
   rencana digambar **biru elektrik solid dengan outline putih** di bawah
   jejak GPS oranye, dengan pin start/finish dan kamera yang otomatis
   memuat seluruh rute.
3. GPS **belum merekam** saat layar dibuka. Tekan **Mulai Rekam Rute**
   untuk memulai; tombol **Jeda/Selesai** tetap seperti rekaman biasa.
4. Setelah selesai, sesi tersimpan seperti biasa (peta, split/km, GPX).
   Rute rencana tidak ikut tersimpan sebagai jejak rekaman — yang
   tersimpan hanya perjalanan GPS yang benar-benar ditempuh.

### D. Backup / restore — kapan pakai apa

| Mau apa | Ke mana | Caranya |
|---|---|---|
| Simpan cadangan | Beranda Profil → **Backup (JSON)** → file dishare (WA/GDrive) | Berisi latihan + event + pengaturan, **termasuk rute GPS** |
| Pindah HP / balikkan data | Profil → **Restore (JSON)** → pilih file → **Timpa** | Menimpa SEMUA data sekarang; backup lama (tanpa rute) tetap bisa direstore |
| Pindah ke Strava/Garmin | Detail sesi GPS → **Bagikan GPX** | File `.gpx` standar, tinggal upload |
| Laporan ke pelatih / arsip | Coach AI → **Bagikan Laporan PDF** | PDF mingguan: ringkasan 7 hari + TSS/CTL/ATL/TSB + NP/IF/VI + zona + rekor + sesi GPS + rekomendasi. PRO = tanpa footer promo |

### E. Event & Anti-COT — alur hari-H

Tab **Event** → isi nama + tanggal + target km → lihat **Kesiapan: %** +
**Progres plan** + **Jadwal latihan (N hari)** (centang progres). Di kartu
**Rute GPX panitia**, tekan **Impor GPX dari panitia** → pilih file `.gpx`
(jarak/elevasi event otomatis menyesuaikan) → **Buka di Jelajah** → **Mulai**
untuk navigasi mengikuti rute resmi. Hari-H buka tombol **Kalkulator ETA
Anti-COT** (atau langsung tab kalkulator):

- Pilih preset sekali ketuk (**Fun 50K**, **Audax 100K/200K/300K/400K/600K**
  + COT brevet standar) atau isi target, COT, jam start manual.
- Mode **OTOMATIS** (default): KM + speed + waktu diambil dari rekaman GPS.
  Kartu GPS punya tombol **Mulai Rekam / Jeda / Lanjut / Peta** langsung, jadi
  tidak perlu pindah layar. Hasil dihitung ulang sendiri tanpa menggeser
  layar; jam start ikut flag-off GPS (termasuk tanggal agar event lewat
  tengah malam tetap benar) dan COT berjalan dari jam start — termasuk saat
  berhenti.
- **Ringkasan tetap** di atas layar selalu menampilkan verdict, jam finis,
  pace yang dibutuhkan, dan cadangan waktu. Rincian (statistik + checkpoint)
  ada di bawah isian, jadi update otomatis tidak menggeser kolom yang sedang
  diketik.
- Mode **MANUAL**: simulasi pra-gowes, isi 2 dari 3 (KM/speed/waktu) dan hasil
  terhitung otomatis. Tombol **Ambil dari GPS** menyalin data rekaman, plus
  **Dari jam start** dan **Timer live** (jadi **Live ON**).
- Tombol bawah menyesuaikan mode: **SEGARKAN ETA** (GPS live), **HITUNG DARI
  ISIAN** (otomatis tanpa GPS), atau **HITUNG PREDIKSI** (manual).

## Laporan dan dokumentasi

### 1. Laporan mingguan PDF dari dalam app

**Coach AI → Bagikan Laporan PDF** membuat
`laporan_mingguan_cyclingcoach.pdf` di folder temp, lalu membuka share sheet
Android/iOS (WA, email, GDrive, printer). Tidak perlu akun/internet — semua
angka dihitung dari data lokal.

| Bagian PDF | Isi otomatis |
|---|---|
| Identitas | nama rider, target km/minggu, MaxHR, event aktif + hitung H- |
| Ringkasan 7 hari | jarak, jumlah sesi, kecepatan rata-rata, estimasi kalori |
| Beban latihan | TSS / CTL / ATL / TSB + label freshness, NP / IF / VI, training load kumulatif, mix sesi |
| Acuan & cakupan | sesi acuan terakhir, baris **Sesi GPS n/m dengan peta rute** |
| Zona & rekor | zona HR dominan, tabel Z1–Z5, rekor terjauh/tercepat/tanjakan |
| Daftar sesi | tanggal, nama, jarak, kecepatan, HR (maks. 10 sesi terakhir) |
| Rekomendasi Coach | Sesi Latihan Berikutnya, Catatan Sesi, Kenapa Sesi Ini?, Struktur Minggu, peringatan |
| Footer | edisi gratis = promo halus; **PRO** = PDF bersih tanpa footer |

- Laporan menghitung **7 hari berjalan (Senin–hari ini)**, bukan 7 sesi
  terakhir. Sesi manual dan CSV ikut dihitung; peta rute hanya tersedia untuk
  sesi GPS/GPX.
- Untuk lampiran per sesi, buka **Detail sesi → Bagikan GPX** (interop
  Strava/Garmin) dan salin tile statistik/split. Ringkasan semua sesi bisa
  diekspor sebagai CSV dari Beranda.
- Bila share sheet tidak muncul: cek storage tidak penuh, lalu ulangi. PDF
  selalu ditulis ulang memakai `path_provider.getTemporaryDirectory()`.

### 2. Artefak laporan proyek (akademik / portofolio)

| Artefak | Sumber | Cara menghasilkan |
|---|---|---|
| Dokumen proyek | [`PROJECT_CHARTER.md`](PROJECT_CHARTER.md) | Lengkapi placeholder `«...»` (nama dosen/PM/anggota), lampirkan sebagai Bab 1–2 |
| Manual pengguna | README bagian **Panduan lengkap A–E** + §Laporan ini | Ekspor Markdown → PDF (VS Code, Typora, atau GitHub → Print) |
| Bukti kualitas | `flutter analyze` + `flutter test` | **No issues** + **67/67 tes hijau**; simpan screenshot output |
| Bukti build | `flutter build apk --release` | APK di `build/app/outputs/flutter-apk/` |
| Bukti fitur | 7 tab + laporan PDF + GPX | Screenshot / screen recording di HP fisik |
| Data contoh | **Contoh CSV**, backup JSON, file GPX | Impor ke app, lampirkan file sebagai bukti interoperabilitas |
| Validasi interop | Detail sesi → **Bagikan GPX** | Impor ke Strava/Garmin, screenshot hasilnya |

**Checklist sebelum menyerahkan laporan:**

1. `flutter analyze` → **No issues found!**
2. `flutter test` → **67/67 lulus** (24 inti/Coach, 21 GPS, 9 GPX,
   4 PlannedRoute, 9 places/premium).
3. Ganti placeholder `«...»` di `PROJECT_CHARTER.md` dan sesuaikan tanggal.
4. Pastikan angka di dokumen sesuai kode: DB **skema v7**, backup JSON v1,
   7 tab, PDF mingguan.
5. Lampirkan 1 laporan PDF mingguan, 1 file GPX, dan 1 CSV hasil ekspor.
6. Build APK rilis; catat ukuran file dan tanggal build di laporan.
7. Simpan README + charter + APK dalam satu folder arsip (mis. `docs/`),
   lalu push ke GitHub agar tautan di laporan bisa dibuka dosen.

> Untuk laporan akhir, alur paling cepat: jalankan app di HP → rekam 2–3
> sesi (satu GPS, satu manual) → buka Coach AI → **Bagikan Laporan PDF** →
> ekspor GPX/CSV → screenshot tiap tab → tempel semuanya ke lampiran
> bersama README dan charter.

## Troubleshooting (masalah → sebab → obat)

| Gejala | Sebab umum | Obat |
|---|---|---|
| Layar putih di Chrome + error `web parameter needs to be set` | `web/sqlite3.wasm` / `drift_worker.js` hilang | File wajib ada (dari release drift = `pubspec.lock`); jangan hapus folder `web/` |
| `Type 'X' not found` setelah `pub get` | Cache compiler basi | `flutter clean` → `flutter pub get` → run lagi |
| Peta abu-abu / tile tak muncul | Offline / tile OSM diblokir | Nyalakan internet; OSM butuh koneksi saat lihat peta (rute GPS tetap terekam offline) |
| Tile putih tulisan "API KEY REQUIRED" diagonal | Server CARTO kini wajib API key berbayar | Sudah diperbaiki: primer Esri WorldStreetMap + fallback HOT (tanpa key). Update ke versi ini |
| Rute sepeda tak ditemukan di Jelajah | Server OSRM primer down / jalan tak tersambung | App otomatis coba server fallback FOSSGIS (`routing.openstreetmap.de/routed-bike`); bila dua-duanya gagal coba titik lain yang di jalan raya |
| GPS tak dapat fix / akurasi besar | Di dalam gedung / GPS HP mati | Keluar ruangan, nyalakan Location, tunggu chip `±… m` < 15 |
| `Izin lokasi ditolak` | Permission denied / forever | Settings → Apps → CyclingCoach → Location → Allow + notifikasi ON |
| Rekaman berhenti saat layar mati (Xiaomi/Oppo/Vivo) | OS membunuh service walau foreground | Layar Rekam → **Buka Pengaturan** → Battery *No restrictions*; kunci app di Recent 🔒; izin Location = *Allow all the time* |
| Banner "Pelacakan latar berhenti" tapi ada jarak | OS membunuh service di tengah jalan | **Jangan panik — data aman**: ketuk **Simpan Hasil (X km)** di banner/tombol, atau **Pulihkan rekaman terputus** bila app sempat mati total |
| Sinyal GPS terputus >30 dtk | GPS HP mati / di basement | Nyalakan GPS, keluar ruangan; banner hilang otomatis saat fix masuk lagi |
| Area abu-abu kosong di Beranda HP | Bug lama `Flexible` di dalam `Wrap` (sudah diperbaiki) | Update ke versi ini; bila masih: `flutter clean` → run ulang. Bar Contoh CSV kini `Row+Expanded` yang legal |
| `Building with plugins requires symlink` (Windows) | Developer Mode mati | `start ms-settings:developers` → Developer Mode **ON** |
| Grafik elevasi "Tanpa data" | GPS tak memberi altitude (mis. browser / HP tanpa barometer fix) | Wajar — jarak & peta tetap benar; di HP outdoor ada datanya. Detail tetap tunjukkan gain/loss/split/max |
| Angka kalori/TRIMP "aneh" | Tanpa HR / berat belum diisi | Isi berat di Profil + pakai HR monitor; tanpa HR = estimasi dari jarak |
| Impor CSV/Restore tak bereaksi | User tekan Batal pada file picker | Normal — Batal = diam (v13 kembalikan list kosong, bukan crash). Pilih file `.csv`/`.json` untuk lanjut |
| Share CSV/JSON/GPX gagal di HP | Folder temp tak bisa ditulis | Sudah pakai `path_provider.getTemporaryDirectory()` (bukan `Directory.systemTemp`); coba lagi + pastikan storage tidak penuh |
| Tombol **Bagikan Laporan PDF** tak membuka share sheet | Tidak ada aplikasi share / storage penuh | Pastikan ada WA/email/Drive, storage cukup; ulangi. Laporan tetap bisa dibuat walau belum ada sesi minggu ini (tertulis "Belum ada sesi") |

## Stack & cara kerja

| Lapisan | Teknologi | Peran |
|---|---|---|
| UI | Flutter 3 + Material 3, Riverpod | 7 tab (`home_shell.dart` + `IndexedStack` lazy agar Beranda instant di HP kentang) |
| Peta | `flutter_map` 8.3.2 + `latlong2` (tanpa key: primer Esri WorldStreetMap + fallback HOT `tile.openstreetmap.fr/hot`; gelap = Esri Canvas Dark Gray) | Render tile — template persis Leaflet.js `L.tileLayer` (`TileLayer`/`PolylineLayer`/`MarkerLayer`). Atribusi `© OpenStreetMap contributors · Powered by Esri` wajib tampil |
| GPS | `geolocator` ^13 (`bestForNavigation`, `distanceFilter: 3 m`, interval 1 dtk) + `flutter_background_service` ^5.1.0 (foreground `location`) + `permission_handler` | Stream di **isolate service** (tetap jalan layar mati) + izin WhileUsing/Always + notifikasi + `ignoreBatteryOptimizations` + backup disk anti-hilang |
| DB lokal | **Drift (SQLite)** via `drift_flutter`, migrasi **v7** | Tabel `cycling_activities` (+`route_json`, `duration_sec`), `event_goals`, `plan_checks`. Offline-first, reactive `watch()` |
| Prefs | `SharedPreferences` | target mingguan, MaxHR, profil, berat, tema, onboarded + **`track_backup_v1`** (sesi berjalan) |
| Grafik | `fl_chart` | Bar/line statistik + profil elevasi |
| Laporan | `pdf` + `share_plus` + `path_provider` (`getTemporaryDirectory`) | PDF mingguan (ringkasan 7 hari, TSS/CTL/ATL/TSB, NP/IF/VI, zona, rekor, sesi GPS, rekomendasi) + share CSV/JSON/GPX via temp dir yang benar di HP |
| Util | `intl`, `file_picker` v13 (`pickFiles()->List<PlatformFile>`), `path`, `flutter_animate` | Format, impor, path, animasi |

### Alur data GPS (ujung ke ujung, background)

```
geolocator stream (isolate service) → _BgEngine (filter+jarak+elevasi+auto-pause+elapsed wall-clock)
  → event 'pos' delta + 'full' sync → TrackRecorder (UI, Riverpod) → LiveTrackMap + stats live
  → backup disk tiap 15 dtk (track_backup_v1) → finish() → simplifyRoute(4 m) → encodeRoute()
  → Drift upsertActivity() → watchActivities() → Beranda / Detail (decode + max/moving/fastest/split/elev)
  → shareGpx() via buildGpx() / backup JSON (routeJson ikut)
  → buildWeeklyReportPdf() → share sheet PDF mingguan (WA/email/cetak)
HP mati/dibunuh → loadTrackBackup() → restoreInterrupted() (paused) → Lanjut / Selesai+Simpan
```

### Database (Drift SQLite, file `cycling_coach_database`)

- `cycling_activities`: `id, name, distance (m), total_elevation_gain (m),`
  `average_speed (m/s), start_date (ISO), average_heart_rate, note,`
  **`route_json` (TEXT `[[lat,lng,ele,t],…]`, `''` = manual),**
  **`duration_sec` (REAL, `0` = hitung dari jarak/kecepatan)**.
- `event_goals`: `id, name, event_date, target_distance_km, target_elevation_m, created_at,`
  **`route_json` (rute resmi GPX panitia, `''` = belum ada)** (satu event aktif:
  `saveSingleEvent` menimpa).
- `plan_checks`: `date (PK yyyy-MM-dd)` — checklist manual plan event.
- Migrasi: v3→v4 `note`, v4→v5 drop `rpe`, **v5→v6 tambah `route_json` +
  `duration_sec`**, **v6→v7 tambah `route_json` di `event_goals`** (try/catch
  agar upgrade parsial aman). Regenerasi: `dart run build_runner build`.
- Web (Chrome/Edge): SQLite berjalan via WASM — `web/sqlite3.wasm` +
  `web/drift_worker.js` **wajib ada** (diambil dari release drift yang sama
  dengan `pubspec.lock`: drift 2.35.1; `DriftWebOptions` di `app_database.dart`).
  Jangan upgrade `drift` tanpa mengunduh ulang kedua file itu.

## File-by-file (lib/src)

```
main.dart                    → init SharedPrefs + Drift, inject via Riverpod overrides.
models/models.dart           → POJO CyclingActivity (+routeJson/durationSec/hasRoute),
                               GpsPoint (lat/lng/ele/t), EventGoal, msToKmh helpers.
models/planned_route.dart    → PlannedRoute (GPX/OSRM/Event): jarak/elevasi/durasi
                               asli, penyederhanaan Douglas-Peucker untuk peta,
                               source badge, ETA, summaryLine untuk banner Rekam.
data/app_database.dart       → Drift schema v7 + migrasi + CRUD/watch/restoreAll.
                               (app_database.g.dart = GENERATED, jangan edit manual.)
data/prefs.dart              → PrefsState + PrefsNotifier (target/MaxHR/profil/berat/tema).
core/geo_utils.dart          → Matematika GPS murni: haversine, filterRawPoints
                               (buang akurasi>25 m & jump>80 km/h), routeDistanceM,
                               routeElevationGain/Loss (step ≥2 m), maxSpeedMs
                               (anti-noise), elevationSamples (smoothed, ≤120),
                               computeSplits (per km + ekor), simplifyRoute
                               (Douglas-Peucker), encode/decodeRoute (JSON ringkas),
                               buildGpx (GPX 1.1), movingAvgKmh, **movingTimeSec
                               (waktu gerak), fastestSplit (KM tercepat),
                               eleMinMax (min–maks)**, **cyclingLocationSettings()
                               (sampling 1 Hz ala Strava: Android interval 1 dtk
                               + distance 3 m; iOS fitness + background)**,
                               **TrackFilter (gate live bersama: first-fix ≤15 m,
                               jalan ≤25 m, Doppler <0,5 m/s dibekukan, jump
                               >80 km/h + burst <1 dtk dibuang, elevasi
                               rata-rata 5 titik)**. Semua dites (67 tes).
core/track_service.dart        → Foreground service (isolate latar): _BgEngine
                               (elapsed wall-clock, jeda manual hentikan jarak,
                               sampling 1 Hz + **TrackFilter bersama**,
                               notifikasi `● Merekam`, **backup disk
                               track_backup_v1 tiap 15 dtk/50 titik**,
                               save/load/clearTrackBackup).
core/track_recorder.dart     → Notifier rekaman (dual jalur BG + legacy):
                               locating/recording/paused/finished/error,
                               reattach via ping/pong+sync, izin berurutan
                               anti-FC (notifikasi → always → battery, try/catch
                               per izin), sampling 1 Hz + **TrackFilter bersama**,
                               **error pertahankan titik (tawarkan Simpan,
                               bukan buang)**, **restoreInterrupted()/dryRun +
                               openBatterySettings()**,
                               toActivity() (jarak+elevasi+avg otomatis).
core/coach_engine.dart       → TRIMP/CTL/ATL/TSB, freshness, plan harian, readiness
                               event, plan generator, evaluasi sesi, statistik periode.
                               (durationMinOf kini utamakan durationSec GPS.)
core/health_stats.dart       → Estimasi kalori + lifetimeTotals.
core/csv_utils.dart          → Build/parse CSV riwayat (kompat 7/8/9 kolom legacy).
core/backup.dart             → Export/import JSON v1 (activities+events+prefs;
                               activities kini bawa routeJson+durationSec).
core/premium.dart            → Pro nol-rupiah via kode donasi (cth `GOWES-PRO-2026`);
                               perks: PDF bersih, peta Gelap, lencana PRO. Dites.
core/eta_predictor.dart      → Kalkulator Anti-COT: proyeksi finis, pace dibutuhkan,
                               verdict AMAN/WASPADA/OVER, checkpoint per X km.
core/report_pdf.dart         → PDF mingguan: identitas/target/MaxHR/event,
                               ringkasan 7 hari, TSS/CTL/ATL/TSB + NP/IF/VI,
                               training load, mix sesi, zona HR, rekor, tabel
                               sesi GPS, rekomendasi 4 bagian, warning; footer
                               promo dihapus untuk PRO; simpan ke temp dir.
providers/providers.dart     → dbProvider, activities/events/planChecks streams,
                               coachAnalysisProvider (dihitung sekali per perubahan).
ui/app.dart                  → MaterialApp + tema + onboarding gate.
ui/theme/app_theme.dart      → Light/dark, spacing, warna Strava-ish.
ui/screens/home_shell.dart   → 7 tab: Beranda/Rekam/Jelajah/Coach AI/Statistik/Event/Profil
                               (Rail tablet; Bar HP: Coach, Stats. Lazy-IndexedStack
                               agar Beranda instant di HP kentang).
ui/screens/dashboard_screen → Target, search/sort/hapus massal, CSV, kartu riwayat
                               (+badge GPS), FAB ganda Rekam GPS/Manual.
                               FIX: Contoh-CSV kini Row+Expanded (bukan Wrap+Flexible
                               ilegal penyebab abu-abu di HP), share via
                               getTemporaryDirectory, picker v13 List<PlatformFile>.
ui/screens/explore_screen.dart → Jelajah ala GMaps TANPA key: kolom Dari+Ke
                               (cari Nominatim, Posisi saya, tukar, tap-peta
                               + reverse-geocode), rute sepeda OSRM bicycle
                               + fallback FOSSGIS, **navigasi in-app**
                               (follow + sisa jarak/ETA + auto-sampai),
                               Import GPX (pickGpxFile → parse → navigasi),
                               bagikan GPX rencana (shareGpx),
                               Rekam rute ini, GMaps eksternal. Tile OSM key-free.
core/gpx.dart                → parser GPX 1.1 tanpa dependency XML: trkpt/rtept/wpt,
                               deteksi nama, namespace, self-closing, validasi
                               koordinat, batas 20 MB / 100.000 titik.
core/places_api.dart           → searchPlaces (Nominatim, UA wajib), fetchBikeRoute
                               (OSRM primer + fallback FOSSGIS, profil bicycle),
                               reverseGeocode (label jalan, fallback koordinat).
ui/screens/track_screen.dart → Layar Rekam: LiveTrackMap, chip status+akurasi,
                               **banner PlannedRoute (nama/jarak/elev/ETA/sumber)**
                               + jalur rencana biru elektrik, banner error dengan
                               **Simpan Hasil** + tombol **Pulihkan rekaman
                               terputus** + **Buka Pengaturan** baterai, stats live
                               (Jarak/Waktu/Kec/Elev-gain/Max/Avg-gerak + caption
                               titik), kontrol Start/Jeda/Selesai, _SaveDialog
                               (tulis Drift), shareGpx() via temp dir.
ui/screens/session_screens.dart → Detail (**semua otomatis**: tile Jarak/Durasi total/
                               Waktu gerak/Avg/Avg-gerak/Max+KM/Elev naik+turun/
                               min–maks/kkal + banner ⚡ Terkencang + highlight
                               split tercepat + ElevProfileChart + Split/km +
                               RouteMap + GPX + tabel metrik + catatan) & Evaluasi.
ui/screens/coach_screen.dart → Format Coach AI: Sesi Berikutnya, Catatan Sesi,
                               Kenapa Sesi Ini?, Struktur Minggu + badge TSS/NP/IF/VI
                               + kondisi tubuh + warning + tombol
                               **Bagikan Laporan PDF**.
ui/screens/stats_screen.dart → Total + 3 grafik + tren + zona + rekor + streak.
ui/screens/event_screen.dart → Goal + readiness + plan + progres + ETA Anti-COT
                               + impor/preview rute GPX panitia → Jelajah.
ui/screens/eta_predictor_screen.dart → Kalkulator COT: preset Audax sekali ketuk,
                               mode **OTOMATIS (GPS live + kontrol rekam)** /
                               **MANUAL**, ringkasan tetap (tidak menggeser
                               layar), rincian di bawah isian, panduan 5 langkah.
ui/screens/profile_screen.dart → Profil, MaxHR, tema, backup/restore, hapus data.
                               FIX: picker v13 + temp dir (seperti dashboard).
ui/screens/onboarding_screen.dart → Nama+umur → MaxHR otomatis (220-umur).
ui/widgets/route_map.dart    → osmTiles() SATU-SATUNYA sumber tile TANPA key:
                               primer **Esri WorldStreetMap** + fallback HOT
                               (CARTO dibuang: minta API key + timeout dari ID;
                               OSM resmi ~25 dtk/tile, Esri ~0,6 dtk);
                               gelap = **Esri Canvas Dark Gray asli** (tanpa
                               filter, anti double-gelap); atribusi OSM+Esri;
                               **routeLine(): trail oranye + jalur rencana biru
                               elektrik, keduanya ber-outline putih (kontras peta
                               terang/gelap)**; RouteMap + LiveTrackMap + zoom +
                               MapOfflineHint. Awas: path Esri = `{z}/{y}/{x}` (Y dulu).
ui/widgets/elev_chart.dart   → NEW. ElevProfileChart ala Strava (area + min/max
                               + tooltip km/m; placeholder bila tanpa altitude).
ui/widgets/activity_form.dart → Dialog **Tambah/Edit Latihan** (jarak/durasi/kecepatan saling
                               isi; tombol **Simpan & Evaluasi**; edit TIDAK menghapus routeJson GPS).
ui/widgets/pro_paywall.dart  → Bottom-sheet **CyclingCoach Pro** (manfaat + input kode
                               donasi + **Buka Pro**; gratis inti tetap jalan).
ui/widgets/common.dart       → SectionTitle, AppTextField, AppSectionCard, AppButton,
                               showAppConfirm, showAppSnack, EmptyState, AppLoading,
                               AppError, AppStatsGrid, StatTile, ScrollTable.
ui/widgets/charts.dart / perf_chart.dart → Bar & garis performa.
ui/widgets/metric_hero.dart / zone_chip.dart → Hero target + avatar zona HR.
ui/widgets/responsive.dart   → Breakpoints + ResponsiveList/TwoColumn.
```

## Audit weirdness (diperiksa & diperbaiki)

- [x] **AndroidManifest tanpa izin lokasi** → tambah `FINE/COARSE_LOCATION` + feature GPS.
- [x] **Rekaman mati saat layar mati** → foreground service `location` + notifikasi
      permanen + `WAKE_LOCK` + `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` +
      tombol **Buka Pengaturan** + panduan Xiaomi/Oppo/Vivo. Elapsed dihitung
      di service (akurat walau UI dibekukan).
- [x] **HP mati / service dibunuh = data hilang** → backup `track_backup_v1`
      tiap 15 dtk/50 titik + `restoreInterrupted()` (paused) + banner error
      tawarkan **Simpan Hasil** (titik dipertahankan, bukan dibuang).
- [x] **Abu-abu kosong di Beranda HP** → `Flexible` di dalam `Wrap` ilegal
      (layout gagal di release) → ganti `Row+Expanded`; tambah
      `AlwaysScrollableScrollPhysics` agar pull-refresh jalan saat list pendek.
- [x] **Share gagal / crash di HP** → `Directory.systemTemp` → 
      `path_provider.getTemporaryDirectory()` di dashboard/profile/track(GPX);
      picker **v13** (`pickFiles()->List<PlatformFile>`, kosong = Batal, bukan
      null) + filter ekstensi + try/catch + snackbar.
- [x] **Force close saat "Mulai Rekam" (Android 14+)** → daftarkan service
      eksplisit `BackgroundService` + `foregroundServiceType="location"`
      (manifest-merger `tools:replace`) + kanal notifikasi `cycling_track`
      dibuat di `MainActivity.onCreate` SEBELUM startForeground + urutan izin
      anti-FC (notifikasi → always → battery, try/catch per izin).
- [x] **Tile "API KEY REQUIRED" / timeout dari Indonesia** → buang CARTO;
      primer **Esri WorldStreetMap** (Akamai CDN, tanpa key) + fallback HOT;
      gelap = Esri Canvas Dark Gray asli (PRO, tanpa filter double-gelap);
      atribusi `© OpenStreetMap contributors · Powered by Esri`.
      Path Esri = `{z}/{y}/{x}` (Y dulu, bukan `{z}/{x}/{y}`).
- [x] **Rute GPS bergerigi / jarak kurang di tikungan** → sampling
      **1 Hz** (`cyclingLocationSettings`: Android interval 1 dtk + distance
      3 m; iOS fitness + background) + **TrackFilter bersama** kedua jalur:
      first-fix ≤15 m, Doppler <0,5 m/s dibekukan (jarak tak merambat di lampu
      merah), elevasi rata-rata 5 titik (gain tak menggelembung). Dites.
- [x] **Kalkulator COT manual melulu** → mode OTOMATIS (GPS live, debounce,
      jam 5 dtk) + preset Audax sekali ketuk + panduan 5 langkah.
- [x] **Metrik tak lengkap ("di mana tercepat?")** → tambah `movingTimeSec`,
      `fastestSplit`, `eleMinMax` (dites); Detail kini: Waktu gerak, Avg gerak,
      banner ⚡ Terkencang KM X + highlight split, Elev turun + min–maks;
      Rekam live: Max + Avg gerak + caption titik.
- [x] **Info.plist tanpa kunci lokasi** → tambah `NSLocationWhenInUse`,
      `AlwaysAndWhenInUse`, `NSMotionUsage` (auto-pause).
- [x] **Edit sesi GPS menghapus rute** → `activity_form` kini pertahankan
      `routeJson`/`durationSec` saat edit.
- [x] **Durasi GPS diabaikan** → `durationMinOf` + `durationMin` utamakan
      `durationSec` (pauses ikut); TRIMP/kalori/statistik otomatis benar.
- [x] **Backup buang rute** → `backup.dart` bawa `routeJson`+`durationSec`
      (backup lama tetap terbaca via default).
- [x] **PDF tak sebut GPS** → baris "Sesi GPS n/m dengan peta rute".
- [x] **PDF mingguan kurang lengkap untuk laporan** → tambah TSS/CTL/ATL/TSB
      + freshness, NP/IF/VI, training load, mix sesi, sesi acuan, zona dominan,
      rekor, event H-, dan footer promo yang hilang saat PRO. Panduan di
      §Laporan dan dokumentasi.
- [x] **Rute rencana putus-putus susah dibedakan dari jejak** → model
      `PlannedRoute` (jarak/elevasi/durasi asli + sumber) + `routeLine()`
      kontras tinggi: jalur rencana **biru elektrik solid**, jejak **oranye**,
      keduanya ber-outline putih. Dites (4 tes).
- [x] **Lint** (`library_private_types_in_public_api`, unused import/var/param)
      → `RawGpsFix` publik, import dibersihkan, `analyze` = **No issues**.
- [x] **Detail tanpa peta** → `RouteMap` + ekspor GPX; riwayat ada badge 🗺 GPS.
- [x] **Geo edge-cases** → `decodeRoute` tak pernah throw (return `[]`);
      guard 20.000 titik; XML-escape GPX; clamp lat/lng/ele.

## Perintah

```powershell
flutter pub get
dart run build_runner build   # regenerasi Drift bila tabel berubah
flutter analyze                # harus: No issues found!
flutter test                   # 67 tes (24 inti/Coach + 21 GPS + 9 GPX + 4 PlannedRoute + 9 places/premium) harus hijau
flutter run                    # GPS: pakai HP fisik (USB debugging ON) — emulator: mock route
flutter build apk --release    # APK rilis di build/app/outputs/flutter-apk/
```

Bukti untuk lampiran laporan proyek (PowerShell):

```powershell
flutter analyze 2>&1 | Tee-Object analyze_report.txt
flutter test --reporter expanded 2>&1 | Tee-Object test_report.txt
flutter build apk --release 2>&1 | Tee-Object build_report.txt
```

GPX di emulator: Android Emulator → ⋯ → Location → Routes/Play untuk simulasi
gerak; iOS Simulator → Features → Location → City Run.

## Skema versi & kompatibilitas

- DB `schemaVersion = 7`. Downgrade tidak didukung (fresh install bila perlu).
- Backup JSON `version: 1` (field rute opsional → backup lama tetap restore).
- CSV tidak membawa rute (by design — CSV = ringkasan; rute via GPX/JSON).
- Atribusi peta: **© OpenStreetMap contributors · Powered by Esri**
  (wajib lisensi ODbL + syarat Esri). Tile Esri bebas key via Akamai CDN.
- Diverifikasi terakhir **Desember 2026**: `flutter analyze` = **No issues**,
  `flutter test` = **67/67 hijau**, DB **skema v7**.

## Catatan build

- Gradle: tambah `--enable-native-access=ALL-UNNAMED` ke `org.gradle.jvmargs`
  dan `GRADLE_OPTS` untuk menekan warning JDK 27 (`native-platform`).
- Estimasi kalori & TRIMP tanpa HR bersifat perkiraan, bukan pengukuran lab.
- Jarak GPS = Haversine per segmen tersaring; elevasi = gain/loss dengan step
  ≥2 m (noise barometer diabaikan); kecepatan avg = jarak/waktu elapsed,
  avg-gerak = jarak/waktu-bergerak (segmen ≥1 m/s); max = segmen tercepat
  ≤80 km/h (anti GPS-jump); split/tercepat otomatis per 1 km.
- Izin Android wajib: `FINE/COARSE`, `FOREGROUND_SERVICE(_LOCATION)`,
  `ACCESS_BACKGROUND_LOCATION`, `POST_NOTIFICATIONS`, `WAKE_LOCK`,
  `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. iOS: Background Modes Location
  dicentang di Xcode (lihat TODO di `track_service.dart`).
- `file_picker` v13 breaking: `pickFiles()->List<PlatformFile>` (bukan
  `FilePickerResult?`); Batal = list kosong. Jangan pakai `.platform`.
