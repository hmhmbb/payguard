import 'dart:math' as math;

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/models/labor_rules.dart';
import 'package:payguard/models/work_models.dart';

/// 출퇴근 기록으로 계산한 한 달 급여
class PayCalc {
  int minutes = 0;
  int base = 0;
  int holiday = 0;
  int holidayWeeks = 0;
  int overtimeMin = 0;
  int overtimePay = 0;
  int nightMin = 0;
  int nightPay = 0;
  int hourlyWage = 0; // 이 달 근무에 적용된 시급 (바뀌었으면 가장 낮은 값)
  int weeklyMin = 0;
  final List<String> lines = [];
  final List<String> warnings = [];

  int get extra => overtimePay + nightPay;
  int get gross => base + holiday + extra;
}

/// 기본급·주휴·연장·야간 계산.
/// 기본급과 야간은 근무한 날, 주휴와 연장은 그 주 일요일이 속한 달에 넣는다.
class Payroll {
  static const _dayLimit = 480;
  static const _weekLimit = 2400;
  static const _premium = 0.5;

  static PayCalc calc(Job job, int year, int month, {required DateTime now}) {
    final r = PayCalc();
    final counted = job.shifts.where((s) => s.counted).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final mine =
        counted.where((s) => s.start.year == year && s.start.month == month);

    var basePay = 0.0;
    var nightPay = 0.0;
    var noContract = 0;
    final byWage = <int, int>{};
    for (final s in mine) {
      final c = job.contractOn(s.day);
      if (c == null) {
        noContract++;
        continue;
      }
      final wage = _wage(c, s.day);
      r.minutes += s.netMin;
      basePay += s.netMin * wage / 60;
      byWage[wage] = (byWage[wage] ?? 0) + s.netMin;
      r.weeklyMin = c.weeklyMin;
      if (c.hourlyWage < LaborRules.of(s.start.year).minWage) {
        const text = '계약 시급이 최저임금보다 낮아 최저임금으로 계산했어요';
        if (!r.warnings.contains(text)) r.warnings.add(text);
      }
      if (c.fiveOrMore) {
        final n = math.min(nightMinutes(s.start, s.end!), s.netMin);
        r.nightMin += n;
        nightPay += n * wage / 60 * _premium;
      }
    }
    r.base = basePay.round();
    r.nightPay = nightPay.round();
    if (byWage.isNotEmpty) r.hourlyWage = byWage.keys.reduce(math.min);
    for (final e in byWage.entries) {
      r.lines.add(
          '기본급: ${durationText(e.value)} × ${won(e.key)}원 = ${won(e.value * e.key / 60)}원');
    }

    var holidayPay = 0.0;
    var overtimePay = 0.0;
    final lastDay = DateTime(year, month + 1, 0).day;
    for (var d = 1; d <= lastDay; d++) {
      final sun = DateTime(year, month, d);
      if (sun.weekday != DateTime.sunday) continue;
      if (now.isBefore(DateTime(year, month, d + 1))) continue; // 아직 안 끝난 주
      final mon = DateTime(year, month, d - 6);
      final c = job.contractOn(sun);
      if (c == null) continue;
      final wage = _wage(c, sun);
      final perDay = <int, int>{};
      for (final s in counted) {
        if (!s.day.isBefore(mon) && !s.day.isAfter(sun)) {
          perDay[s.day.weekday] = (perDay[s.day.weekday] ?? 0) + s.netMin;
        }
      }
      if (perDay.isEmpty) continue;
      final name = '${mon.month}/${mon.day}~${sun.month}/${sun.day}';

      // 연장: 하루·1주 기준 중 큰 쪽. 단시간 근로자는 소정근로시간을 넘으면 연장이다 (기간제법 제6조)
      if (c.fiveOrMore) {
        final partTime = c.weeklyMin < _weekLimit;
        var daily = 0;
        perDay.forEach((wd, m) {
          final limit = partTime && c.days.contains(wd)
              ? math.min(_dayLimit, c.dailyMin)
              : _dayLimit;
          daily += math.max(0, m - limit);
        });
        final int total = perDay.values.fold<int>(0, (a, b) => a + b);
        final int ot =
            math.max<int>(daily, total - math.min(_weekLimit, c.weeklyMin));
        r.overtimeMin += ot;
        overtimePay += ot * wage / 60 * _premium;
      }

      // 주휴: 주 15시간 이상 + 소정근로일 개근
      if (c.weeklyMin < LaborRules.holidayMinWeeklyHours * 60) continue;
      if (job.contractOn(mon) == null) {
        r.warnings.add('$name: 주 중간에 근무를 시작해 주휴수당 확인이 필요해요');
        continue;
      }
      final missing = <String>[];
      for (final wd in c.days) {
        final day = DateTime(mon.year, mon.month, mon.day + wd - 1);
        final excused = job.shifts.any(
            (s) => s.dayOff && s.status == ShiftStatus.active && s.day == day);
        if (!perDay.containsKey(wd) && !excused) missing.add(weekdayNames[wd]);
      }
      if (missing.isNotEmpty) {
        r.lines.add('주휴($name): ${missing.join('·')}요일 기록이 없어 제외');
        continue;
      }
      final mins = math.min(c.weeklyMin, _weekLimit) / 5; // ÷ 40시간 × 8시간
      final pay = mins * wage / 60;
      holidayPay += pay;
      r.holidayWeeks++;
      r.lines.add(
          '주휴($name): ${hoursText(mins / 60)}시간 × ${won(wage)}원 = ${won(pay)}원');
    }
    r.holiday = holidayPay.round();
    r.overtimePay = overtimePay.round();
    if (r.overtimeMin > 0) {
      r.lines.add(
          '연장 가산: ${durationText(r.overtimeMin)} × 시급 × 50% = ${won(r.overtimePay)}원');
    }
    if (r.nightMin > 0) {
      r.lines.add(
          '야간 가산(22~06시): ${durationText(r.nightMin)} × 시급 × 50% = ${won(r.nightPay)}원');
    }
    if (noContract > 0) r.warnings.add('적용할 계약이 없는 근무 $noContract건은 빠졌어요');
    if (now.isBefore(DateTime(year, month + 1, 1))) {
      r.warnings.add('아직 끝나지 않은 달이라 금액이 바뀔 수 있어요');
    }
    return r;
  }

