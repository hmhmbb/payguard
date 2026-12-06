import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:payguard/models/pay_models.dart' show won;
import 'package:payguard/models/labor_rules.dart';
import 'package:payguard/logic/payroll.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/repositories/work_repository.dart';

/// 홈에 띄울 "내가 답해야 할 일"
class Todo {
  Todo(this.job, this.text, this.tab, [this.month]);
  final Job job;
  final String text;
  final int tab; // 0 출퇴근, 1 계약서, 2 급여
  final DateTime? month; // 열어 줄 달
}

/// 일터 화면들의 ViewModel. 계약·출퇴근·명세서의 모든 변경과 "누가 무엇을 할 수 있는지" 검사를 맡는다.
/// 화면은 `context.watch<WorkViewModel>()`로 상태를 읽고, 버튼에서 `context.read`로 함수를 부른다.
class WorkViewModel extends ChangeNotifier {
  WorkViewModel(this._repository, {DateTime Function()? now})
      : _now = now ?? DateTime.now {
    data = _repository.load();
    _repository.listen(_onRemote);
  }

  /// 다른 폰과 함께 쓰는지 (Firebase에 로그인돼 있으면 true)
  bool get shared => _repository.accountId != null;

  /// 다른 폰에서 바뀐 일터를 반영한다. 화면이 잡고 있는 Job·Shift 객체는 그대로 두고 값만 바꾼다.
  void _onRemote(List<Job> remote) {
    final old = {for (final j in data.jobs) j.id: j};
    final next = <Job>[];
    for (final r in remote) {
      final keep = old[r.id];
      if (keep == null) {
        next.add(r);
      } else {
        keep.mergeFrom(r);
        next.add(keep);
      }
    }
    data.jobs
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  final WorkRepository _repository;
  final DateTime Function() _now;
  late WorkData data;
  final _rand = Random.secure();
  int _seq = 0;

  DateTime get now => _now();
  String _id() =>
      '${now.microsecondsSinceEpoch}_${_seq++}_${_rand.nextInt(1 << 20)}';

  /// 모든 변경 함수가 마지막에 부른다: 저장하고 화면에 알린다
  void _commit() {
    _repository.save(data);
    notifyListeners();
  }

  // ───────── 프로필 ─────────
  Profile? get me {
    for (final p in data.profiles) {
      if (p.id == data.currentId) return p;
    }
    return data.profiles.isEmpty ? null : data.profiles.first;
  }

  List<Job> get jobs {
    final p = me;
    return p == null
        ? []
        : data.jobs.where((j) => j.roleOf(p.id) != null).toList();
  }

  Role role(Job j) =>
      j.roleOf(me?.id ?? '') ?? (throw WorkError('이 일터에 참여하고 있지 않아요'));

  Profile addProfile(String name, Role role) {
    final n = name.trim();
    if (n.isEmpty) throw WorkError('이름을 입력해 주세요');
    final p = Profile(id: _repository.accountId ?? _id(), name: n, role: role);
    if (shared) data.profiles.clear(); // Firebase는 계정 하나에 프로필 하나
    data.profiles.add(p);
    data.currentId = p.id;
    _commit();
    return p;
  }

  void switchTo(Profile p) {
    data.currentId = p.id;
    _commit();
  }

  void clearAll() {
    if (shared) {
      throw WorkError('다른 폰과 함께 쓰는 기록은 한꺼번에 지울 수 없어요. 혼자 쓰는 일터만 하나씩 지워 주세요');
    }
    data = WorkData();
    _commit();
  }

  // ───────── 일터 · 초대 ─────────
  Job addJob(
      {required String shopName,
      required String otherName,
      required bool together}) {
    final p = me ?? (throw WorkError('프로필을 먼저 만들어 주세요'));
    if (shopName.trim().isEmpty) throw WorkError('매장 이름을 입력해 주세요');
    final other =
        otherName.trim().isEmpty ? p.role.other.label : otherName.trim();
    final owner = p.role == Role.owner;
    final j = Job(
      id: _id(),
      shopName: shopName.trim(),
      ownerName: owner ? p.name : other,
      workerName: owner ? other : p.name,
      ownerId: owner ? p.id : null,
      workerId: owner ? null : p.id,
      inviteCode: together ? _code() : null,
    );
    data.jobs.add(j);
    _commit();
    return j;
  }

  String _code() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // 헷갈리는 글자 제외
    while (true) {
      final c =
          List.generate(6, (_) => chars[_rand.nextInt(chars.length)]).join();
      if (!data.jobs.any((j) => j.inviteCode == c)) return c;
    }
  }

