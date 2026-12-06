import 'dart:math' as math;

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/models/labor_rules.dart';

/// 근로조건 → 3대 법정 기준 진단.
/// 계산은 AI가 아니라 이 코드가 한다. (AI는 문서를 숫자로 바꾸고 문장을 쓰는 역할)
class PayEngine {
  static Diagnosis diagnose(WorkInput w, {DateTime? now}) {
    final year = w.year ?? (now ?? DateTime.now()).year;
    final r = LaborRules.of(year);
    final items = [
      _minWage(w, r),
      _holiday(w, r),
      _insurance(w, r),
      if ((w.expectedExtra ?? 0) > 0) _extra(w),
      if (w.received != null && w.netPay != null) _received(w),
    ];
    var score = 100;
    for (final i in items) {
      if (i.verdict == Verdict.violation) score -= 22;
      if (i.verdict == Verdict.caution) score -= 8;
      if (i.verdict == Verdict.unknown) score -= 3;
    }
    return Diagnosis(
        items: items,
        score: score.clamp(0, 100).toInt(),
        minWage: r.minWage,
        year: r.year);
  }

  // ───────── 1. 최저임금 ─────────
  static CheckItem _minWage(WorkInput w, LaborRules r) {
    const law = '최저임금법 제6조';
    final hours = w.hours;
    final lines = <String>['${r.year}년 최저임금: 시간당 ${won(r.minWage)}원'];

    // 실제로 지급된 시간당 금액 (기본급 ÷ 근로시간)
    double? paidHourly;
    if (w.paidBase != null && hours != null && hours > 0) {
      paidHourly = w.paidBase! / hours;
      lines.add(
          '실제 지급: ${won(w.paidBase!)}원 ÷ ${hoursText(hours)}시간 = 시간당 ${won(paidHourly)}원');
    }
    if (w.hourlyWage != null) lines.insert(1, '계약서 시급: ${won(w.hourlyWage!)}원');

    if (w.hourlyWage == null && paidHourly == null) {
      return CheckItem(
        key: 'minwage',
        title: '최저임금',
        verdict: Verdict.unknown,
        headline: '시급이나 기본급·근로시간을 찾지 못했어요',
        lines: lines,
        law: law,
      );
    }

    // 계약 시급 자체가 최저임금 미만
    if (w.hourlyWage != null && w.hourlyWage! < r.minWage) {
      final h = hours;
      final missed = h == null ? 0 : ((r.minWage - w.hourlyWage!) * h).round();
      if (h != null) {
        lines.add(
            '차액: (${won(r.minWage)} - ${won(w.hourlyWage!)})원 × ${hoursText(h)}시간 = ${won(missed)}원');
      }
      return CheckItem(
        key: 'minwage',
        title: '최저임금',
        verdict: Verdict.violation,
        headline: '계약 시급이 최저임금보다 ${won(r.minWage - w.hourlyWage!)}원 적어요',
        lines: lines,
        missed: missed,
        law: law,
      );
    }

    // 계약은 지켰는데 실제 지급액이 최저임금 기준보다 적음 (1원 단위 반올림 오차는 허용)
    if (paidHourly != null && hours != null && paidHourly < r.minWage - 1) {
      final missed = (r.minWage * hours - w.paidBase!).round();
      lines.add(
          '최저임금 기준 금액: ${won(r.minWage)}원 × ${hoursText(hours)}시간 = ${won(r.minWage * hours)}원');
      lines.add('부족액: ${won(missed)}원');
      return CheckItem(
        key: 'minwage',
        title: '최저임금',
        verdict: Verdict.violation,
        headline: '실제로 받은 시급이 최저임금보다 적어요',
        lines: lines,
        missed: missed,
        law: law,
      );
    }

    // 최저임금은 넘지만 계약한 시급보다 적게 받음
    if (w.hourlyWage != null &&
        paidHourly != null &&
        paidHourly < w.hourlyWage! - 1) {
      final promised = w.hourlyWage! * hours!;
      final missed = (promised - w.paidBase!).round();
      lines.add(
          '계약 기준 금액: ${won(w.hourlyWage!)}원 × ${hoursText(hours)}시간 = ${won(promised)}원');
      lines.add('부족액: ${won(missed)}원');
      return CheckItem(
        key: 'minwage',
        title: '약속한 시급',
        verdict: Verdict.violation,
        headline: '계약한 시급보다 적게 받았어요',
        lines: lines,
        missed: missed,
        law: '근로기준법 제43조',
      );
    }

    return CheckItem(
      key: 'minwage',
      title: '최저임금',
      verdict: Verdict.ok,
      headline: '법정 기준을 지키고 있어요',
      lines: lines,
      law: law,
    );
  }

