import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:payguard/logic/pay_engine.dart';
import 'package:payguard/logic/fallback_text.dart';
import 'package:payguard/services/gemini_service.dart';
import 'package:payguard/logic/local_parser.dart';
import 'package:payguard/models/pay_models.dart';
import 'package:payguard/services/ocr_service.dart';
import 'package:payguard/logic/privacy.dart';

enum DocKind { contract, payslip }

/// 문서 해석 결과 + 어떤 경로로 해석했는지 (화면 표시용)
class ExtractResult {
  ExtractResult(this.input,
      {required this.byAi,
      this.error,
      this.masked = 0,
      this.contractText = '',
      this.payslipText = ''});
  final WorkInput input;
  final bool byAi;
  final String? error;
  final int masked; // AI로 보내기 전 지운 개인정보 개수
  final String contractText; // 마스킹된 OCR 텍스트
  final String payslipText;
}

class DiagnosisViewModel extends ChangeNotifier {
  DiagnosisViewModel(this._prefs) {
    _load();
  }

  final SharedPreferences _prefs;
  final GeminiService gemini = GeminiService();
  final OcrService _ocr = OcrService();

  final List<PayRecord> records = [];

  // ───────── 스캔 중인 문서 ─────────
  final Map<DocKind, String> photos = {};
  String stage = ''; // 진행 단계 문구 ("글자 읽는 중…")
  bool busy = false;

  void setPhoto(DocKind k, String path) {
    photos[k] = path;
    notifyListeners();
  }

  void clearPhotos() {
    photos.clear();
    notifyListeners();
  }

  void _stage(String s) {
    stage = s;
    notifyListeners();
  }

  /// 사진 → (폰) OCR → (폰) 개인정보 마스킹 → (AI) 숫자로 구조화 → 실패 시 규칙 기반 추출
  Future<ExtractResult> extract() async {
    busy = true;
    try {
      var contract = '';
      var payslip = '';
      if (photos[DocKind.contract] != null) {
        _stage('근로계약서 글자를 읽고 있어요 (폰 안에서 처리)');
        contract = await _ocr.readFile(photos[DocKind.contract]!);
      }
      if (photos[DocKind.payslip] != null) {
        _stage('급여명세서 글자를 읽고 있어요 (폰 안에서 처리)');
        payslip = await _ocr.readFile(photos[DocKind.payslip]!);
      }
      _stage('이름·주민번호·연락처를 지우는 중');
      final m = Privacy.maskDocuments(contract, payslip);
      // 사업장명은 폰에서 찾은 값만 쓴다 (AI에는 [사업장]으로 가려서 보냄)
      WorkInput local() =>
          LocalParser.parse(m.contract, m.payslip)..workplace = m.workplace;

      if (GeminiService.hasKey &&
          (m.contract.isNotEmpty || m.payslip.isNotEmpty)) {
        try {
          _stage('AI가 항목과 숫자를 해석하고 있어요');
          final w =
              await gemini.extract(contract: m.contract, payslip: m.payslip);
          w.workplace = m.workplace;
          return ExtractResult(w,
              byAi: true,
              masked: m.count,
              contractText: m.contract,
              payslipText: m.payslip);
        } catch (e) {
          return ExtractResult(local(),
              byAi: false,
              error: '$e · 기본 규칙으로 대신 읽었어요',
              masked: m.count,
              contractText: m.contract,
              payslipText: m.payslip);
        }
      }
      return ExtractResult(local(),
          byAi: false,
          error:
              GeminiService.hasKey ? '글자를 찾지 못했어요' : 'API 키가 없어 기본 규칙으로 읽었어요',
          masked: m.count,
          contractText: m.contract,
          payslipText: m.payslip);
    } catch (e) {
      return ExtractResult(WorkInput(),
          byAi: false, error: '사진을 읽지 못했어요 ($e). 직접 입력해 주세요.');
    } finally {
      busy = false;
      stage = '';
      notifyListeners();
    }
  }

  // ───────── 진단 · 기록 ─────────

  PayRecord diagnose(WorkInput w) {
    final r = PayRecord(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      createdAt: DateTime.now(),
      input: w.copy(),
      diagnosis: PayEngine.diagnose(w),
    );
    records.insert(0, r);
    _sort();
    _save();
    notifyListeners();
    makeComment(r);
    return r;
  }

  /// 명세서 진단. 같은 명세서를 다시 진단하면 기록을 새로 쌓지 않고 바꾼다.
  PayRecord diagnoseSlip(String slipId, WorkInput w) {
    final id = 'slip_$slipId';
    records.removeWhere((r) => r.id == id);
    final r = PayRecord(
        id: id,
        createdAt: DateTime.now(),
        input: w.copy(),
        diagnosis: PayEngine.diagnose(w));
    records.insert(0, r);
    _sort();
    _save();
    notifyListeners();
    makeComment(r);
    return r;
  }

