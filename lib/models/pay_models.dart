/// 계약서·명세서에서 뽑은 근로조건과 지급 내역.
/// 모든 값은 선택 사항이고, 모르면 null로 둔다.
class WorkInput {
  WorkInput({
    this.workplace,
    this.year,
    this.month,
    this.hourlyWage,
    this.weeklyHours,
    this.weeklyDays,
    this.monthlyHours,
    this.holidayWeeks,
    this.paidBase,
    this.paidHoliday,
    this.paidTotal,
    this.pension,
    this.health,
    this.ltc,
    this.employment,
    this.incomeTax,
    this.localTax,
    this.bizTax,
    this.netPay,
    this.paidExtra,
    this.expectedExtra,
    this.received,
  });

  String? workplace; // 사업장명 (폰에만 저장, AI로 보내지 않음)
  int? year;
  int? month;
  int? hourlyWage; // 계약서 시급
  double? weeklyHours; // 1주 소정근로시간
  int? weeklyDays; // 1주 근무일수
  double? monthlyHours; // 이번 달 실제 근로시간
  double? holidayWeeks; // 주휴수당이 발생한 주 수 (개근한 주)
  int? paidBase; // 기본급(시급×시간) 지급액
  int? paidHoliday; // 주휴수당 지급액 (명세서에 항목이 없으면 null)
  int? paidTotal; // 지급 총액
  int? pension; // 국민연금 공제
  int? health; // 건강보험 공제
  int? ltc; // 장기요양보험 공제
  int? employment; // 고용보험 공제
  int? incomeTax; // 소득세
  int? localTax; // 지방소득세
  int? bizTax; // 3.3% 사업소득세(지방세 포함) 공제
  int? netPay; // 실수령액
  int? paidExtra; // 연장·야간 가산 지급액
  int? expectedExtra; // 출퇴근 기록으로 계산한 연장·야간 가산
  int? received; // 실제 입금액

  /// 진단에 쓸 근로시간: 실제 근로시간이 없으면 주 소정근로시간 × 주 수
  double? get hours {
    if (monthlyHours != null) return monthlyHours;
    if (weeklyHours != null && holidayWeeks != null) {
      return weeklyHours! * holidayWeeks!;
    }
    return null;
  }

  /// 공제 전 총액: 지급 총액이 없으면 기본급 + 주휴수당
  int? get gross =>
      paidTotal ??
      (paidBase == null
          ? null
          : paidBase! + (paidHoliday ?? 0) + (paidExtra ?? 0));

  Map<String, dynamic> toJson() => {
        'workplace': workplace,
        'year': year,
        'month': month,
        'hourlyWage': hourlyWage,
        'weeklyHours': weeklyHours,
        'weeklyDays': weeklyDays,
        'monthlyHours': monthlyHours,
        'holidayWeeks': holidayWeeks,
        'paidBase': paidBase,
        'paidHoliday': paidHoliday,
        'paidTotal': paidTotal,
        'pension': pension,
        'health': health,
        'ltc': ltc,
        'employment': employment,
        'incomeTax': incomeTax,
        'localTax': localTax,
        'bizTax': bizTax,
        'netPay': netPay,
        'paidExtra': paidExtra,
        'expectedExtra': expectedExtra,
        'received': received,
      };

  /// AI가 준 JSON이나 저장된 기록을 읽는다. 숫자가 문자열("10,320원")로 와도 처리한다.
  static WorkInput fromJson(Map<String, dynamic> j) => WorkInput(
        workplace: j['workplace'] as String?,
        year: toInt(j['year']),
        month: toInt(j['month']),
        hourlyWage: toInt(j['hourlyWage']),
        weeklyHours: toDouble(j['weeklyHours']),
        weeklyDays: toInt(j['weeklyDays']),
        monthlyHours: toDouble(j['monthlyHours']),
        holidayWeeks: toDouble(j['holidayWeeks']),
        paidBase: toInt(j['paidBase']),
        paidHoliday: toInt(j['paidHoliday']),
        paidTotal: toInt(j['paidTotal']),
        pension: toInt(j['pension']),
        health: toInt(j['health']),
        ltc: toInt(j['ltc']),
        employment: toInt(j['employment']),
        incomeTax: toInt(j['incomeTax']),
        localTax: toInt(j['localTax']),
        bizTax: toInt(j['bizTax']),
        netPay: toInt(j['netPay']),
        paidExtra: toInt(j['paidExtra']),
        expectedExtra: toInt(j['expectedExtra']),
        received: toInt(j['received']),
      );

