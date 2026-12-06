import 'package:payguard/models/pay_models.dart';

/// AI 호출이 실패했을 때 쓰는 규칙 기반 추출기. 표준 양식에서 자주 쓰는 표현만 잡는다.
/// 못 찾은 값은 사용자가 확인 화면에서 직접 고친다.
class LocalParser {
  static final _num = r'([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+(?:\.[0-9]+)?)';

  static double? _find(String text, List<String> labels) {
    for (final l in labels) {
      final m = RegExp('$l[^0-9\\n]{0,12}$_num').firstMatch(text);
      if (m != null) return toDouble(m.group(1));
    }
    return null;
  }

  /// 금액: 항목명이 있는 줄에서 마지막 숫자를 쓴다 ("기본급 110시간 × 10,000원 1,100,000" → 1,100,000)
  static int? _money(String text, List<String> labels) {
    for (final l in labels) {
      final m = RegExp('$l([^\\n]*)').firstMatch(text);
      if (m == null) continue;
      final nums = RegExp(_num)
          .allMatches(m.group(m.groupCount)!)
          .map((x) => x.group(1)!)
          .toList();
      if (nums.isEmpty) continue;
      return toInt(nums.last);
    }
    return null;
  }

  static WorkInput parse(String contract, String payslip) {
    final all = '$contract\n$payslip';
    final w = WorkInput();

    final ym = RegExp(r'(20\d{2})\s*[년./-]\s*(\d{1,2})\s*월?')
        .firstMatch(payslip.isNotEmpty ? payslip : all);
    if (ym != null) {
      w.year = int.parse(ym.group(1)!);
      w.month = int.parse(ym.group(2)!);
    }

    w.hourlyWage =
        _money(contract.isNotEmpty ? contract : all, ['시급', '시간급', '시간당']);

    w.weeklyHours =
        _find(all, ['주\\s*소정\\s*근로\\s*시간', '1주\\s*근로\\s*시간', '주\\s*근로\\s*시간']);
    w.weeklyDays = _find(all, ['주\\s*근무\\s*일수?', '근무\\s*일수', '매주'])?.round();
    final daily = _find(all, ['1일\\s*근로\\s*시간', '일\\s*소정\\s*근로\\s*시간', '하루']);
    if (w.weeklyHours == null && daily != null && w.weeklyDays != null) {
      w.weeklyHours = daily * w.weeklyDays!;
    }

    w.monthlyHours = _find(payslip, ['총\\s*근로\\s*시간', '근로\\s*시간', '근무\\s*시간']);
    w.paidBase = _money(payslip, ['기본급', '기본\\s*시급', '시급\\s*합계']);
    w.paidHoliday = _money(payslip, ['주휴\\s*수당']);
    w.paidTotal = _money(payslip, ['지급\\s*(총액|합계)', '총\\s*지급액?', '급여\\s*총액']);
    w.pension = _money(payslip, ['국민\\s*연금']);
    w.health = _money(payslip, ['건강\\s*보험']);
    w.ltc = _money(payslip, ['장기\\s*요양']);
    w.employment = _money(payslip, ['고용\\s*보험']);
    w.incomeTax = _money(payslip, ['(?<!(지방|사업)\\s?)소득세']);
    w.localTax = _money(payslip, ['지방\\s*소득세', '주민세']);
    w.bizTax = _money(payslip, ['사업\\s*소득세', '3\\.3\\s*%', '원천\\s*징수']);
    w.netPay = _money(payslip, ['실\\s*수령액', '차인\\s*지급액', '실\\s*지급액']);
    return w;
  }
}