  /// 혼자 모드 일터에 상대를 초대한다
  void invite(Job j) {
    role(j);
    if (j.linked) throw WorkError('이미 연결된 일터예요');
    j.inviteCode ??= _code();
    _commit();
  }

  void cancelInvite(Job j) {
    role(j);
    j.inviteCode = null;
    _commit();
  }

  /// 초대 코드 입력. Firebase로 연결돼 있으면 서버에서 상대의 일터를 찾는다.
  Future<void> joinCode(String code) async {
    if (!shared) {
      join(code);
      return;
    }
    final p = me ?? (throw WorkError('프로필을 먼저 만들어 주세요'));
    final c = code.trim().toUpperCase();
    if (c.isEmpty) throw WorkError('초대 코드를 입력해 주세요');
    if (jobs.any((j) => j.inviteCode == c)) throw WorkError('내가 만든 초대 코드예요');
    await _repository.join(c, p);
  }

  Job join(String code) {
    final p = me ?? (throw WorkError('프로필을 먼저 만들어 주세요'));
    final c = code.trim().toUpperCase();
    final found =
        data.jobs.where((j) => c.isNotEmpty && j.inviteCode == c).toList();
    if (found.isEmpty) throw WorkError('초대 코드를 찾지 못했어요');
    final j = found.first;
    if (j.roleOf(p.id) != null) throw WorkError('내가 만든 초대 코드예요');
    if (p.role == Role.owner) {
      if (j.ownerId != null) throw WorkError('직원용 초대 코드예요. 직원 프로필로 입력해 주세요');
      j.ownerId = p.id;
      j.ownerName = p.name;
    } else {
      if (j.workerId != null) throw WorkError('사장님용 초대 코드예요. 사장님 프로필로 입력해 주세요');
      j.workerId = p.id;
      j.workerName = p.name;
    }
    j.inviteCode = null; // 한 번만 쓸 수 있다
    _commit();
    return j;
  }

  /// 혼자 쓰던 일터만 지울 수 있다 (연결된 기록은 상대의 것이기도 하므로)
  void deleteJob(Job j) {
    role(j);
    if (j.linked) throw WorkError('상대와 연결된 일터는 지울 수 없어요');
    data.jobs.remove(j);
    _commit();
  }

  // ───────── 계약서 ─────────
  /// 문제가 있으면 문구를 돌려준다
  String? checkContract(Contract c, Role by) {
    if (c.hourlyWage <= 0) return '시급을 입력해 주세요';
    if (c.days.isEmpty) return '근무 요일을 골라 주세요';
    if (c.days.contains(c.weeklyOff)) return '주휴일은 근무 요일과 겹칠 수 없어요';
    if (c.breakMin < 0 || c.dailyMin <= 0) return '휴게시간이 근무시간보다 길어요';
    if (c.payDay < 1 || c.payDay > 31) return '급여일은 1~31일이어야 해요';
    if (c.endDate != null && c.endDate!.isBefore(c.startDate)) {
      return '종료일이 시작일보다 빨라요';
    }
    if (by == Role.worker) return null; // 직원은 실제 조건을 그대로 적을 수 있다
    final min = LaborRules.of(max(c.startDate.year, now.year)).minWage;
    if (c.hourlyWage < min) return '시급이 최저임금 ${won(min)}원보다 낮아요';
    final need = Payroll.legalBreak(c.dailyMin);
    if (c.breakMin < need) return '이 근무시간에는 휴게시간이 $need분 이상 필요해요 (근로기준법 제54조)';
    if (c.weeklyMin > 52 * 60) return '1주 근무시간이 52시간을 넘어요';
    return null;
  }

