import 'package:payguard/models/pay_models.dart';

/// AI가 끝내 응답하지 않을 때 쓰는 규칙 기반 문장 (시연·사용이 끊기지 않게)
class FallbackText {
  static String comment(Diagnosis d) {
    if (d.safe) {
      return '이번 달 급여는 최저임금·주휴수당·공제 기준을 모두 지키고 있어요. 다음 달 명세서도 받으면 한 번 더 확인해 보세요.';
    }
    final worst = [...d.items]..sort((a, b) => b.missed.compareTo(a.missed));
    final top = worst.first;
    if (d.totalMissed > 0) {
      return '이번 달 받지 못한 돈이 ${won(d.totalMissed)}원으로 추정돼요. 그중 ${top.title}이 ${won(top.missed)}원으로 가장 커요. '
          '아래 요약서로 먼저 사장님께 정중하게 요청해 보세요.';
    }
    final c = d.items.firstWhere((i) => i.verdict != Verdict.ok);
    return '${c.title}: ${c.headline}. 금액으로 확정되진 않았지만 확인이 필요해요.';
  }

  static String boss(Diagnosis d, int? year, int? month) {
    final bad = d.items.where((i) => i.missed > 0).toList();
    final b = StringBuffer('사장님, 안녕하세요. ○○○입니다.\n');
    b.write('${year ?? ''}년 ${month ?? ''}월 급여명세서를 확인하다가 여쭤볼 부분이 있어 연락드립니다.\n');
    for (final i in bad) {
      b.write('- ${i.title}: ${i.headline} (약 ${won(i.missed)}원, ${i.law})\n');
    }
    for (final i in d.items.where((i) => i.verdict == Verdict.caution)) {
      b.write('- ${i.title}: ${i.headline}\n');
    }
    if (d.totalMissed > 0) {
      b.write('합계 약 ${won(d.totalMissed)}원을 다음 급여일에 함께 지급해 주실 수 있을까요?\n');
    }
    b.write('제가 잘못 계산한 부분이 있다면 말씀해 주세요. 감사합니다.');
    return b.toString();
  }

  static String office(Diagnosis d, WorkInput w) {
    final b = StringBuffer();
    b.writeln('1. 근로조건');
    b.writeln('- 사업장: ○○○ / 기간: ${w.year ?? '-'}년 ${w.month ?? '-'}월');
    if (w.hourlyWage != null) b.writeln('- 계약 시급: ${won(w.hourlyWage!)}원');
    if (w.weeklyHours != null) {
      b.writeln('- 1주 소정근로시간: ${hoursText(w.weeklyHours!)}시간');
    }
    b.writeln('2. 지급 내역');
    if (w.paidBase != null) b.writeln('- 기본급: ${won(w.paidBase!)}원');
    b.writeln(
        '- 주휴수당: ${w.paidHoliday == null ? '항목 없음' : '${won(w.paidHoliday!)}원'}');
    if (w.gross != null) b.writeln('- 지급 총액: ${won(w.gross!)}원');
    b.writeln('3. 위반 의심 사항');
    for (final i in d.items.where((i) =>
        i.verdict == Verdict.violation || i.verdict == Verdict.caution)) {
      b.writeln(
          '- ${i.title}: ${i.headline}${i.missed > 0 ? ' (${won(i.missed)}원)' : ''} / ${i.law}');
    }
    b.writeln(
        '- 합계: ${won(d.totalMissed)}원 (${d.year}년 최저임금 ${won(d.minWage)}원 기준)');
    b.writeln('4. 요청 사항');
    b.write('- 미지급 임금 지급 및 근로조건 확인 요청');
    return b.toString();
  }
}