  // ───────── 2. 주휴수당 ─────────
  static CheckItem _holiday(WorkInput w, LaborRules r) {
    const law = '근로기준법 제55조, 제18조 제3항';
    final lines = <String>['기준: 1주 소정근로시간 15시간 이상 + 그 주 소정근로일 개근 시 지급'];

    if (w.weeklyHours == null) {
      return CheckItem(
        key: 'holiday',
        title: '주휴수당',
        verdict: Verdict.unknown,
        headline: '1주 근무시간을 찾지 못했어요',
        lines: lines,
        law: law,
      );
    }
    lines.add('내 1주 소정근로시간: ${hoursText(w.weeklyHours!)}시간');

    if (w.weeklyHours! < LaborRules.holidayMinWeeklyHours) {
      return CheckItem(
        key: 'holiday',
        title: '주휴수당',
        verdict: Verdict.ok,
        headline: '주 15시간 미만이라 지급 대상이 아니에요',
        lines: lines,
        law: law,
      );
    }

    // 주휴 시간 = 1주 소정근로시간 ÷ 40 × 8 (최대 8시간)
    final dayHours = math.min(w.weeklyHours!, 40) / 40 * 8;
    final hourly =
        math.max(w.hourlyWage ?? r.minWage, r.minWage); // 최저임금 이상으로 계산
    final weeks = w.holidayWeeks ?? _defaultWeeks(w);
    final entitled = (hourly * dayHours * weeks).round();
    lines.add(
        '1주 주휴시간: ${hoursText(w.weeklyHours!)} ÷ 40 × 8 = ${hoursText(dayHours)}시간');
    lines.add(
        '받아야 할 금액: ${won(hourly)}원 × ${hoursText(dayHours)}시간 × ${hoursText(weeks)}주 = ${won(entitled)}원');

    final paid = w.paidHoliday ?? 0;
    lines.add(
        w.paidHoliday == null ? '명세서 주휴수당 항목: 없음' : '명세서 주휴수당: ${won(paid)}원');

    // 주휴수당 항목이 없지만 기본급이 "시급 × 시간"보다 확실히 크면 기본급에 포함됐을 수 있음
    if (w.paidHoliday == null && w.paidBase != null && w.hours != null) {
      final extra = w.paidBase! - hourly * w.hours!;
      if (extra >= entitled * 0.9) {
        lines.add('기본급이 시급×시간보다 ${won(extra)}원 많아 주휴수당이 포함됐을 수 있어요');
        return CheckItem(
          key: 'holiday',
          title: '주휴수당',
          verdict: Verdict.caution,
          headline: '기본급에 포함됐는지 사업주에게 확인해 보세요',
          lines: lines,
          law: law,
        );
      }
    }

    final missed = entitled - paid;
    if (missed > math.max(1000, entitled * 0.02)) {
      return CheckItem(
        key: 'holiday',
        title: '주휴수당',
        verdict: Verdict.violation,
        headline:
            paid == 0 ? '주휴수당이 지급되지 않았어요' : '주휴수당이 ${won(missed)}원 덜 지급됐어요',
        lines: lines..add('미지급 추정액: ${won(missed)}원'),
        missed: missed,
        law: law,
      );
    }
    return CheckItem(
      key: 'holiday',
      title: '주휴수당',
      verdict: Verdict.ok,
      headline: '제대로 지급됐어요',
      lines: lines,
      law: law,
    );
  }

  /// 주 수를 모르면 실제 근로시간 ÷ 1주 시간(내림, 최대 5주), 그것도 없으면 4주
  static double _defaultWeeks(WorkInput w) {
    if (w.monthlyHours != null && w.weeklyHours != null && w.weeklyHours! > 0) {
      return math.min((w.monthlyHours! / w.weeklyHours!).floorToDouble(), 5.0);
    }
    return 4;
  }

  // ───────── 출퇴근 기록이 있을 때만: 연장·야간, 실제 입금액 ─────────
  static CheckItem _extra(WorkInput w) {
    final missed = w.expectedExtra! - (w.paidExtra ?? 0);
    final bad = missed > 100;
    return CheckItem(
      key: 'extra',
      title: '연장·야간수당',
      verdict: bad ? Verdict.violation : Verdict.ok,
      headline: bad ? '연장·야간 가산이 ${won(missed)}원 부족해요' : '제대로 지급됐어요',
      lines: [
        '출퇴근 기록 기준: ${won(w.expectedExtra!)}원',
        '지급: ${won(w.paidExtra ?? 0)}원'
      ],
      missed: bad ? missed : 0,
      law: '근로기준법 제56조',
    );
  }

  static CheckItem _received(WorkInput w) {
    final missed = w.netPay! - w.received!;
    final bad = missed > 10;
    return CheckItem(
      key: 'received',
      title: '실제 입금액',
      verdict: bad ? Verdict.violation : Verdict.ok,
      headline: bad ? '명세서보다 ${won(missed)}원 적게 들어왔어요' : '명세서대로 들어왔어요',
      lines: ['명세서 실수령액: ${won(w.netPay!)}원', '실제 입금액: ${won(w.received!)}원'],
      missed: bad ? missed : 0,
      law: '근로기준법 제43조',
    );
  }