  void addContract(
    Job j, {
    required DateTime startDate,
    DateTime? endDate,
    required int hourlyWage,
    required List<int> days,
    required int startMin,
    required int endMin,
    required int breakMin,
    required int weeklyOff,
    required int payDay,
    required String place,
    required String duties,
    required Insurance insurance,
    required bool fiveOrMore,
  }) {
    final r = role(j);
    final c = Contract(
      id: _id(),
      createdAt: now,
      by: r,
      startDate: startDate,
      endDate: endDate,
      hourlyWage: hourlyWage,
      days: [...days]..sort(),
      startMin: startMin,
      endMin: endMin,
      breakMin: breakMin,
      weeklyOff: weeklyOff,
      payDay: payDay,
      place: place.trim(),
      duties: duties.trim(),
      insurance: insurance,
      fiveOrMore: fiveOrMore,
    );
    final err = checkContract(c, r);
    if (err != null) throw WorkError(err);
    // 같은 기간을 다루는, 아직 답을 못 받은 제안은 새 제안으로 대신한다
    for (final old in j.contracts) {
      if (j.linked &&
          old.rejected == null &&
          !old.bothOk &&
          !old.startDate.isBefore(c.startDate)) {
        old.rejected = '새 버전으로 대체됨';
      }
    }
    c.setOk(r, now);
    j.contracts.add(c);
    _commit();
  }

  void answerContract(Job j, Contract c,
      {required bool accept, String reason = ''}) {
    final r = role(j);
    if (c.rejected != null || c.okOf(r) != null) {
      throw WorkError('이미 처리한 계약서예요');
    }
    if (accept) {
      final err = checkContract(c, r);
      if (err != null) throw WorkError(err);
      c.setOk(r, now);
    } else {
      c.rejected = reason.trim().isEmpty ? '사유 없음' : reason.trim();
    }
    _commit();
  }

  // ───────── 출퇴근 ─────────
  static const maxOpenHours = 16;

  /// 출퇴근 버튼을 누를 수 있는 사람: 직원, 또는 혼자 모드의 사장님(대신 기록)
  bool canClock(Job j) => role(j) == Role.worker || !j.linked;

  void clockIn(Job j) {
    if (!canClock(j)) throw WorkError('출근은 직원이 직접 기록해요');
    if (j.openShift != null) throw WorkError('이미 출근한 상태예요');
    if (j.workerId != null &&
        data.jobs.any(
            (o) => o != j && o.workerId == j.workerId && o.openShift != null)) {
      throw WorkError('다른 일터에서 아직 퇴근하지 않았어요');
    }
    final r = role(j);
    final t = _minute(now);
    _noOverlap(j, t, t.add(const Duration(minutes: 1)), null);
    final s = Shift(id: _id(), start: t, by: r)..setOk(r);
    s.log.add(LogLine(now, r, '출근 ${hm(t)}'));
    j.shifts.add(s);
    _commit();
  }

  void clockOut(Job j, {required int breakMin}) {
    if (!canClock(j)) throw WorkError('퇴근은 직원이 직접 기록해요');
    final s = j.openShift;
    if (s == null) throw WorkError('출근 기록이 없어요');
    if (s.request != null) throw WorkError('이 기록에 처리 중인 요청이 있어요');
    final t = _minute(now);
    final span = t.difference(s.start).inMinutes;
    if (span >= maxOpenHours * 60) {
      throw WorkError('출근한 지 $maxOpenHours시간이 넘었어요. 기록을 눌러 실제 퇴근 시간을 적어 주세요');
    }
    if (span < 1) throw WorkError('출근하고 1분이 지나야 퇴근할 수 있어요');
    if (breakMin < 0 || breakMin >= span) throw WorkError('휴게시간이 근무시간보다 길어요');
    s.end = t;
    s.breakMin = breakMin;
    s.log.add(LogLine(now, role(j), '퇴근 ${hm(t)} · 휴게 $breakMin분'));
    _commit();
  }