  final Set<String> commentLoading = {};
  final Set<String> docsLoading = {};

  Future<void> makeComment(PayRecord r) async {
    commentLoading.add(r.id);
    notifyListeners();
    try {
      if (!GeminiService.hasKey) throw GeminiException(0, 'API 키 없음');
      r.comment = await gemini.comment(r.diagnosis);
      r.commentByAi = true;
    } catch (_) {
      r.comment = FallbackText.comment(r.diagnosis);
      r.commentByAi = false;
    }
    commentLoading.remove(r.id);
    _save();
    notifyListeners();
  }

  Future<void> makeDocuments(PayRecord r, {bool force = false}) async {
    if (!force && r.bossText != null && r.officeText != null) return;
    docsLoading.add(r.id);
    notifyListeners();
    try {
      if (!GeminiService.hasKey) throw GeminiException(0, 'API 키 없음');
      final d = await gemini.documents(r.diagnosis,
          year: r.input.year, month: r.input.month);
      if (d.boss.isEmpty || d.office.isEmpty) {
        throw const FormatException('빈 응답');
      }
      r.bossText = d.boss;
      r.officeText = d.office;
    } catch (_) {
      r.bossText = FallbackText.boss(r.diagnosis, r.input.year, r.input.month);
      r.officeText = FallbackText.office(r.diagnosis, r.input);
    }
    docsLoading.remove(r.id);
    _save();
    notifyListeners();
  }

  void delete(PayRecord r) {
    records.remove(r);
    _save();
    notifyListeners();
  }

  int get totalMissed => records.fold(0, (s, r) => s + r.diagnosis.totalMissed);

  void _sort() {
    int key(PayRecord r) => (r.input.year ?? 0) * 100 + (r.input.month ?? 0);
    records.sort((a, b) {
      final k = key(b).compareTo(key(a));
      return k != 0 ? k : b.createdAt.compareTo(a.createdAt);
    });
  }

  // ───────── 시연용 샘플 ─────────

  /// assets/samples 의 예시 계약서·명세서 사진을 폰 임시 폴더로 복사해 실제 사진처럼 쓴다
  Future<void> loadSamplePhotos() async {
    final dir = await getTemporaryDirectory();
    for (final e in {
      DocKind.contract: 'sample_contract.png',
      DocKind.payslip: 'sample_payslip.png'
    }.entries) {
      final data = await rootBundle.load('assets/samples/${e.value}');
      final f = File('${dir.path}/${e.value}');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      photos[e.key] = f.path;
    }
    notifyListeners();
  }

  /// 홈 타임라인 시연용 지난 기록 3건
  void addDemoHistory() {
    final samples = [
      WorkInput(
          workplace: '카페B (예시)',
          year: 2026,
          month: 9,
          hourlyWage: 10320,
          weeklyHours: 20,
          weeklyDays: 4,
          monthlyHours: 84,
          holidayWeeks: 4,
          paidBase: 866880,
          paidHoliday: 165120,
          paidTotal: 1032000,
          pension: 49020,
          health: 37100,
          ltc: 4870,
          employment: 9280,
          netPay: 931730),
      WorkInput(
          workplace: '레스토랑C (예시)',
          year: 2026,
          month: 8,
          hourlyWage: 10320,
          weeklyHours: 16,
          weeklyDays: 2,
          monthlyHours: 64,
          holidayWeeks: 4,
          paidBase: 660480,
          paidTotal: 660480,
          employment: 5940),
      WorkInput(
          workplace: '카페B (예시)',
          year: 2026,
          month: 7,
          hourlyWage: 10320,
          weeklyHours: 20,
          weeklyDays: 4,
          monthlyHours: 80,
          holidayWeeks: 4,
          paidBase: 825600,
          paidHoliday: 165120,
          paidTotal: 990720,
          pension: 47050,
          health: 35610,
          ltc: 4670,
          employment: 8910),
    ];
    for (final w in samples) {
      final d = PayEngine.diagnose(w);
      records.add(PayRecord(
        id: 'demo${w.month}',
        createdAt: DateTime(w.year!, w.month! + 1, 10),
        input: w,
        diagnosis: d,
        comment: FallbackText.comment(d),
      ));
    }
    _sort();
    _save();
    notifyListeners();
  }

  void clearAll() {
    records.clear();
    _save();
    notifyListeners();
  }

  // ───────── 저장 ─────────

  void _load() {
    try {
      final raw = _prefs.getString('records');
      if (raw != null) {
        records.addAll((jsonDecode(raw) as List).map(
            (e) => PayRecord.fromJson((e as Map).cast<String, dynamic>())));
      }
    } catch (_) {
      records.clear();
    }
  }

  void _save() => _prefs.setString(
      'records', jsonEncode(records.map((r) => r.toJson()).toList()));

  @override
  void dispose() {
    _ocr.dispose();
    super.dispose();
  }
}
