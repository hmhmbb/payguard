import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:payguard/logic/pay_engine.dart';
import 'package:payguard/models/pay_models.dart';
import 'package:payguard/logic/payroll.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/repositories/work_repository.dart';

class MemoryStore extends WorkRepository {
  String? raw;
  @override
  WorkData load() => raw == null
      ? WorkData()
      : WorkData.fromJson(jsonDecode(raw!) as Map<String, dynamic>);
  @override
  Future<void> save(WorkData data) async => raw = jsonEncode(data.toJson());
}

void main() {
  late DateTime now;
  late MemoryStore store;
  late WorkViewModel w;

  setUp(() {
    now = DateTime(2026, 10, 1, 9);
    store = MemoryStore();
    w = WorkViewModel(store, now: () => now);
  });

  void contract(Job j,
          {int wage = 10320,
          bool five = false,
          DateTime? start,
          int startMin = 1020,
          int endMin = 1350,
          int brk = 30}) =>
      w.addContract(j,
          startDate: start ?? DateTime(2026, 9, 1),
          hourlyWage: wage,
          days: [1, 2, 3, 4, 5],
          startMin: startMin,
          endMin: endMin,
          breakMin: brk,
          weeklyOff: 7,
          payDay: 10,
          place: '',
          duties: '',
          insurance: Insurance.four,
          fiveOrMore: five);

  (Profile, Profile, Job) linked() {
    final owner = w.addProfile('사장', Role.owner);
    final j = w.addJob(shopName: '가게', otherName: '', together: true);
    final worker = w.addProfile('직원', Role.worker);
    w.join(j.inviteCode!);
    return (owner, worker, j);
  }

  Matcher fails(String part) => throwsA(
      isA<WorkError>().having((e) => e.message, 'message', contains(part)));

  void work(Job j, int month, int day, [int from = 17, int hours = 5]) {
    final s = DateTime(2026, month, day, from);
    j.shifts.add(Shift(
        id: '$month-$day',
        start: s,
        end: s.add(Duration(minutes: hours * 60 + 30)),
        breakMin: 30,
        by: Role.worker,
        workerOk: true,
        ownerOk: true));
  }

  test('혼자 모드: 직원 혼자 계약·출퇴근·받은 급여까지', () {
    w.addProfile('직원', Role.worker);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    expect(j.modeLabel, '혼자 모드');
    contract(j, wage: 9000); // 최저임금 미만도 사실대로 적을 수 있다
    now = DateTime(2026, 10, 1, 17);
    w.clockIn(j);
    expect(() => w.clockIn(j), fails('이미 출근'));
    now = DateTime(2026, 10, 1, 22, 30);
    w.clockOut(j, breakMin: 30);
    final c = w.calc(j, 2026, 10);
    expect(c.minutes, 300);
    expect(c.base, 51600); // 최저임금으로 계산
    w.editShift(j, j.shifts.single,
        end: DateTime(2026, 10, 1, 22), reason: '잘못 누름');
    expect(j.shifts.single.netMin, 270);
    expect(j.shifts.single.log.length, 3);
    final s = w.addSlip(j, 2026, 10,
        base: 40000, holiday: 0, extra: 0, deductions: {}, received: 40000);
    expect(w.slip(j, 2026, 10), s);
  });

  test('혼자 모드: 사장님 혼자 쓰고 나중에 직원과 연결', () {
    w.addProfile('사장', Role.owner);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    expect(() => contract(j, wage: 9000), fails('최저임금'));
    expect(() => contract(j, brk: 0), fails('휴게'));
    contract(j);
    expect(j.confirmed(j.current!), isTrue);
    w.invite(j);
    final code = j.inviteCode!;
    expect(() => w.join(code), fails('내가 만든'));
    w.addProfile('다른 사장', Role.owner);
    expect(() => w.join(code), fails('직원용'));
    w.addProfile('직원', Role.worker);
    w.join(code);
    expect(j.modeLabel, '맞손 모드');
    expect(() => w.join(code), fails('찾지 못'));
    expect(j.confirmed(j.current!), isFalse); // 직원이 동의해야 확정
    w.answerContract(j, j.current!, accept: true);
    expect(j.confirmed(j.current!), isTrue);
    expect(() => w.deleteJob(j), fails('지울 수 없'));
  });

  test('맞손 모드: 수정은 상대가 승인해야 바뀌고 이력이 남는다', () {
    final (owner, worker, j) = linked();
    w.switchTo(owner);
    contract(j);
    expect(() => w.clockIn(j), fails('직원이 직접'));
    w.switchTo(worker);
    w.answerContract(j, j.current!, accept: true);
    now = DateTime(2026, 10, 5, 17);
    w.clockIn(j);
    now = DateTime(2026, 10, 5, 22, 30);
    w.clockOut(j, breakMin: 30);
    final s = j.shifts.single;
    w.editShift(j, s, start: DateTime(2026, 10, 5, 16), reason: '일찍 시작');
    expect(s.start.hour, 17);
    expect(() => w.answerShift(j, s, true), fails('상대가'));
    w.switchTo(owner);
    expect(w.slipBlocker(j, 2026, 10), contains('요청'));
    w.answerShift(j, s, true);
    expect(s.start.hour, 16);
    expect(s.log.last.text, '승인');

    w.switchTo(worker);
    w.addShift(
        j, DateTime(2026, 10, 2, 17), DateTime(2026, 10, 2, 22), 0, '깜빡');
    expect(w.calc(j, 2026, 10).minutes, 360); // 승인 전에는 빠진다
    expect(
        () => w.addShift(
            j, DateTime(2026, 10, 2, 18), DateTime(2026, 10, 2, 19), 0, '중복'),
        fails('겹쳐'));
    w.switchTo(owner);
    w.answerShift(j, j.shifts.last, false);
    expect(j.shifts.last.status, ShiftStatus.voided);
    expect(w.calc(j, 2026, 10).minutes, 360);
  });

  test('새 계약은 동의 전까지 기존 계약을 바꾸지 않는다', () {
    final (owner, worker, j) = linked();
    w.switchTo(owner);
    contract(j);
    w.switchTo(worker);
    w.answerContract(j, j.current!, accept: true);
    w.switchTo(owner);
    contract(j, wage: 12000, start: DateTime(2026, 10, 1));
    expect(j.contractOn(DateTime(2026, 10, 2))!.hourlyWage, 10320);
    w.switchTo(worker);
    w.answerContract(j, j.contracts.last, accept: true);
    expect(j.contractOn(DateTime(2026, 10, 2))!.hourlyWage, 12000);
    expect(j.contractOn(DateTime(2026, 9, 30))!.hourlyWage, 10320);
  });

  test('퇴근을 빠뜨리면 16시간 뒤에는 수정으로만 끝낼 수 있다', () {
    w.addProfile('직원', Role.worker);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    contract(j);
    now = DateTime(2026, 10, 1, 17);
    w.clockIn(j);
    now = DateTime(2026, 10, 2, 10);
    expect(() => w.clockOut(j, breakMin: 0), fails('16시간'));
    expect(w.todos.any((t) => t.text.contains('퇴근 기록')), isTrue);
    w.editShift(j, j.shifts.single,
        end: DateTime(2026, 10, 1, 22, 30), breakMin: 30, reason: '깜빡');
    expect(j.openShift, isNull);
  });

  test('급여: 주휴는 개근한 주만, 쉬는 날은 결근이 아니다', () {
    w.addProfile('사장', Role.owner);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    contract(j);
    for (final d in [5, 6, 7, 8, 9, 12, 13, 14, 15, 19, 20, 21, 22]) {
      work(j, 10, d);
    }
    now = DateTime(2026, 11, 1);
    w.addDayOff(j, DateTime(2026, 10, 16),
        '매장 휴무'); // 12~18일 주는 개근 인정, 19~25일 주는 금요일 결근
    final c = w.calc(j, 2026, 10);
    expect(c.minutes, 13 * 300);
    expect(c.base, 13 * 51600);
    expect(c.holidayWeeks, 2);
    expect(c.holiday, 2 * 51600);
    expect(c.extra, 0); // 5인 미만
  });

  test('급여: 달을 걸친 주는 일요일이 속한 달에 한 번만', () {
    w.addProfile('사장', Role.owner);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    contract(j);
    work(j, 9, 28);
    work(j, 9, 29);
    work(j, 9, 30);
    work(j, 10, 1);
    work(j, 10, 2);
    now = DateTime(2026, 11, 1);
    expect(w.calc(j, 2026, 9).holidayWeeks, 0);
    expect(w.calc(j, 2026, 10).holidayWeeks, 1);
  });

  test('급여: 5인 이상은 연장·야간 가산', () {
    w.addProfile('사장', Role.owner);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    contract(j, five: true);
    work(j, 10, 5, 17, 7); // 17:00~24:30, 소정 5시간보다 2시간 연장, 야간 2시간 30분
    now = DateTime(2026, 11, 1);
    final c = w.calc(j, 2026, 10);
    expect(c.overtimeMin, 120);
    expect(c.overtimePay, 10320);
    expect(c.nightMin, 150);
    expect(c.nightPay, 12900);
    expect(
        Payroll.nightMinutes(
            DateTime(2026, 10, 5, 4), DateTime(2026, 10, 5, 7)),
        120);
  });

  test('명세서: 확인·이의·답변과 실제 입금액 진단', () {
    final (owner, worker, j) = linked();
    w.switchTo(owner);
    contract(j);
    w.switchTo(worker);
    w.answerContract(j, j.current!, accept: true);
    for (final d in [5, 6, 7, 8, 9]) {
      work(j, 10, d);
    }
    j.shifts.first.ownerOk = false;
    now = DateTime(2026, 11, 1);
    w.switchTo(owner);
    expect(w.slipBlocker(j, 2026, 10), contains('확인'));
    w.confirmShifts(j, w.unconfirmed(j, 2026, 10));
    expect(w.slipBlocker(j, 2026, 10), isNull);
    final c = w.calc(j, 2026, 10);
    final s = w.addSlip(j, 2026, 10,
        base: c.base,
        holiday: c.holiday,
        extra: 0,
        deductions: Payroll.deductions(c.gross, Insurance.four, 2026));
    expect(s.gross, 6 * 51600);
    expect(() => w.answerSlip(j, s, accept: true), fails('직원만'));
    w.switchTo(worker);
    expect(w.todos.any((t) => t.text.contains('명세서가 왔')), isTrue);
    w.answerSlip(j, s, accept: false, text: '덜 들어왔어요', received: s.net - 50000);
    w.switchTo(owner);
    expect(w.todos.any((t) => t.text.contains('이의')), isTrue);
    w.replySlip(j, s, '확인할게요');
    expect(w.todos, isEmpty);

    final d = PayEngine.diagnose(Payroll.toInput(j, s));
    expect(d.totalMissed, 50000);
    expect(d.items.last.key, 'received');
    expect(d.items.take(3).every((i) => i.verdict == Verdict.ok), isTrue);
  });

  test('직원이 혼자 적은 급여는 사장님에게 보이지 않는다', () {
    final (owner, worker, j) = linked();
    w.switchTo(owner);
    contract(j);
    w.switchTo(worker);
    w.answerContract(j, j.current!, accept: true);
    w.addSlip(j, 2026, 9, base: 1000, holiday: 0, extra: 0, deductions: {});
    expect(w.slip(j, 2026, 9), isNotNull);
    w.switchTo(owner);
    expect(w.slip(j, 2026, 9), isNull);
  });

  test('저장 후 다시 열어도 같다', () {
    w.addDemo();
    final before = store.raw;
    final again = WorkViewModel(store, now: () => now);
    expect(jsonEncode(again.data.toJson()), before);
    expect(again.jobs.single.linked, isTrue);
    expect(() => again.addDemo(), fails('이미'));
  });

  test('진단: 최저임금은 넘지만 계약 시급보다 적게 받은 경우', () {
    final d = PayEngine.diagnose(WorkInput(
        year: 2026, hourlyWage: 12000, monthlyHours: 100, paidBase: 1032000));
    expect(d.items[0].verdict, Verdict.violation);
    expect(d.items[0].missed, 168000);
  });

  test('다른 폰에서 받은 일터를 합쳐도 화면이 잡은 객체는 그대로', () {
    w.addProfile('직원', Role.worker);
    final j = w.addJob(shopName: '가게', otherName: '', together: false);
    contract(j);
    now = DateTime(2026, 10, 1, 17);
    w.clockIn(j);
    final shift = j.shifts.single;
    // 서버에서 받은 것처럼 JSON을 거쳐 새 객체를 만들고, 상대가 확인한 것으로 바꾼다
    final remote = Job.fromJson(
        jsonDecode(jsonEncode(j.toJson())) as Map<String, dynamic>);
    remote.shifts.single.ownerOk = true;
    remote.shopName = '가게 (이름 바꿈)';
    j.mergeFrom(remote);
    expect(j.shifts.single, same(shift));
    expect(shift.ownerOk, isTrue);
    expect(j.shopName, '가게 (이름 바꿈)');
  });
}
