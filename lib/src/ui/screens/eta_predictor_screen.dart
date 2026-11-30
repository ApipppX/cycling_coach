import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../core/eta_predictor.dart';
import '../../core/track_recorder.dart';
import 'track_screen.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../theme/app_theme.dart';

/// Mode input posisi: otomatis dari GPS atau manual/simulasi.
enum EtaMode { auto, manual }

/// Preset event ala aplikasi Audax/brevet (referensi: Audax timer apps,
/// Ride with GPS, Garmin Edge): sekali ketuk → target + COT + checkpoint
/// terisi sekaligus. COT mengikuti standar brevet umum.
const _etaPresets = [
  (label: 'Fun 50K', km: 50.0, cotH: 4.0, step: 10.0),
  (label: 'Audax 100K', km: 100.0, cotH: 8.0, step: 10.0),
  (label: 'Audax 200K', km: 200.0, cotH: 13.5, step: 20.0),
  (label: 'Audax 300K', km: 300.0, cotH: 20.0, step: 25.0),
  (label: 'Audax 400K', km: 400.0, cotH: 27.0, step: 25.0),
  (label: 'Audax 600K', km: 600.0, cotH: 40.0, step: 50.0),
];

/// Kalkulator ETA Anti-COT — MODE OTOMATIS (default).
///
/// Referensi UX: Strava Live Segments (pace real-time tanpa ketik),
/// Garmin Edge (ETA + "butuh pace X" update live), aplikasi timer Audax
/// (preset jarak + COT sekali ketuk, jam start = flag-off).
///
/// - Mode OTOMATIS: KM + speed + waktu tempuh diambil dari GPS yang sedang
///   merekam ([trackRecorderProvider]); hasil dihitung ulang sendiri
///   (debounce) tanpa tekan tombol. Tombol HITUNG jadi refresh manual.
/// - Mode MANUAL: seperti dulu — untuk simulasi sebelum gowes.
/// Mengetik manual tidak pernah mengutak-atik field lain.
class EtaPredictorScreen extends ConsumerStatefulWidget {
  final EventGoal? event;
  const EtaPredictorScreen({super.key, this.event});

  @override
  ConsumerState<EtaPredictorScreen> createState() => _EtaState();
}

class _EtaState extends ConsumerState<EtaPredictorScreen> {
  late TextEditingController targetC;
  late TextEditingController cotC; // total jam, mis. 8 / 6.5
  late TextEditingController kmC;
  late TextEditingController elapsedC; // menit tempuh
  late TextEditingController speedC; // avg speed km/h
  late TextEditingController stepC; // checkpoint tiap X km
  TimeOfDay start = TimeOfDay.now();
  Timer? _live;
  bool get liveOn => _live != null;
  final _scroll = ScrollController();

  /// Penanda bagian rincian hasil — dipakai tombol "Rincian" agar layar
  /// tidak melompat sendiri saat data auto-refresh.
  final _detailsKey = GlobalKey();

  /// Mode otomatis (GPS) vs manual. Default otomatis agar "serba auto".
  EtaMode _mode = EtaMode.auto;

  /// Debounce hitung-ulang otomatis (hindari kedip saat ketik/GPS update).
  Timer? _autoDeb;

  /// Detak jam untuk refresh elapsed live (5 dtk) saat mode auto.
  Timer? _clock;

  /// Tanda tangan data GPS terakhir — cegah loop hitung ulang.
  String _lastAutoSig = '';

  /// Jam start asli dari GPS (lengkap dengan tanggal) agar COT tetap benar
  /// walau event melewati tengah malam. Null = pakai jam start manual.
  DateTime? _gpsStartedAt;

  /// Tanda tangan startedAt terakhir — sinkron jam start sekali per sesi.
  String _lastStartSig = '';

  /// Guard penulisan field turunan dari [_syncDerivedFields] (listener
  /// menulis balik → jangan langsung trigger derivation lagi).
  bool _writingDerived = false;

  EtaPrediction? _result;
  DateTime? _resultStart;
  String? _derivedNote;
  String? _error;

  /// Jumlah field posisi yang sudah terisi (0–3) — untuk progress "isi 2 dari 3".
  int get filledCount {
    var n = 0;
    if (_num(kmC) > 0) n++;
    if (_num(speedC) > 0) n++;
    if (_num(elapsedC) > 0) n++;
    return n;
  }

  bool get canHitung => filledCount >= 2;

  @override
  void initState() {
    super.initState();
    targetC = TextEditingController(
      text: (widget.event?.targetDistanceKm ?? 100).toStringAsFixed(0),
    );
    cotC = TextEditingController(text: '8');
    kmC = TextEditingController();
    elapsedC = TextEditingController();
    speedC = TextEditingController();
    stepC = TextEditingController(text: '10');
    // Refresh indikator "x dari 3" saat mengetik +picu hitung-otomatis.
    // Debounce di dalam _scheduleAuto sehingga ketikan setengah jadi
    // tidak bikin hasil kedip-kedip.
    kmC.addListener(_onManualChanged);
    speedC.addListener(_onManualChanged);
    elapsedC.addListener(_onManualChanged);
    targetC.addListener(_scheduleAuto);
    cotC.addListener(_scheduleAuto);
    stepC.addListener(_scheduleAuto);
    _clock = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _mode != EtaMode.auto) return;
      final t = ref.read(trackRecorderProvider);
      if (t.status == TrackStatus.recording || t.status == TrackStatus.paused) {
        _hitung(auto: true);
      }
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onManualChanged() {
    _refresh();
    if (!_writingDerived) _scheduleAuto();
  }

  /// Isi field turunan dari pasangan yang sudah terisi (mode manual).
  /// KM jadi acuan; pace & waktu saling mengisi:
  /// - ubah pace → waktu = jarak / pace × 60
  /// - ubah jarak → waktu = jarak / pace × 60
  /// - ubah waktu → pace = jarak / waktu × 60
  /// Tanpa ini, perubahan speed/jarak tidak pernah memperbarui waktu tempuh.
  void _syncDerivedFields() {
    if (_mode != EtaMode.manual || _writingDerived) return;
    final k = _num(kmC);
    final s = _num(speedC);
    final e = _num(elapsedC);
    if (k > 0 && s > 0) {
      final t = k / (s / 60.0);
      _writingDerived = true;
      elapsedC.text = t > 0 ? t.toStringAsFixed(0) : '';
      _writingDerived = false;
    } else if (k > 0 && e > 0) {
      final sp = k / (e / 60.0);
      _writingDerived = true;
      speedC.text = sp > 0 ? sp.toStringAsFixed(1) : '';
      _writingDerived = false;
    } else if (s > 0 && e > 0) {
      final d = s * (e / 60.0);
      _writingDerived = true;
      kmC.text = d > 0 ? d.toStringAsFixed(1) : '';
      _writingDerived = false;
    }
  }