  DateTime _minute(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, t.minute);

  void _noOverlap(Job j, DateTime a, DateTime b, Shift? self) {
    for (final s in j.shifts) {
      if (s == self || s.status == ShiftStatus.voided || s.dayOff) continue;
      final e = s.end ?? now;
      if (a.isBefore(e) && b.isAfter(s.start)) {
        throw WorkError('${md(s.start)} ${hm(s.start)} 기록과 시간이 겹쳐요');
      }
    }
  }

  void _checkTimes(Job j, DateTime a, DateTime b, int breakMin, Shift? self) {
    if (!b.isAfter(a)) throw WorkError('퇴근 시간이 출근 시간보다 늦어야 해요');
    if (b.isAfter(now)) throw WorkError('아직 오지 않은 시간은 기록할 수 없어요');
    if (b.difference(a).inHours >= 24) {
      throw WorkError('한 번에 24시간 이상은 기록할 수 없어요');
    }
    if (breakMin < 0 || breakMin >= b.difference(a).inMinutes) {
      throw WorkError('휴게시간이 근무시간보다 길어요');
    }
    _noOverlap(j, a, b, self);
  }

  void _needReason(String s) {
    if (s.trim().isEmpty) throw WorkError('사유를 적어 주세요');
  }

  /// 빠뜨린 근무를 나중에 추가. 맞손 모드면 상대가 승인해야 급여에 들어간다.
  void addShift(Job j, DateTime a, DateTime b, int breakMin, String reason) {
    final r = role(j);
    _needReason(reason);
    _checkTimes(j, a, b, breakMin, null);
    final s = Shift(
      id: _id(),
      start: a,
      end: b,
      breakMin: breakMin,
      by: r,
      status: j.linked ? ShiftStatus.proposed : ShiftStatus.active,
    )..setOk(r);
    s.log.add(LogLine(
        now, r, '직접 추가 ${hm(a)}~${hm(b)} · 휴게 $breakMin분 (${reason.trim()})'));
    j.shifts.add(s);
    _commit();
  }

  /// 쉬기로 한 날 (매장 휴무·휴가). 개근 판단에서 빼 준다.
  void addDayOff(Job j, DateTime day, String reason) {
    final r = role(j);
    _needReason(reason);
    final d = DateTime(day.year, day.month, day.day);
    if (j.shifts.any((s) => s.status != ShiftStatus.voided && s.day == d)) {
      throw WorkError('그날 기록이 이미 있어요');
    }
    final s = Shift(
      id: _id(),
      start: d,
      dayOff: true,
      by: r,
      status: j.linked ? ShiftStatus.proposed : ShiftStatus.active,
    )..setOk(r);
    s.log.add(LogLine(now, r, '쉬는 날 (${reason.trim()})'));
    j.shifts.add(s);
    _commit();
  }