  // ───────── 3. 4대보험·세금 ─────────
  static CheckItem _insurance(WorkInput w, LaborRules r) {
    const law = '국민연금법·국민건강보험법·고용보험법, 소득세법';
    final lines = <String>[];
    final gross = w.gross;
    final hours = w.hours;
    final covered =
        hours != null && hours >= LaborRules.insuranceMinMonthlyHours;
    final anyInsurance = [w.pension, w.health, w.ltc, w.employment]
        .any((v) => v != null && v > 0);

    // 3.3% 사업소득세로 처리된 경우
    if (w.bizTax != null && w.bizTax! > 0) {
      lines.add('3.3% 사업소득세 공제: ${won(w.bizTax!)}원');
      if (gross != null) {
        lines.add(
            '${won(gross)}원 × 3.3% = ${won(gross * LaborRules.bizTaxRate)}원');
      }
      if (hours != null) {
        lines
            .add('이번 달 근로시간 ${hoursText(hours)}시간 (월 60시간 이상이면 보통 4대보험 가입 대상)');
      }
      lines.add(
          '정해진 시간에 지시를 받고 일했다면 프리랜서가 아니라 근로자예요. 4대보험·퇴직금에서 불이익을 받을 수 있어요.');
      return CheckItem(
        key: 'insurance',
        title: '4대보험·세금',
        verdict: Verdict.caution,
        headline: '근로자인데 3.3% 사업소득세로 처리됐을 수 있어요',
        lines: lines,
        law: law,
      );
    }

    if (gross == null) {
      return CheckItem(
        key: 'insurance',
        title: '4대보험·세금',
        verdict: anyInsurance ? Verdict.unknown : Verdict.ok,
        headline: anyInsurance ? '지급 총액을 찾지 못해 공제액을 확인하지 못했어요' : '공제 내역이 없어요',
        lines: lines,
        law: law,
      );
    }

    lines.add('공제 기준 금액(지급 총액): ${won(gross)}원');
    var over = 0;
    final overItems = <String>[];
    void check(String name, int? deducted, double expected) {
      if (deducted == null || deducted == 0) return;
      final exp = expected.round();
      lines.add('$name: 공제 ${won(deducted)}원 / 기준 ${won(exp)}원');
      // 원 단위 절사·기준소득월액 차이를 감안해 3% 또는 300원까지는 허용
      final diff = deducted - exp;
      if (diff > math.max(300, exp * 0.03)) {
        over += diff;
        overItems.add('$name ${won(diff)}원');
      }
    }

    final healthExp = gross * r.health;
    check('국민연금(${(r.pension * 100).toStringAsFixed(2)}%)', w.pension,
        gross * r.pension);
    check('건강보험(${(r.health * 100).toStringAsFixed(3)}%)', w.health, healthExp);
    check('장기요양(건강보험료의 ${(r.ltcOfHealth * 100).toStringAsFixed(2)}%)', w.ltc,
        healthExp * r.ltcOfHealth);
    check('고용보험(${(r.employment * 100).toStringAsFixed(1)}%)', w.employment,
        gross * r.employment);
    if ((w.incomeTax ?? 0) > 0 || (w.localTax ?? 0) > 0) {
      lines.add(
          '소득세 ${won(w.incomeTax ?? 0)}원 · 지방소득세 ${won(w.localTax ?? 0)}원 (간이세액표 기준이라 연말정산 때 정산돼요)');
    }

    if (over > 0) {
      return CheckItem(
        key: 'insurance',
        title: '4대보험·세금',
        verdict: Verdict.violation,
        headline: '기준보다 더 공제됐어요 (${overItems.join(', ')})',
        lines: lines..add('과다 공제 추정액: ${won(over)}원'),
        missed: over,
        law: law,
      );
    }

    if (!anyInsurance && covered) {
      lines.add('이번 달 근로시간 ${hoursText(hours)}시간 → 월 60시간 이상이면 보통 가입 대상');
      return CheckItem(
        key: 'insurance',
        title: '4대보험·세금',
        verdict: Verdict.caution,
        headline: '가입 대상인데 4대보험 공제가 없어요',
        lines: lines..add('가입 여부는 4대사회보험 정보연계센터에서 확인할 수 있어요.'),
        law: law,
      );
    }

    return CheckItem(
      key: 'insurance',
      title: '4대보험·세금',
      verdict: Verdict.ok,
      headline: anyInsurance ? '공제액이 기준에 맞아요' : '근로시간상 공제 대상이 아닐 수 있어요',
      lines: lines,
      law: law,
    );
  }
}