  WorkInput copy() => WorkInput.fromJson(toJson());

  /// 계약서 값(a)을 기본으로, 명세서 값(b)이 있으면 덮어쓴다.
  static WorkInput merge(WorkInput a, WorkInput b) {
    final m = a.toJson();
    b.toJson().forEach((k, v) {
      if (v != null) m[k] = v;
    });
    return WorkInput.fromJson(m);
  }
}

double? toDouble(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(RegExp(r'[^0-9.\-]'), '');
  if (s.isEmpty) return null;
  return double.tryParse(s);
}

int? toInt(Object? v) => toDouble(v)?.round();

enum Verdict { ok, caution, violation, unknown }

/// 진단 항목 하나 (최저임금 / 주휴수당 / 4대보험·세금)
class CheckItem {
  CheckItem({
    required this.key,
    required this.title,
    required this.verdict,
    required this.headline,
    required this.lines,
    this.missed = 0,
    this.law = '',
  });

  final String key;
  final String title;
  final Verdict verdict;
  final String headline; // 한 줄 결론
  final List<String> lines; // 계산 근거
  final int missed; // 놓친 금액 (원)
  final String law; // 관련 법 조항

  Map<String, dynamic> toJson() => {
        'key': key,
        'title': title,
        'verdict': verdict.name,
        'headline': headline,
        'lines': lines,
        'missed': missed,
        'law': law,
      };

  static CheckItem fromJson(Map<String, dynamic> j) => CheckItem(
        key: j['key'] as String,
        title: j['title'] as String,
        verdict: Verdict.values.firstWhere((v) => v.name == j['verdict'],
            orElse: () => Verdict.unknown),
        headline: j['headline'] as String? ?? '',
        lines: ((j['lines'] as List?) ?? const []).cast<String>(),
        missed: toInt(j['missed']) ?? 0,
        law: j['law'] as String? ?? '',
      );
}

class Diagnosis {
  Diagnosis(
      {required this.items,
      required this.score,
      required this.minWage,
      required this.year});

  final List<CheckItem> items;
  final int score; // 0~100 안전 점수
  final int minWage;
  final int year;

  int get totalMissed => items.fold(0, (s, i) => s + i.missed);
  int get violations =>
      items.where((i) => i.verdict == Verdict.violation).length;
  int get cautions => items.where((i) => i.verdict == Verdict.caution).length;
  bool get safe => violations == 0 && cautions == 0;

  Map<String, dynamic> toJson() => {
        'items': items.map((i) => i.toJson()).toList(),
        'score': score,
        'minWage': minWage,
        'year': year,
      };

  static Diagnosis fromJson(Map<String, dynamic> j) => Diagnosis(
        items: ((j['items'] as List?) ?? const [])
            .map((e) => CheckItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        score: toInt(j['score']) ?? 0,
        minWage: toInt(j['minWage']) ?? 0,
        year: toInt(j['year']) ?? 0,
      );
}

/// 홈 타임라인에 쌓이는 진단 기록 한 건
class PayRecord {
  PayRecord({
    required this.id,
    required this.createdAt,
    required this.input,
    required this.diagnosis,
    this.comment,
    this.commentByAi = false,
    this.bossText,
    this.officeText,
  });

  final String id;
  final DateTime createdAt;
  final WorkInput input;
  final Diagnosis diagnosis;
  String? comment; // AI 진단 코멘트
  bool commentByAi;
  String? bossText; // 사장님 대화용 문구
  String? officeText; // 노동청 상담용 요약

  String get title {
    final ym = (input.year != null && input.month != null)
        ? '${input.year}년 ${input.month}월'
        : '날짜 미상';
    final place = (input.workplace == null || input.workplace!.trim().isEmpty)
        ? '알바'
        : input.workplace!.trim();
    return '$ym · $place';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'input': input.toJson(),
        'diagnosis': diagnosis.toJson(),
        'comment': comment,
        'commentByAi': commentByAi,
        'bossText': bossText,
        'officeText': officeText,
      };

  static PayRecord fromJson(Map<String, dynamic> j) => PayRecord(
        id: j['id'] as String,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
        input: WorkInput.fromJson((j['input'] as Map).cast<String, dynamic>()),
        diagnosis:
            Diagnosis.fromJson((j['diagnosis'] as Map).cast<String, dynamic>()),
        comment: j['comment'] as String?,
        commentByAi: j['commentByAi'] as bool? ?? false,
        bossText: j['bossText'] as String?,
        officeText: j['officeText'] as String?,
      );
}

String won(num v) => v
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String hoursText(double h) =>
    h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);