  /// 시간 수정 또는 취소. 맞손 모드는 상대가 승인해야 바뀌고, 혼자 모드는 바로 바뀌되 이력이 남는다.
  void editShift(Job j, Shift s,
      {DateTime? start,
      DateTime? end,
      int? breakMin,
      bool remove = false,
      required String reason}) {
    final r = role(j);
    _needReason(reason);
    if (s.status != ShiftStatus.active) {
      throw WorkError('승인 전이거나 취소된 기록은 고칠 수 없어요');
    }
    if (s.request != null) throw WorkError('이미 처리 중인 요청이 있어요');
    final q = EditRequest(
      by: r,
      at: now,
      start: start ?? s.start,
      end: end ?? s.end,
      breakMin: breakMin ?? s.breakMin,
      remove: remove,
      reason: reason.trim(),
    );
    if (!remove) {
      if (s.dayOff) throw WorkError('쉬는 날은 취소만 할 수 있어요');
      if (q.end == null) throw WorkError('퇴근 시간을 골라 주세요');
      _checkTimes(j, q.start, q.end!, q.breakMin, s);
    }
    s.log.add(LogLine(now, r, '${j.linked ? '요청' : '변경'}: ${describe(q)}'));
    if (j.linked) {
      s.request = q;
    } else {
      _apply(s, q);
    }
    _commit();
  }

  String describe(EditRequest q) => q.remove
      ? '기록 취소 (${q.reason})'
      : '${md(q.start)} ${hm(q.start)}~${q.end == null ? '' : hm(q.end!)} · 휴게 ${q.breakMin}분 (${q.reason})';

  void _apply(Shift s, EditRequest q) {
    if (q.remove) {
      s.status = ShiftStatus.voided;
    } else {
      s.start = q.start;
      s.end = q.end;
      s.breakMin = q.breakMin;
    }
  }

  void answerShift(Job j, Shift s, bool accept) {
    final r = role(j);
    final from = s.waitingFrom;
    if (from == null) throw WorkError('처리할 요청이 없어요');
    if (from == r) throw WorkError('내가 보낸 요청은 상대가 답해야 해요');
    final q = s.request;
    if (accept) {
      if (q != null) {
        if (!q.remove) _checkTimes(j, q.start, q.end!, q.breakMin, s);
        _apply(s, q);
      } else {
        if (!s.dayOff) _checkTimes(j, s.start, s.end!, s.breakMin, s);
        s.status = ShiftStatus.active;
      }
      s.ownerOk = true;
      s.workerOk = true;
    } else if (q == null) {
      s.status = ShiftStatus.voided;
    }
    s.request = null;
    s.log.add(LogLine(now, r, accept ? '승인' : '거절'));
    _commit();
  }

  void withdraw(Job j, Shift s) {
    final r = role(j);
    if (s.waitingFrom != r) throw WorkError('내가 보낸 요청만 취소할 수 있어요');
    if (s.request == null) s.status = ShiftStatus.voided;
    s.request = null;
    s.log.add(LogLine(now, r, '요청 취소'));
    _commit();
  }

  /// 상대가 남겼고 내가 아직 확인하지 않은 근무
  List<Shift> unconfirmed(Job j, int y, int m) {
    final r = role(j);
    if (!j.linked) return [];
    return j.shifts
        .where((s) =>
            s.counted &&
            s.request == null &&
            !s.okOf(r) &&
            s.start.year == y &&
            s.start.month == m)
        .toList();
  }

  void confirmShifts(Job j, List<Shift> list) {
    final r = role(j);
    for (final s in list) {
      s.setOk(r);
      s.log.add(LogLine(now, r, '확인'));
    }
    _commit();
  }

  // ───────── 급여 ─────────
  PayCalc calc(Job j, int y, int m) => Payroll.calc(j, y, m, now: now);

  /// 이 달의 최신 명세서. 사장님 명세서가 우선이고, 직원이 혼자 적은 기록은 직원만 본다.
  Payslip? slip(Job j, int y, int m) {
    final all = j.slips.where((s) => s.year == y && s.month == m);
    final official = all.where((s) => s.by == Role.owner);
    if (official.isNotEmpty) return official.last;
    final mine = all.where((s) => s.by == Role.worker);
    return role(j) == Role.worker && mine.isNotEmpty ? mine.last : null;
  }

