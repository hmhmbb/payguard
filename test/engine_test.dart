import 'package:flutter_test/flutter_test.dart';
import 'package:payguard/logic/pay_engine.dart';
import 'package:payguard/logic/local_parser.dart';
import 'package:payguard/models/pay_models.dart';
import 'package:payguard/logic/privacy.dart';

void main() {
  test('샘플 명세서: 최저임금 미달 + 주휴수당 미지급 + 3.3% 처리', () {
    final w = WorkInput(
      year: 2026,
      month: 10,
      hourlyWage: 10320,
      weeklyHours: 25,
      weeklyDays: 5,
      monthlyHours: 110,
      paidBase: 1100000,
      paidTotal: 1100000,
      bizTax: 36300,
      netPay: 1063700,
    );
    final d = PayEngine.diagnose(w);
    expect(d.items[0].verdict, Verdict.violation);
    expect(d.items[0].missed, 35200); // 10,320 × 110 - 1,100,000
    expect(d.items[1].verdict, Verdict.violation);
    expect(d.items[1].missed, 206400); // 10,320 × 5시간 × 4주
    expect(d.items[2].verdict, Verdict.caution);
    expect(d.totalMissed, 241600);
    expect(d.score, 48);
  });

  test('주 15시간 미만은 주휴수당 대상 아님', () {
    final d = PayEngine.diagnose(WorkInput(
        year: 2026,
        hourlyWage: 10320,
        weeklyHours: 12,
        monthlyHours: 48,
        paidBase: 495360));
    expect(d.items[1].verdict, Verdict.ok);
    expect(d.totalMissed, 0);
  });

  test('정상 지급 + 4대보험 정상 공제는 안전', () {
    final d = PayEngine.diagnose(WorkInput(
      year: 2026,
      hourlyWage: 10320,
      weeklyHours: 20,
      monthlyHours: 84,
      holidayWeeks: 4,
      paidBase: 866880,
      paidHoliday: 165120,
      paidTotal: 1032000,
      pension: 49020,
      health: 37100,
      ltc: 4870,
      employment: 9280,
    ));
    expect(d.safe, isTrue);
    expect(d.score, 100);
  });

  test('고용보험 과다 공제 탐지', () {
    final d = PayEngine.diagnose(WorkInput(
      year: 2026,
      hourlyWage: 10320,
      weeklyHours: 20,
      monthlyHours: 84,
      holidayWeeks: 4,
      paidBase: 866880,
      paidHoliday: 165120,
      paidTotal: 1032000,
      employment: 20000,
    ));
    expect(d.items[2].verdict, Verdict.violation);
    expect(d.items[2].missed, 20000 - 9288);
  });

  test('개인정보 마스킹', () {
    final r = Privacy.mask(
        '성명: 박알바 (서명) 연락처: 010-1234-5678\n대표자: 김사장 (인)\n입금계좌: 국민 123456-01-234567\n임금을 지급한다');
    expect(r.masked.contains('박알바'), isFalse);
    expect(r.masked.contains('김사장'), isFalse);
    expect(r.masked.contains('010-1234-5678'), isFalse);
    expect(r.masked.contains('123456-01-234567'), isFalse);
    expect(r.masked.contains('임금을 지급한다'), isTrue);
  });

  test('마스킹: 구분자 없는 번호와 콜론 없는 이름', () {
    final r = Privacy.mask(
        '근로자 홍길동\n연락처 01012345678\n주민번호 9001011234567\n계좌 110123456789');
    for (final leaked in [
      '홍길동',
      '01012345678',
      '9001011234567',
      '110123456789'
    ]) {
      expect(r.masked.contains(leaked), isFalse, reason: leaked);
    }
  });

  test('마스킹: 근로조건과 금액·날짜는 보존', () {
    const text = '주 소정근로시간: 25시간\n1일 근로시간: 5시간 (17:00 ~ 22:00)\n시급: 10,320원\n'
        '근로자 명의 계좌 입금\n지급일 2026-11-10\n기본급  1100000  1100000\n표 숫자  16 1000 2000\n사업주는 계약서를 교부한다';
    final r = Privacy.mask(text);
    expect(r.masked, text);
    expect(r.count, 0);
  });

  test('마스킹: 샘플 문서의 사업장명을 양쪽 문서에서 지우고 폰에만 남김', () {
    const contract = '행복마트24 역삼점(이하 "사업주")과 근로자는 다음과 같이 근로계약을 체결한다.\n'
        '2. 근무장소  행복마트24 역삼점\n주 소정근로시간: 25시간\n시급: 10,320원\n'
        '(사업주) 사업체명: 행복마트24 역삼점  전화: 02-555-0123\n주소: 서울특별시 강남구 테헤란로 000\n'
        '대표자: 김사장 (인)\n(근로자) 성명: 박알바 (서명)  연락처: 010-1234-5678';
    const payslip =
        '2026년 10월 급여명세서\n성명  박알바  지급일  2026.11.10\n사업장  행복마트24 역\n삼점\n'
        '총 근로시간  110시간\n기본급  110시간 × 10,000원  1,100,000\n입금계좌: 국민 123456-01-234567';
    final r = Privacy.maskDocuments(contract, payslip);
    final sent = '${r.contract}\n${r.payslip}';
    expect(r.workplace, '행복마트24 역삼점');
    for (final leaked in [
      '행복마트',
      '역삼점',
      '박알바',
      '김사장',
      '테헤란로',
      '02-555-0123',
      '010-1234-5678',
      '123456-01-234567'
    ]) {
      expect(sent.contains(leaked), isFalse, reason: leaked);
    }
    final w = LocalParser.parse(r.contract, r.payslip);
    expect(w.weeklyHours, 25);
    expect(w.hourlyWage, 10320);
    expect(w.monthlyHours, 110);
    expect(w.paidBase, 1100000);
    expect(w.year, 2026);
    expect(w.month, 10);
  });

  test('규칙 기반 추출: 금액은 줄의 마지막 숫자', () {
    final w = LocalParser.parse(
      '매주 5일 근무\n주 소정근로시간: 25시간\n시급: 10,320원',
      '2026년 10월 급여명세서\n총 근로시간  110시간\n기본급  110시간 × 10,000원  1,100,000\n지급 합계  1,100,000\n사업소득세  3%  33,000\n지방소득세  0.3%  3,300\n실수령액  1,063,700원',
    );
    expect(w.year, 2026);
    expect(w.month, 10);
    expect(w.hourlyWage, 10320);
    expect(w.weeklyHours, 25);
    expect(w.monthlyHours, 110);
    expect(w.paidBase, 1100000);
    expect(w.bizTax, 33000);
    expect(w.localTax, 3300);
    expect(w.incomeTax, isNull);
    expect(w.netPay, 1063700);
  });
}