  /// Minta hitung-ulang otomatis 600 ms setelah perubahan terakhir.
  /// Berlaku di kedua mode (ketikan manual ikut terhitung sendiri);
  /// GPS punya pemicu sendiri via [_maybeAuto] + [_clock].
  void _scheduleAuto() {
    if (!mounted) return;
    _autoDeb?.cancel();
    _autoDeb = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      _hitung(auto: true);
      // Mode manual: setelah hitung, isi field turunan dari pasangan yang
      // terisi — ubah pace/jarak → waktu ikut, ubah waktu → pace ikut.
      if (_mode == EtaMode.manual) _syncDerivedFields();
    });
  }

  /// Dipanggil tiap GPS update: hitung ulang bila data berubah.
  ///
  /// Penting: TIDAK pernah menggulir layar. Refresh otomatis hanya
  /// memperbarui angka di ringkasan tetap atas + rincian di bawah isian,
  /// jadi posisi baca/ketik user tidak tergeser.
  void _maybeAuto(TrackState t) {
    if (_mode != EtaMode.auto) return;
    // Jam start mengikuti GPS saat mulai / restart rekaman. Sekali per
    // sesi agar pilihan manual user tidak ditimpa terus-menerus.
    final startSig = t.startedAt?.millisecondsSinceEpoch.toString() ?? '';
    if (startSig.isEmpty) {
      // Sesi dibuang / belum pernah rekam: jangan pakai jam start GPS lama.
      if (_lastStartSig.isNotEmpty) {
        _lastStartSig = '';
        if (_gpsStartedAt != null) {
          setState(() {
            _gpsStartedAt = null;
            start = TimeOfDay.now();
          });
          _scheduleAuto();
        }
      }
    } else if (startSig != _lastStartSig) {
      _lastStartSig = startSig;
      _syncStartFromGps(t);
    }
    // GPS sudah punya data: timer manual tidak relevan dan tidak boleh
    // menulis field di belakang layar.
    if ((t.distanceM > 0 || t.elapsedSec > 0) && _live != null) {
      _live!.cancel();
      _live = null;
    }
    final sig =
        '${t.distanceM.toStringAsFixed(1)}|${t.elapsedSec}|${t.avgSpeedMs.toStringAsFixed(2)}|${t.status.name}';
    if (sig == _lastAutoSig) return;
    _lastAutoSig = sig;
    _scheduleAuto();
  }

  /// Waktu COT berjalan dari jam start (termasuk berhenti/jeda), bukan
  /// hanya waktu bergerak. Untuk rekaman yang sudah berakhir (selesai /
  /// service GPS mati), pakai waktu event GPS terakhir agar tidak terus
  /// bertambah setelah rekaman berhenti.
  double _eventElapsedMin(TrackState t) {
    final s = t.startedAt;
    if (s != null) {
      final ended =
          t.status == TrackStatus.finished || t.status == TrackStatus.error;
      final endMs = ended && t.lastEventMs > 0
          ? t.lastEventMs
          : DateTime.now().millisecondsSinceEpoch;
      final sec = (endMs - s.millisecondsSinceEpoch) ~/ 1000;
      if (sec > 0) return sec / 60.0;
    }
    return t.elapsedSec / 60.0;
  }

  /// Nilai efektif: GPS bila mode auto + ada rekaman, else field manual.
  /// Mengembalikan null bila data kurang dari 2 dari 3.
  ({double km, double speedKmh, double elapsedMin, bool fromGps})?
  _effectiveTriple(TrackState t) {
    if (_mode == EtaMode.auto) {
      final gps =
          t.status == TrackStatus.recording ||
          t.status == TrackStatus.paused ||
          t.status == TrackStatus.finished ||
          // Service GPS mati di tengah jalan: data yang sudah terekam
          // tetap dipakai agar ETA terakhir tidak hilang.
          t.status == TrackStatus.error;
      if (gps && (t.distanceM > 0 || t.elapsedSec > 0)) {
        final km = t.distanceKm;
        final elapsedMin = _eventElapsedMin(t);
        final speed = elapsedMin > 0 ? km / (elapsedMin / 60.0) : t.currentKmh;
        final r = resolveTriple(
          km: km,
          speedKmh: speed,
          elapsedMin: elapsedMin,
        );
        if (r != null) {
          return (
            km: r.km,
            speedKmh: r.speedKmh,
            elapsedMin: r.elapsedMin,
            fromGps: true,
          );
        }
      }
      // Auto tapi GPS belum jalan → pakai elapsed dari jam start bila ada,
      // digabung field manual yang terisi (simulasi pra-start).
    }
    final r = resolveTriple(
      km: _num(kmC),
      speedKmh: _num(speedC),
      elapsedMin: _num(elapsedC),
    );
    if (r == null) return null;
    return (
      km: r.km,
      speedKmh: r.speedKmh,
      elapsedMin: r.elapsedMin,
      fromGps: false,
    );
  }

  void _applyPreset(double km, double cotH, double step) {
    targetC.text = km.toStringAsFixed(0);
    cotC.text = cotH.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
    stepC.text = step.toStringAsFixed(0);
    _scheduleAuto();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Preset ${km.toStringAsFixed(0)}K • COT ${cotC.text} jam • tiap ${step.toStringAsFixed(0)} km',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Sinkron jam start dari GPS yang sedang merekam (flag-off otomatis).
  /// Menyimpan tanggal lengkap agar event lewat tengah malam tetap benar.
  void _syncStartFromGps(TrackState t) {
    final s = t.startedAt;
    if (s == null) return;
    if (_gpsStartedAt == s) return;
    setState(() {
      _gpsStartedAt = s;
      start = TimeOfDay(hour: s.hour, minute: s.minute);
    });
    _scheduleAuto();
  }

  @override
  void dispose() {
    _live?.cancel();
    _autoDeb?.cancel();
    _clock?.cancel();
    _scroll.dispose();
    targetC.dispose();
    cotC.dispose();
    kmC.dispose();
    elapsedC.dispose();
    speedC.dispose();
    stepC.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  DateTime get _startDateTime {
    final gps = _gpsStartedAt;
    if (_mode == EtaMode.auto && gps != null) return gps;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, start.hour, start.minute);
  }

  String get _startLabel {
    final t = _startDateTime;
    final now = DateTime.now();
    final sameDay =
        t.year == now.year && t.month == now.month && t.day == now.day;
    final clock =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return sameDay ? clock : '${t.day}/${t.month} $clock';
  }

  void _fail(String msg) {
    setState(() {
      _error = msg;
      _result = null;
      _derivedNote = null;
    });
    _scrollToDetails();
  }

  /// Bersihkan hasil basi saat data belum valid (tanpa error merah).
  void _clearAutoResult() {
    if (!mounted) return;
    if (_result == null && _derivedNote == null) return;
    setState(() {
      _result = null;
      _derivedNote = null;
    });
  }

  void _hitung({bool auto = false}) {
    // Hanya aksi eksplisit user yang boleh menutup keyboard / menggulir.
    // Auto-refresh tidak pernah menggeser layar.
    if (!auto) FocusScope.of(context).unfocus();
    final target = _num(targetC);
    final cotH = _num(cotC);
    if (target <= 0 || target > 1000) {
      if (auto) {
        _clearAutoResult();
        return;
      }
      _fail('Isi target jarak dulu (1–1000 km).');
      return;
    }
    if (cotH <= 0 || cotH > 72) {
      if (auto) {
        _clearAutoResult();
        return;
      }
      _fail('Isi COT total dulu (jam, maks 72).');
      return;
    }
    final track = ref.read(trackRecorderProvider);
    final eff = _effectiveTriple(track);
    if (eff == null) {
      if (auto) {
        // Belum cukup data → bersihkan hasil basi, tanpa error merah.
        _clearAutoResult();
        return;
      }
      _fail(
        'Isi minimal 2 dari 3: KM posisi, avg speed, waktu tempuh — atau mulai Rekam GPS.',
      );
      return;
    }
    final r = (km: eff.km, speedKmh: eff.speedKmh, elapsedMin: eff.elapsedMin);
    if (r.speedKmh > 60) {
      if (auto) return;
      _fail(
        'Pace ${r.speedKmh.toStringAsFixed(1)} km/h tidak wajar (maks 60).',
      );
      return;
    }
    // Posisi melewati target bukan error: predictEta akan menampilkan FINIS.
    // Tulis balik nilai turunan ke field manual SEKALI (bukan tiap GPS tick
    // agar tidak beradu dengan ketikan user).
    String? note;
    if (eff.fromGps) {
      note =
          'Otomatis dari GPS • ${r.km.toStringAsFixed(1)} km • ${r.speedKmh.toStringAsFixed(1)} km/h • ${formatDuration(r.elapsedMin)} sejak start (termasuk jeda).';
    } else {
      final missingKm = _num(kmC) <= 0;
      final missingElapsed = _num(elapsedC) <= 0;
      final missingSpeed = _num(speedC) <= 0;
      // Isi field yang kosong hanya saat user menekan HITUNG — auto-refresh
      // tidak boleh menulis ke kolom yang sedang dipakai.
      if (!auto) {
        if (missingKm) {
          kmC.text = r.km.toStringAsFixed(1);
        } else if (missingElapsed) {
          elapsedC.text = r.elapsedMin.toStringAsFixed(0);
        } else if (missingSpeed) {
          speedC.text = r.speedKmh.toStringAsFixed(1);
        }
      }
      if (missingElapsed) {
        note = 'Waktu tempuh otomatis dari jarak & pace.';
      } else if (missingSpeed) {
        note = 'Pace otomatis dari jarak & waktu.';
      } else if (missingKm) {
        note = 'Jarak otomatis dari pace & waktu.';
      }
    }
    if (r.km >= target) {
      note =
          'Target ${target.toStringAsFixed(0)} km tercapai — finis!${eff.fromGps ? ' Data final dari GPS.' : ''}';
    }
    final step = _num(stepC);
    final p = predictEta(
      targetKm: target,
      currentKm: r.km,
      elapsedMin: r.elapsedMin,
      cotMin: cotH * 60,
      checkpointEveryKm: step > 0 ? step : 10,
    );
    setState(() {
      _error = null;
      _result = p;
      _resultStart = _startDateTime;
      _derivedNote = note;
    });
    if (!auto) _scrollToDetails();
  }

  /// Isi waktu tempuh dari jam start. [notify] false saat timer live agar
  /// snackbar tidak muncul berulang tiap 30 detik.
  void _fillElapsedFromStart({bool notify = true}) {
    elapsedC.text =
        '${DateTime.now().difference(_startDateTime).inMinutes.clamp(0, 1 << 20)}';
    if (notify) {
      showAppSnack(
        context,
        'Waktu tempuh diisi dari jam start: ${elapsedC.text} mnt',
      );
    }
  }

  void _toggleLive() {
    if (_live != null) {
      _live!.cancel();
      _live = null;
    } else {
      _fillElapsedFromStart();
      _live = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        _fillElapsedFromStart(notify: false);
      });
    }
    setState(() {});
  }

  void _startNow() {
    setState(() {
      _gpsStartedAt = null;
      start = TimeOfDay.now();
    });
    _fillElapsedFromStart();
    _scheduleAuto();
  }

  void _reset() {
    _live?.cancel();
    _live = null;
    kmC.clear();
    elapsedC.clear();
    speedC.clear();
    final t = ref.read(trackRecorderProvider);
    final gpsLive =
        t.status == TrackStatus.recording ||
        t.status == TrackStatus.paused ||
        t.status == TrackStatus.locating;
    setState(() {
      if (!gpsLive) _gpsStartedAt = null;
      start = TimeOfDay.now();
      _result = null;
      _derivedNote = null;
      _error = null;
    });
  }

  /// Salin data GPS ke field manual — untuk simulasi "bagaimana kalau".
  void _copyGpsToManual({bool notify = true}) {
    final t = ref.read(trackRecorderProvider);
    if (t.distanceM <= 0 && t.elapsedSec <= 0) {
      if (notify) {
        showAppSnack(
          context,
          'Belum ada data GPS untuk disalin.',
          isError: true,
        );
      }
      return;
    }
    final elapsedMin = _eventElapsedMin(t);
    final km = t.distanceKm;
    final speed = elapsedMin > 0 ? km / (elapsedMin / 60.0) : t.currentKmh;
    _writingDerived = true;
    kmC.text = km.toStringAsFixed(1);
    elapsedC.text = elapsedMin.toStringAsFixed(0);
    speedC.text = speed.toStringAsFixed(1);
    _writingDerived = false;
    _scheduleAuto();
    if (notify) {
      showAppSnack(context, 'Data GPS disalin ke simulasi manual.');
    }
  }

  void _setMode(EtaMode m) {
    if (m == _mode) return;
    setState(() {
      _mode = m;
      _error = null;
      _lastAutoSig = '';
    });
    final t = ref.read(trackRecorderProvider);
    if (m == EtaMode.manual) {
      // Bawa data rekaman ke simulasi agar user tidak mulai dari nol.
      final hasGps = t.distanceM > 0 || t.elapsedSec > 0;
      final empty = _num(kmC) <= 0 && _num(speedC) <= 0 && _num(elapsedC) <= 0;
      if (hasGps && empty) {
        _copyGpsToManual(notify: false);
        showAppSnack(
          context,
          'Data GPS disalin — ubah angkanya untuk simulasi.',
        );
      }
      _hitung(auto: true);
    } else {
      _syncStartFromGps(t);
      _hitung(auto: true);
    }
  }

  void _bump(TextEditingController c, double delta, {int fraction = 0}) {
    final v = (_num(c) + delta).clamp(0, 1e6).toDouble();
    c.text = v.toStringAsFixed(fraction);
    _scheduleAuto();
  }

  /// Gulir ke rincian hasil HANYA saat user memintanya (tombol Rincian /
  /// HITUNG). Auto-refresh tidak pernah memanggil ini.
  void _scrollToDetails() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _detailsKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          alignment: 0.05,
        );
        return;
      }
      // ListView membangun anak secara lazy: bila rincian masih jauh di
      // bawah, konteksnya belum ada. Gulir ke bawah sebagai fallback agar
      // tombol Rincian tetap berfungsi.
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickStart() async {
    final t = await showTimePicker(context: context, initialTime: start);
    if (t != null) {
      setState(() {
        _gpsStartedAt = null;
        start = t;
      });
      _scheduleAuto();
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(trackRecorderProvider);
    ref.listen(trackRecorderProvider, (_, next) => _maybeAuto(next));
    // Sinkron awal: bila GPS sudah merekam saat layar dibuka, langsung hitung.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeAuto(track);
    });
    final p = _result;
    final scheme = Theme.of(context).colorScheme;
    final color = p == null
        ? scheme.primary
        : switch (p.verdict) {
            EtaVerdict.aman => context.success,
            EtaVerdict.waspada => context.warning,
            EtaVerdict.overCot => context.danger,
            EtaVerdict.finished => context.success,
            EtaVerdict.belumJalan => scheme.primary,
          };
    final startUsed = _resultStart ?? _startDateTime;
    final finishClock = (p != null && p.hasPace)
        ? formatClock(
            startUsed.add(Duration(minutes: p.projectedTotalMin.round())),
          )
        : '-';
    final gpsLive =
        track.status == TrackStatus.recording ||
        track.status == TrackStatus.paused;
    final gpsHasData =
        (gpsLive ||
            track.status == TrackStatus.finished ||
            track.status == TrackStatus.error) &&
        (track.distanceM > 0 || track.elapsedSec > 0);
    final gpsReady = gpsLive && gpsHasData;
    final autoDataReady = _mode == EtaMode.auto && gpsHasData;
    final effReady = autoDataReady || canHitung;
    final paceNow = p != null && p.currentAvgKmh > 0
        ? '${p.currentAvgKmh.toStringAsFixed(1)} km/h'
        : '-';
    final paceNeed =
        p != null && p.requiredAvgKmh.isFinite && p.requiredAvgKmh > 0
        ? '${p.requiredAvgKmh.toStringAsFixed(1)} km/h'
        : '-';
    final remainingKm = p != null
        ? '${p.remainingKm.toStringAsFixed(1)} km'
        : '-';
    final remainingTime = p == null
        ? '-'
        : p.remainingMinVsCot >= 0
        ? formatDuration(p.remainingMinVsCot)
        : 'habis';
    final bufferText = p != null && p.bufferMin.isFinite
        ? formatDuration(p.bufferMin.abs())
        : '-';
    final bufferShort = p != null && p.bufferMin.isFinite && p.bufferMin < 0;
    final cotClock = p == null
        ? '-'
        : formatClock(startUsed.add(Duration(minutes: p.cotMin.round())));
    final badgeText = _mode == EtaMode.auto
        ? (gpsHasData ? (gpsReady ? 'GPS' : 'FINAL') : '$filledCount/3')
        : '$filledCount/3';

    void openTrack() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TrackScreen()),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('ETA Anti-COT'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'Cara pakai',
            onPressed: _showGuide,
          ),
        ],
      ),
      // Tombol sticky: di mode auto jadi refresh manual (hasil sudah
      // update sendiri). Selalu aktif bila data cukup.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: FilledButton.icon(
            icon: Icon(
              _mode == EtaMode.auto
                  ? Icons.refresh_outlined
                  : Icons.calculate_outlined,
              size: 20,
            ),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _mode == EtaMode.auto
                        ? (gpsHasData ? 'SEGARKAN ETA' : 'HITUNG DARI ISIAN')
                        : 'HITUNG PREDIKSI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.buttonHeightLarge),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
            ),
            onPressed: effReady ? () => _hitung() : null,
          ),
        ),
      ),
      body: Column(
        children: [
          // Ringkasan tetap: satu-satunya bagian yang berubah saat auto-refresh.
          // Tingginya stabil, jadi layar tidak pernah "melompat".
          _EtaSummaryBar(
            prediction: p,
            color: color,
            finishClock: finishClock,
            paceNeed: paceNeed,
            buffer: bufferText,
            bufferShort: bufferShort,
            recording: track.status == TrackStatus.recording,
            paused: track.status == TrackStatus.paused,
            finished: track.status == TrackStatus.finished,
            error: track.status == TrackStatus.error,
            autoMode: _mode == EtaMode.auto,
            gpsReady: gpsHasData,
            onDetails: _scrollToDetails,
          ),
          Expanded(
            child: ResponsiveList(
              controller: _scroll,
              children: [
                if (widget.event != null) _EventHeader(event: widget.event!),
                // ---------- MODE: OTOMATIS vs MANUAL ----------
                _ModeSwitch(mode: _mode, onChanged: _setMode),
                const SizedBox(height: AppSpacing.sm + 2),
                // ---------- INPUT 1: RENCANA ----------
                AppSectionCard(
                  step: '1',
                  title: 'Rencana gowes',
                  subtitle: 'Pilih preset atau isi target & COT dari panitia',
                  child: Column(
                    children: [
                      // Preset Audax sekali ketuk (referensi aplikasi brevet).
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final pr in _etaPresets)
                            FilterChip(
                              label: Text(
                                pr.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              selected:
                                  _num(targetC) == pr.km &&
                                  _num(cotC) == pr.cotH,
                              onSelected: (_) =>
                                  _applyPreset(pr.km, pr.cotH, pr.step),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      ResponsiveTwoColumn(
                        breakpoint: 360,
                        first: AppTextField(
                          controller: targetC,
                          label: 'Target jarak',
                          hint: 'cth 100',
                          icon: Icons.flag_outlined,
                          suffix: 'km',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.next,
                        ),
                        second: AppTextField(
                          controller: cotC,
                          label: 'COT total',
                          hint: 'cth 8',
                          icon: Icons.timer_outlined,
                          suffix: 'jam',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.next,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      AppTextField(
                        controller: stepC,
                        label: 'Pengingat tiap',
                        hint: 'cth 10',
                        icon: Icons.location_on_outlined,
                        suffix: 'km',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      _StartTile(
                        time: _startLabel,
                        fromGps: _mode == EtaMode.auto && _gpsStartedAt != null,
                        onPick: _pickStart,
                        onNow: _startNow,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm + 2),
                // ---------- INPUT 2: POSISI ----------
                // Mode auto: kartu GPS live (ala Strava/Garmin) + kontrol rekam
                // langsung. Mode manual: field ketik untuk simulasi.
                if (_mode == EtaMode.auto)
                  AppSectionCard(
                    step: '2',
                    title: 'Posisi otomatis (GPS)',
                    subtitle: switch (track.status) {
                      TrackStatus.finished => 'Rekaman selesai — hasil final',
                      TrackStatus.error =>
                        gpsHasData
                            ? 'Rekaman terhenti — data aman, simpan lewat Peta'
                            : 'Rekaman terhenti — coba rekam lagi',
                      TrackStatus.recording || TrackStatus.paused =>
                        gpsHasData
                            ? 'Terhubung — hasil update sendiri'
                            : 'Menunggu titik GPS pertama…',
                      TrackStatus.locating => 'Mencari sinyal GPS…',
                      _ => 'Mulai rekam agar terisi sendiri',
                    },
                    trailing: _FilledBadge(
                      text: gpsHasData
                          ? (gpsReady ? 'GPS' : 'FINAL')
                          : '$filledCount/3',
                      done: gpsHasData || canHitung,
                      tooltip: gpsHasData
                          ? 'Data dari GPS yang merekam'
                          : 'Jumlah field posisi yang terisi',
                    ),
                    child: Column(
                      children: [
                        _LiveGpsCard(
                          track: track,
                          gpsReady: gpsHasData,
                          startFromGps: _gpsStartedAt != null,
                          onOpenTrack: openTrack,
                          onSyncStart: () => _syncStartFromGps(track),
                          onStart: () {
                            ref.read(trackRecorderProvider.notifier).start();
                          },
                          onPause: () {
                            ref.read(trackRecorderProvider.notifier).pause();
                          },
                          onResume: () {
                            ref.read(trackRecorderProvider.notifier).resume();
                          },
                        ),
                        if (!gpsHasData) ...[
                          const SizedBox(height: AppSpacing.sm + 2),
                          Text(
                            'Belum merekam — atau isi manual di bawah, hasil tetap dihitung otomatis.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _StepperField(
                            controller: kmC,
                            label: 'Saya di KM berapa?',
                            hint: 'cth 45',
                            icon: Icons.route_outlined,
                            suffix: 'km',
                            minusTooltip: 'Kurangi 1 km',
                            plusTooltip: 'Tambah 1 km',
                            onMinus: () => _bump(kmC, -1, fraction: 1),
                            onPlus: () => _bump(kmC, 1, fraction: 1),
                            extra: FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(56, 48),
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => _bump(kmC, 5, fraction: 1),
                              child: const Text(
                                '+5',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm + 2),
                          _StepperField(
                            controller: speedC,
                            label: 'Rata-rata speed',
                            hint: 'cth 22.5',
                            icon: Icons.speed_outlined,
                            suffix: 'km/h',
                            minusTooltip: 'Kurangi 1 km/h',
                            plusTooltip: 'Tambah 1 km/h',
                            onMinus: () => _bump(speedC, -1, fraction: 1),
                            onPlus: () => _bump(speedC, 1, fraction: 1),
                          ),
                          const SizedBox(height: AppSpacing.sm + 2),
                          _StepperField(
                            controller: elapsedC,
                            label: 'Waktu tempuh',
                            hint: 'cth 120',
                            icon: Icons.schedule_outlined,
                            suffix: 'mnt',
                            minusTooltip: 'Kurangi 5 menit',
                            plusTooltip: 'Tambah 5 menit',
                            onMinus: () => _bump(elapsedC, -5),
                            onPlus: () => _bump(elapsedC, 5),
                          ),
                        ],
                        if (!gpsHasData) ...[
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              FilledButton.tonalIcon(
                                icon: const Icon(
                                  Icons.history_outlined,
                                  size: 18,
                                ),
                                label: const Text('Dari jam start'),
                                onPressed: _fillElapsedFromStart,
                              ),
                              FilledButton.tonalIcon(
                                icon: Icon(
                                  liveOn
                                      ? Icons.pause_circle_outline
                                      : Icons.play_circle_outline,
                                  size: 18,
                                ),
                                label: Text(liveOn ? 'Live ON' : 'Ikuti jam'),
                                onPressed: _toggleLive,
                              ),
                              OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.restart_alt_outlined,
                                  size: 18,
                                ),
                                label: const Text('Reset'),
                                onPressed: _reset,
                              ),
                            ],
                          ),
                          if (liveOn)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      'Timer live jalan — waktu tempuh diperbarui tiap 30 dtk.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  )
                else
                  AppSectionCard(
                    step: '2',
                    title: 'Posisi saat ini',
                    subtitle:
                        'Simulasi manual — isi 2 dari 3, otomatis terhitung',
                    trailing: _FilledBadge(
                      text: '$filledCount/3',
                      done: canHitung,
                      tooltip: 'Jumlah field posisi yang terisi',
                    ),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: LinearProgressIndicator(
                            value: filledCount / 3,
                            minHeight: 6,
                            backgroundColor: scheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            canHitung
                                ? 'Siap — hasil terhitung otomatis di bawah.'
                                : 'Isi ${2 - filledCount} lagi: KM, pace, atau waktu tempuh.',
                            style: TextStyle(
                              fontSize: 12,
                              color: canHitung
                                  ? context.success
                                  : scheme.onSurfaceVariant,
                              fontWeight: canHitung
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _StepperField(
                          controller: kmC,
                          label: 'Saya di KM berapa?',
                          hint: 'cth 45',
                          icon: Icons.route_outlined,
                          suffix: 'km',
                          minusTooltip: 'Kurangi 1 km',
                          plusTooltip: 'Tambah 1 km',
                          onMinus: () => _bump(kmC, -1, fraction: 1),
                          onPlus: () => _bump(kmC, 1, fraction: 1),
                          extra: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(56, 48),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () => _bump(kmC, 5, fraction: 1),
                            child: const Text(
                              '+5',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm + 2),
                        _StepperField(
                          controller: speedC,
                          label: 'Rata-rata speed',
                          hint: 'cth 22.5',
                          icon: Icons.speed_outlined,
                          suffix: 'km/h',
                          minusTooltip: 'Kurangi 1 km/h',
                          plusTooltip: 'Tambah 1 km/h',
                          onMinus: () => _bump(speedC, -1, fraction: 1),
                          onPlus: () => _bump(speedC, 1, fraction: 1),
                        ),
                        const SizedBox(height: AppSpacing.sm + 2),
                        _StepperField(
                          controller: elapsedC,
                          label: 'Waktu tempuh',
                          hint: 'cth 120',
                          icon: Icons.schedule_outlined,
                          suffix: 'mnt',
                          minusTooltip: 'Kurangi 5 menit',
                          plusTooltip: 'Tambah 5 menit',
                          onMinus: () => _bump(elapsedC, -5),
                          onPlus: () => _bump(elapsedC, 5),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Isi minimal 2 — nilai yang kosong dihitung dari dua lainnya.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(
                                Icons.history_outlined,
                                size: 18,
                              ),
                              label: const Text('Dari jam start'),
                              onPressed: _fillElapsedFromStart,
                            ),
                            FilledButton.tonalIcon(
                              icon: Icon(
                                liveOn
                                    ? Icons.pause_circle_outline
                                    : Icons.play_circle_outline,
                                size: 18,
                              ),
                              label: Text(liveOn ? 'Live ON' : 'Timer live'),
                              onPressed: _toggleLive,
                            ),
                            if (gpsHasData)
                              FilledButton.tonalIcon(
                                icon: const Icon(Icons.gps_fixed, size: 18),
                                label: const Text('Ambil dari GPS'),
                                onPressed: () => _copyGpsToManual(),
                              ),
                            OutlinedButton.icon(
                              icon: const Icon(
                                Icons.restart_alt_outlined,
                                size: 18,
                              ),
                              label: const Text('Reset'),
                              onPressed: _reset,
                            ),
                          ],
                        ),
                        if (liveOn)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.sm),
                            child: Row(
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Timer live jalan — waktu tempuh diperbarui tiap 30 dtk.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm + 2),
                // ---------- HASIL ----------
                // Diletakkan SETELAH isian agar perubahan tinggi kartu hasil
                // tidak menggeser field yang sedang diketik. Ringkasan di atas
                // tetap terlihat tanpa perlu scroll.
                Column(
                  key: _detailsKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      _ErrorCard(
                        message: _error!,
                        onClose: () => setState(() => _error = null),
                      )
                    else if (p == null)
                      _EmptyHint(
                        liveOn: liveOn,
                        auto: _mode == EtaMode.auto,
                        gpsReady: gpsHasData,
                      )
                    else ...[
                      const SectionTitle('Rincian ETA'),
                      _CotProgressCard(
                        p: p,
                        color: color,
                        finishClock: finishClock,
                        cotClock: cotClock,
                        startLabel: _startLabel,
                        derivedNote: _derivedNote,
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      _EtaStatsGrid(
                        paceNow: paceNow,
                        paceNeed: paceNeed,
                        remainingKm: remainingKm,
                        remainingTime: remainingTime,
                        remainingTimeAlert: p.remainingMinVsCot < 0,
                        buffer: bufferText,
                        bufferShort: bufferShort,
                        cotClock: cotClock,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const SectionTitle('Checkpoint (tiba sebelum COT)'),
                      if (p.checkpoints.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Text(
                              p.verdict == EtaVerdict.finished
                                  ? 'Semua checkpoint terlewati — finis!'
                                  : 'Tidak ada checkpoint tersisa.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        )
                      else
                        ScrollTable(
                          headers: const ['KM', 'Harus tiba', 'Status'],
                          flexes: const [2, 3, 2],
                          aligns: const [0, 2, 1],
                          rows: [
                            for (final c in p.checkpoints)
                              [
                                Text(
                                  'KM ${c.km.toStringAsFixed(0)}',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  c.etaMinFromStart.isFinite
                                      ? formatClock(
                                          startUsed.add(
                                            Duration(
                                              minutes: c.etaMinFromStart
                                                  .round(),
                                            ),
                                          ),
                                        )
                                      : '-',
                                ),
                                _CheckpointBadge(ok: c.reachableOnPace),
                              ],
                          ],
                        ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm - 2),
                    Expanded(
                      child: Text(
                        'Tips: ringkasan di atas selalu terlihat. Jaga pace sedikit di atas "Butuh sisa" sejak awal agar punya cadangan untuk tanjakan & pit-stop.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Panduan penggunaan Anti-COT untuk hari-H event.
  void _showGuide() {
    const steps = [
      (
        '1. Pilih preset / event',
        'Ketuk chip Audax (100K/200K/…) atau buka dari tab Event agar target + COT terisi otomatis. Jam start ikut flag-off.',
      ),
      (
        '2. Rekam langsung dari sini',
        'Tekan Mulai Rekam di kartu GPS — boleh tetap di layar ini. Jeda/Lanjut juga tersedia tanpa pindah layar.',
      ),
      (
        '3. Baca ringkasan atas',
        'Ringkasan tetap di atas selalu menampilkan verdict, jam finis, pace yang dibutuhkan, dan cadangan waktu. Angka update sendiri tanpa menggeser layar.',
      ),
      (
        '4. Ikuti checkpoint',
        'Rincian di bawah isian menunjukkan jam berapa kamu HARUS tiba di tiap KM. Badge hijau = pace cukup, merah = perlu ngebut sedikit.',
      ),
      (
        '5. Mode manual = simulasi',
        'Pindah ke MANUAL untuk simulasi: isi 2 dari 3 (KM/speed/waktu), hasil terhitung otomatis. Tombol Ambil dari GPS menyalin data rekaman.',
      ),
      (
        'Aturan praktis',
        'Jaga pace sedikit DI ATAS "Butuh sisa" sejak awal — tanjakan, angin, dan pit-stop selalu memakan cadangan waktumu.',
      ),
    ];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cara pakai Anti-COT',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in steps)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          s.$1,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(s.$2),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Mengerti'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ringkasan tetap di atas layar.
///
/// Kenapa terpisah dari daftar isian: auto-refresh GPS / ketikan manual
/// hanya memperbarui angka di sini, sedangkan tinggi bar selalu sama
/// (judul 1 baris + 3 sel + progress 4px). Hasilnya layar tidak pernah
/// melompat atau menggulir sendiri saat ETA dihitung ulang.
class _EtaSummaryBar extends StatelessWidget {
  final EtaPrediction? prediction;
  final Color color;
  final String finishClock;
  final String paceNeed;
  final String buffer;
  final bool bufferShort;
  final bool recording;
  final bool paused;
  final bool finished;
  final bool error;
  final bool autoMode;
  final bool gpsReady;
  final VoidCallback onDetails;

  const _EtaSummaryBar({
    required this.prediction,
    required this.color,
    required this.finishClock,
    required this.paceNeed,
    required this.buffer,
    required this.bufferShort,
    required this.recording,
    required this.paused,
    required this.finished,
    required this.error,
    required this.autoMode,
    required this.gpsReady,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = prediction;
    final icon = switch (p?.verdict) {
      EtaVerdict.aman => Icons.check_circle_rounded,
      EtaVerdict.finished => Icons.emoji_events_outlined,
      EtaVerdict.waspada => Icons.warning_amber_rounded,
      EtaVerdict.overCot => Icons.dangerous_outlined,
      EtaVerdict.belumJalan => Icons.info_outline,
      null => Icons.speed_outlined,
    };
    final title = p == null
        ? (gpsReady ? 'Menunggu hasil ETA…' : 'ETA belum dihitung')
        : etaVerdictLabel(p.verdict);
    final progress = p != null && p.cotMin > 0 && p.projectedTotalMin.isFinite
        ? (p.projectedTotalMin / p.cotMin).clamp(0.0, 1.0)
        : 0.0;
    final (pill, pillColor) = recording
        ? ('● MEREKAM', context.danger)
        : paused
        ? ('⏸ JEDA', context.warning)
        : finished
        ? ('✓ SELESAI', context.success)
        : error
        ? ('! TERHENTI', context.danger)
        : gpsReady
        ? ('GPS', scheme.primary)
        : autoMode
        ? ('OTOMATIS', scheme.primary)
        : ('MANUAL', scheme.onSurfaceVariant);

    Widget cell(String label, String value, {Color? accent}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          // Tinggi dikunci agar nilai yang lebih panjang (mis. "22.5 km/h")
          // tidak mengecilkan baris dan menggeser daftar di bawahnya.
          SizedBox(
            height: 18,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Widget divider() => Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );

    return Material(
      color: color.withValues(alpha: 0.10),
      child: InkWell(
        onTap: onDetails,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 20, color: color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: pillColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: pillColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          pill,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: pillColor,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.expand_more,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      cell('FINIS', finishClock),
                      divider(),
                      cell('BUTUH PACE', paceNeed, accent: context.warning),
                      divider(),
                      cell(
                        bufferShort ? 'KURANG' : 'CADANGAN',
                        buffer,
                        accent: bufferShort ? context.danger : context.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: scheme.outlineVariant.withValues(alpha: 0.35),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu error ringkas untuk isian yang belum valid.
class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onClose;
  const _ErrorCard({required this.message, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.danger.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: context.danger, size: 22),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Belum bisa dihitung',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(message, style: TextStyle(color: context.danger)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Tutup',
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

/// Saklar mode OTOMATIS (GPS) vs MANUAL — ala Strava/Garmin yang
/// default-nya live tanpa ketik, manual hanya untuk simulasi.
class _ModeSwitch extends StatelessWidget {
  final EtaMode mode;
  final ValueChanged<EtaMode> onChanged;
  const _ModeSwitch({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        children: [
          Expanded(
            child: _modeBtn(
              context,
              selected: mode == EtaMode.auto,
              icon: Icons.autorenew_outlined,
              label: 'OTOMATIS',
              sub: 'dari GPS',
              onTap: () => onChanged(EtaMode.auto),
            ),
          ),
          Expanded(
            child: _modeBtn(
              context,
              selected: mode == EtaMode.manual,
              icon: Icons.edit_outlined,
              label: 'MANUAL',
              sub: 'simulasi',
              onTap: () => onChanged(EtaMode.manual),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeBtn(
    BuildContext context, {
    required bool selected,
    required IconData icon,
    required String label,
    required String sub,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: selected ? scheme.onPrimary : scheme.onSurface,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 11,
                    color: selected
                        ? scheme.onPrimary.withValues(alpha: 0.85)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu GPS live (ala Garmin Edge): status koneksi + 3 angka + kontrol
/// rekam langsung. Tidak ada ketikan — semua dari [trackRecorderProvider].
class _LiveGpsCard extends StatelessWidget {
  final TrackState track;
  final bool gpsReady;
  final bool startFromGps;
  final VoidCallback onOpenTrack;
  final VoidCallback onSyncStart;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  const _LiveGpsCard({
    required this.track,
    required this.gpsReady,
    required this.startFromGps,
    required this.onOpenTrack,
    required this.onSyncStart,
    required this.onStart,
    required this.onPause,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recording = track.status == TrackStatus.recording;
    final paused = track.status == TrackStatus.paused;
    final locating = track.status == TrackStatus.locating;
    final finished = track.status == TrackStatus.finished;
    final error = track.status == TrackStatus.error;
    final stale =
        recording &&
        track.lastEventMs > 0 &&
        DateTime.now().millisecondsSinceEpoch - track.lastEventMs > 30000;
    final statusText = recording
        ? '● MEREKAM'
        : paused
        ? '⏸ JEDA'
        : locating
        ? '… MENCARI GPS'
        : finished
        ? '✓ SELESAI'
        : error
        ? '! GPS ERROR'
        : '○ BELUM REKAM';
    final statusColor = recording
        ? context.danger
        : paused
        ? context.warning
        : locating
        ? scheme.primary
        : finished
        ? context.success
        : error
        ? context.danger
        : scheme.onSurfaceVariant;
    final statusIcon = recording
        ? Icons.gps_fixed
        : paused
        ? Icons.pause_circle_outline
        : locating
        ? Icons.radar
        : finished
        ? Icons.check_circle_outline
        : error
        ? Icons.error_outline
        : Icons.gps_not_fixed;
    final km = track.distanceKm.toStringAsFixed(1);
    final spd = track.elapsedSec > 0
        ? (track.distanceM / track.elapsedSec * 3.6).toStringAsFixed(1)
        : '0.0';
    final mm = track.elapsedSec ~/ 60;
    final hh = mm ~/ 60;
    final elapsed = hh > 0 ? '${hh}j ${mm % 60}m' : '${mm}m';
    final hasSavedData = track.points.length >= 2;

    Widget primary;
    if (recording) {
      primary = FilledButton.tonalIcon(
        icon: const Icon(Icons.pause_rounded, size: 18),
        label: const Text('Jeda'),
        onPressed: onPause,
      );
    } else if (paused) {
      primary = FilledButton.icon(
        icon: const Icon(Icons.play_arrow_rounded, size: 18),
        label: const Text('Lanjut'),
        onPressed: onResume,
      );
    } else if (locating) {
      primary = FilledButton.tonalIcon(
        icon: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: const Text('Mencari GPS…'),
        onPressed: null,
      );
    } else if (finished || (error && hasSavedData)) {
      primary = FilledButton.tonalIcon(
        icon: const Icon(Icons.save_outlined, size: 18),
        label: const Text('Simpan Rekaman'),
        onPressed: onOpenTrack,
      );
    } else {
      primary = FilledButton.icon(
        icon: const Icon(Icons.fiber_manual_record, size: 18),
        label: Text(error ? 'Rekam Lagi' : 'Mulai Rekam'),
        onPressed: onStart,
      );
    }

    final showSecondary = !locating && !finished && !(error && hasSavedData);
    final secondary = showSecondary
        ? OutlinedButton.icon(
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Peta'),
            onPressed: onOpenTrack,
          )
        : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(statusIcon, size: 18, color: statusColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: statusColor,
                  ),
                ),
              ),
              if (track.accuracyM > 0)
                Text(
                  '±${track.accuracyM.toStringAsFixed(0)} m',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          if (error && track.message.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                track.message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: context.danger),
              ),
            ),
          ],
          if (stale) ...[
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Sinyal GPS macet >30 dtk — cek GPS / izin lokasi.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: _liveNum(context, km, 'KM')),
              Expanded(child: _liveNum(context, spd, 'KM/H')),
              Expanded(child: _liveNum(context, elapsed, 'WAKTU')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: primary),
              if (secondary != null) ...[
                const SizedBox(width: AppSpacing.sm),
                secondary,
              ],
              if (gpsReady && !finished && !startFromGps) ...[
                const SizedBox(width: AppSpacing.sm),
                IconButton.filledTonal(
                  icon: const Icon(Icons.sync_outlined, size: 18),
                  tooltip: 'Samakan jam start dengan GPS',
                  onPressed: onSyncStart,
                ),
              ],
            ],
          ),
          if (recording || paused)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'COT berjalan dari jam start — termasuk saat berhenti.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _liveNum(BuildContext context, String v, String l) => Column(
    children: [
      SizedBox(
        height: 26,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            v,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      Text(
        l,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ],
  );
}

/// Header event: ikon flag dalam lingkaran aksen + nama + meta.
class _EventHeader extends StatelessWidget {
  final EventGoal event;
  const _EventHeader({required this.event});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm + 2),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm + 2),
              ),
              child: Icon(
                Icons.flag_outlined,
                color: scheme.onPrimaryContainer,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Target ${event.targetDistanceKm.toStringAsFixed(0)} km • ${event.eventDate}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Petunjuk awal sebelum ada hasil — lebih jelas dari sekadar teks tengah.
class _EmptyHint extends StatelessWidget {
  final bool liveOn;
  final bool auto;
  final bool gpsReady;
  const _EmptyHint({
    required this.liveOn,
    this.auto = false,
    this.gpsReady = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = auto
        ? (gpsReady
              ? 'Menghitung otomatis…'
              : 'Mulai rekam — ETA jalan sendiri')
        : 'Isi 2 dari 3 — hasil otomatis';
    final body = auto
        ? (gpsReady
              ? 'Data GPS masuk. Ringkasan di atas dan rincian di bawah muncul sendiri.'
              : '1. Pilih preset • 2. Tekan Mulai Rekam di kartu GPS • 3. Ringkasan di atas update sendiri.')
        : 'Isi KM, pace, atau waktu tempuh. Nilai yang kosong dihitung otomatis. Rincian muncul di bawah isian.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm + 1),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.directions_bike_outlined,
                size: 20,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(body, style: Theme.of(context).textTheme.bodyMedium),
                  if (liveOn)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        'Timer live aktif — waktu tempuh ikut berjalan.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu progres COT + proyeksi finis. Ringkas, diletakkan di bawah isian
/// agar perubahan tinggi tidak menggeser field yang sedang dipakai.
class _CotProgressCard extends StatelessWidget {
  final EtaPrediction p;
  final Color color;
  final String finishClock;
  final String cotClock;
  final String startLabel;
  final String? derivedNote;
  const _CotProgressCard({
    required this.p,
    required this.color,
    required this.finishClock,
    required this.cotClock,
    required this.startLabel,
    required this.derivedNote,
  });

  @override
  Widget build(BuildContext context) {
    final progress = p.cotMin > 0 && p.projectedTotalMin.isFinite
        ? (p.projectedTotalMin / p.cotMin).clamp(0.0, 1.0)
        : 0.0;
    final percent = (progress * 100).toStringAsFixed(0);
    return Card(
      color: color.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.flag_outlined, size: 18, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    p.verdict == EtaVerdict.finished
                        ? 'Finis pada $finishClock'
                        : 'Proyeksi finis $finishClock',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                Text(
                  '$percent% COT',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: 0.4),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Start $startLabel • COT $cotClock',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (derivedNote != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  derivedNote!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Badge kecil "2/3" — sukses bila syarat terpenuhi.

/// Baris stepper: tombol − 48dp, field tengah, tombol + 48dp, opsional ekstra.
class _StepperField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final String suffix;
  final String minusTooltip;
  final String plusTooltip;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final Widget? extra;
  const _StepperField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.suffix,
    required this.minusTooltip,
    required this.plusTooltip,
    required this.onMinus,
    required this.onPlus,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    Widget stepBtn({
      required IconData icon,
      required String tooltip,
      required VoidCallback onTap,
    }) {
      return SizedBox(
        width: AppSizes.touchComfort,
        height: AppSizes.inputHeight,
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onTap,
          child: Tooltip(message: tooltip, child: Icon(icon, size: 20)),
        ),
      );
    }

    return Row(
      children: [
        stepBtn(icon: Icons.remove, tooltip: minusTooltip, onTap: onMinus),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: AppTextField(
            controller: controller,
            label: label,
            hint: hint,
            icon: icon,
            suffix: suffix,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        stepBtn(icon: Icons.add, tooltip: plusTooltip, onTap: onPlus),
        if (extra != null) ...[
          const SizedBox(width: AppSpacing.sm),
          SizedBox(height: AppSizes.touchComfort, child: extra!),
        ],
      ],
    );
  }
}

/// Tile jam start: jam besar + tombol Ubah & Sekarang.
class _StartTile extends StatelessWidget {
  final String time;
  final bool fromGps;
  final VoidCallback onPick;
  final VoidCallback onNow;
  const _StartTile({
    required this.time,
    this.fromGps = false,
    required this.onPick,
    required this.onNow,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm - 2,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            child: Icon(
              Icons.schedule_outlined,
              color: scheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    fromGps ? 'Jam start • GPS' : 'Jam start',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (fromGps) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.gps_fixed, size: 14, color: scheme.primary),
                ],
              ],
            ),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                time,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          TextButton(onPressed: onPick, child: const Text('Ubah')),
          IconButton(
            icon: const Icon(Icons.my_location_outlined, size: 20),
            tooltip: 'Set ke jam sekarang',
            onPressed: onNow,
          ),
        ],
      ),
    );
  }
}

/// Badge kecil "2/3" — sukses bila syarat terpenuhi.
class _FilledBadge extends StatelessWidget {
  final String text;
  final bool done;
  final String tooltip;
  const _FilledBadge({
    required this.text,
    required this.done,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? context.success
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: bg.withValues(alpha: 0.45)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: bg,
          ),
        ),
      ),
    );
  }
}

/// Badge status checkpoint: OK sukses / KEJAR bahaya — selalu sama lebar.
class _CheckpointBadge extends StatelessWidget {
  final bool ok;
  const _CheckpointBadge({required this.ok});

  @override
  Widget build(BuildContext context) {
    final bg = ok ? context.success : context.danger;
    return Container(
      width: 86,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: bg.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.warning_amber_outlined,
            size: 14,
            color: bg,
          ),
          const SizedBox(width: 4),
          Text(
            ok ? 'OK' : 'KEJAR',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: bg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Grid hasil ETA: 3 baris × 2 kolom TETAP, bukan GridView.
///
/// Kenapa tidak pakai GridView.count: childAspectRatio memaksa tinggi
/// tetap sehingga teks panjang ("1j 30m", "25.0 km/h") kepotong/ellipsis
/// tidak rata di HP sempit. Dengan Row + Expanded tiap baris, tinggi
/// mengikuti konten dan kedua sel selalu sejajar.
class _EtaStatsGrid extends StatelessWidget {
  final String paceNow;
  final String paceNeed;
  final String remainingKm;
  final String remainingTime;
  final bool remainingTimeAlert;
  final String buffer;
  final bool bufferShort;
  final String cotClock;

  const _EtaStatsGrid({
    required this.paceNow,
    required this.paceNeed,
    required this.remainingKm,
    required this.remainingTime,
    required this.remainingTimeAlert,
    required this.buffer,
    required this.bufferShort,
    required this.cotClock,
  });

  @override
  Widget build(BuildContext context) {
    Widget row(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: b),
        ],
      ),
    );
    return Column(
      children: [
        row(
          _EtaStat(
            icon: Icons.speed_outlined,
            label: 'Pace kini',
            value: paceNow,
          ),
          _EtaStat(
            icon: Icons.track_changes_outlined,
            label: 'Butuh sisa',
            value: paceNeed,
            accent: context.warning,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        row(
          _EtaStat(
            icon: Icons.route_outlined,
            label: 'Sisa jarak',
            value: remainingKm,
          ),
          _EtaStat(
            icon: Icons.timer_outlined,
            label: 'Sisa waktu COT',
            value: remainingTime,
            accent: remainingTimeAlert ? context.danger : null,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        row(
          _EtaStat(
            icon: Icons.savings_outlined,
            label: bufferShort ? 'Kurang waktu' : 'Cadangan',
            value: buffer,
            accent: bufferShort ? context.danger : context.success,
          ),
          _EtaStat(
            icon: Icons.flag_outlined,
            label: 'COT (jam)',
            value: cotClock,
          ),
        ),
      ],
    );
  }
}

/// Satu sel ETA: ikon + label kecil di atas, angka besar 1 baris di bawah.
/// Value dibungkus FittedBox scaleDown agar selalu muat tanpa ellipsis
/// berantakan — teks mengecil, bukan kepotong.
class _EtaStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? accent;

  const _EtaStat({
    required this.icon,
    required this.label,
    required this.value,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = accent ?? scheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: ink),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