  /// 명세서를 만들 수 없는 이유 (없으면 null)
  String? slipBlocker(Job j, int y, int m) {
    if (DateTime(y, m).isAfter(now)) return '아직 오지 않은 달이에요';
    final c = j.current;
    if (c == null) return '먼저 계약서를 작성해 주세요';
    if (role(j) == Role.worker) return null;
    if (!j.confirmed(c)) return '직원이 계약서를 확인해야 해요';
    bool inMonth(Shift s) => s.start.year == y && s.start.month == m;
    if (j.shifts.any((s) =>
        s.waitingFrom != null &&
        s.status != ShiftStatus.voided &&
        inMonth(s))) {
      return '답하지 않은 출퇴근 요청이 있어요';
    }
    if (j.shifts.any((s) => s.open && inMonth(s))) return '퇴근하지 않은 기록이 있어요';
    if (unconfirmed(j, y, m).isNotEmpty) return '출퇴근 기록을 먼저 확인해 주세요';
    if (calc(j, y, m).minutes == 0) return '이 달의 근무 기록이 없어요';
    return null;
  }

  Payslip addSlip(
    Job j,
    int y,
    int m, {
    required int base,
    required int holiday,
    required int extra,
    required Map<String, int> deductions,
    int? received,
  }) {
    final r = role(j);
    final why = slipBlocker(j, y, m);
    if (why != null) throw WorkError(why);
    if ([base, holiday, extra, ...deductions.values, received ?? 0]
        .any((v) => v < 0)) {
      throw WorkError('금액은 0원 이상이어야 해요');
    }
    final c = calc(j, y, m);
    final con = j.current!;
    final last = DateTime(y, m + 2, 0).day;
    final s = Payslip(
      id: _id(),
      createdAt: now,
      by: r,
      year: y,
      month: m,
      payDate: DateTime(y, m + 1, min(con.payDay, last)),
      hourlyWage: c.hourlyWage == 0 ? con.hourlyWage : c.hourlyWage,
      weeklyMin: c.weeklyMin == 0 ? con.weeklyMin : c.weeklyMin,
      minutes: c.minutes,
      holidayWeeks: c.holidayWeeks,
      base: base,
      holiday: holiday,
      extra: extra,
      expectedExtra: c.extra,
      calcGross: c.gross,
      deductions: {
        for (final e in deductions.entries)
          if (e.value > 0) e.key: e.value,
      },
      lines: [...c.lines],
      received: received,
    );
    if (s.net < 0) throw WorkError('공제액이 지급액보다 커요');
    j.slips.add(s);
    _commit();
    return s;
  }

  void answerSlip(Job j, Payslip s,
      {required bool accept, String text = '', int? received}) {
    if (role(j) != Role.worker || s.by != Role.owner) {
      throw WorkError('직원만 답할 수 있어요');
    }
    if (!accept && text.trim().isEmpty) throw WorkError('무엇이 다른지 적어 주세요');
    s.status = accept ? SlipStatus.confirmed : SlipStatus.disputed;
    if (!accept) {
      s.dispute = text.trim();
      s.reply = null;
    }
    if (received != null) s.received = received;
    _commit();
  }

  void replySlip(Job j, Payslip s, String text) {
    if (role(j) != Role.owner) throw WorkError('사장님만 답할 수 있어요');
    if (text.trim().isEmpty) throw WorkError('답변을 적어 주세요');
    s.reply = text.trim();
    _commit();
  }