  static int _wage(Contract c, DateTime day) =>
      math.max(c.hourlyWage, LaborRules.of(day.year).minWage);

  /// 22시~06시와 겹치는 분
  static int nightMinutes(DateTime a, DateTime b) {
    var total = 0;
    for (var i = -1; i <= 1; i++) {
      final from = DateTime(a.year, a.month, a.day + i, 22);
      final to = DateTime(a.year, a.month, a.day + i + 1, 6);
      final s = a.isAfter(from) ? a : from;
      final e = b.isBefore(to) ? b : to;
      if (e.isAfter(s)) total += e.difference(s).inMinutes;
    }
    return total;
  }

  /// 보험료 예상 공제액 (10원 미만 버림). 소득세는 간이세액표가 필요해 직접 입력한다.
  static Map<String, int> deductions(int gross, Insurance ins, int year) {
    if (ins == Insurance.none) return {};
    final l = LaborRules.of(year);
    int cut(double v) => (v + 1e-6) ~/ 10 * 10;
    final health = gross * l.health;
    return {
      if (ins == Insurance.four) ...{
        'pension': cut(gross * l.pension),
        'health': cut(health),
        'ltc': cut(health * l.ltcOfHealth),
      },
      'employment': cut(gross * l.employment),
    };
  }

  /// 법정 휴게시간: 4시간 30분, 8시간 1시간 (근로기준법 제54조)
  static int legalBreak(int workMin) =>
      workMin >= 480 ? 60 : (workMin >= 240 ? 30 : 0);

  /// 명세서 → 기존 진단 엔진 입력
  static WorkInput toInput(Job job, Payslip s) => WorkInput(
        workplace: job.shopName,
        year: s.year,
        month: s.month,
        hourlyWage: s.hourlyWage == 0 ? null : s.hourlyWage,
        weeklyHours: s.weeklyMin == 0 ? null : s.weeklyMin / 60,
        monthlyHours: s.minutes == 0 ? null : s.minutes / 60,
        holidayWeeks: s.holidayWeeks.toDouble(),
        paidBase: s.base,
        paidHoliday: s.holiday,
        paidExtra: s.extra,
        expectedExtra: s.expectedExtra,
        paidTotal: s.gross,
        pension: s.deductions['pension'],
        health: s.deductions['health'],
        ltc: s.deductions['ltc'],
        employment: s.deductions['employment'],
        incomeTax: s.deductions['incomeTax'],
        localTax: s.deductions['localTax'],
        bizTax: s.deductions['bizTax'],
        netPay: s.net,
        received: s.received,
      );
}