  // ───────── 할 일 ─────────
  List<Todo> get todos {
    final out = <Todo>[];
    for (final j in jobs) {
      final r = role(j);
      final tag = r == Role.owner ? j.workerName : j.shopName;
      if (j.current == null) out.add(Todo(j, '$tag: 근로계약서를 작성해 주세요', 1));
      for (final s in j.shifts) {
        if (s.open && now.difference(s.start).inHours >= maxOpenHours) {
          out.add(Todo(j, '$tag: ${md(s.start)} 퇴근 기록이 빠졌어요', 0,
              DateTime(s.start.year, s.start.month)));
        }
      }
      if (!j.linked) continue;
      if (j.contracts.any((c) => c.rejected == null && c.okOf(r) == null)) {
        out.add(Todo(j, '$tag: 확인할 계약서가 있어요', 1));
      }
      final reqs = j.shifts
          .where(
              (s) => s.status != ShiftStatus.voided && s.waitingFrom == r.other)
          .length;
      if (reqs > 0) out.add(Todo(j, '$tag: 출퇴근 요청 $reqs건에 답해 주세요', 0));
      final months = {for (final s in j.slips) (s.year, s.month)};
      for (final (y, m) in months) {
        final s = slip(j, y, m);
        if (s == null || s.by != Role.owner) continue;
        if (r == Role.worker && s.status == SlipStatus.sent) {
          out.add(Todo(j, '$tag: $m월 급여명세서가 왔어요', 2, DateTime(y, m)));
        }
        if (r == Role.owner &&
            s.status == SlipStatus.disputed &&
            s.reply == null) {
          out.add(Todo(j, '$tag: $m월 명세서에 이의가 있어요', 2, DateTime(y, m)));
        }
      }
    }
    return out;
  }

  // ───────── 시연용 ─────────
  static const _demoOwner = '김사장 (예시)';
  static const _demoShop = '행복마트24 (예시)';

  /// 사장님·직원 프로필과 지난달~어제까지의 기록을 넣는다
  void addDemo() {
    // Firebase 모드: 내 계정이 내 역할을 맡고, 상대만 예시 인물로 둔다
    final mine = shared ? (me ?? (throw WorkError('프로필을 먼저 만들어 주세요'))) : null;
    if (data.profiles.any((p) => p.name == _demoOwner) ||
        data.jobs.any((j) => j.shopName == _demoShop)) {
      throw WorkError('예시가 이미 있어요');
    }
    final owner = mine?.role == Role.owner
        ? mine!
        : Profile(id: _id(), name: _demoOwner, role: Role.owner);
    final worker = mine?.role == Role.worker
        ? mine!
        : Profile(id: _id(), name: '박알바 (예시)', role: Role.worker);
    if (!shared) data.profiles.addAll([owner, worker]);
    final t = now;
    final today = DateTime(t.year, t.month, t.day);
    final thisMonth = DateTime(t.year, t.month);
    final prev = DateTime(t.year, t.month - 1);
    final begin =
        DateTime(prev.year, prev.month, prev.day - (prev.weekday - 1));
    final j = Job(
      id: _id(),
      shopName: _demoShop,
      ownerName: owner.name,
      workerName: worker.name,
      ownerId: owner.id,
      workerId: worker.id,
    );
    j.contracts.add(Contract(
      id: _id(),
      createdAt: begin,
      by: Role.owner,
      startDate: begin,
      hourlyWage: LaborRules.of(t.year).minWage,
      days: [1, 2, 3, 4, 5],
      startMin: 17 * 60,
      endMin: 22 * 60 + 30,
      breakMin: 30,
      weeklyOff: 7,
      payDay: 10,
      place: '행복마트24 역삼점',
      duties: '계산, 상품 진열',
      insurance: Insurance.four,
      fiveOrMore: false,
      ownerOk: begin,
      workerOk: begin,
    ));
    for (var d = begin;
        d.isBefore(today);
        d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.weekday > 5) continue;
      final a = DateTime(d.year, d.month, d.day, 17);
      final b = DateTime(d.year, d.month, d.day, 22, 30);
      j.shifts.add(Shift(
        id: _id(),
        start: a,
        end: b,
        breakMin: 30,
        by: Role.worker,
        workerOk: true,
        ownerOk: d.isBefore(thisMonth),
        log: [
          LogLine(a, Role.worker, '출근 17:00'),
          LogLine(b, Role.worker, '퇴근 22:30 · 휴게 30분')
        ],
      ));
    }
    data.jobs.add(j);
    if (!shared) data.currentId = owner.id;
    _commit();
  }
}
