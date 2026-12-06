import 'package:payguard/models/pay_models.dart' show toInt;

/// 화면에 그대로 보여줄 수 있는 오류. 규칙에 어긋나면 ViewModel이 던지고 화면은 tryDo()로 SnackBar에 띄운다.
class WorkError implements Exception {
  WorkError(this.message);
  final String message;
  @override
  String toString() => message;
}

enum Role { owner, worker }

extension RoleText on Role {
  String get label => this == Role.owner ? '사장님' : '직원';
  Role get other => this == Role.owner ? Role.worker : Role.owner;
}

T _enum<T extends Enum>(List<T> values, Object? name, T or) =>
    values.firstWhere((v) => v.name == name, orElse: () => or);
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) => [
      for (final e in (v as List?) ?? const [])
        f((e as Map).cast<String, dynamic>())
    ];

/// 이 폰을 쓰는 사람
class Profile {
  Profile({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final Role role;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role.name};
  static Profile fromJson(Map<String, dynamic> j) => Profile(
      id: j['id'] as String,
      name: j['name'] as String,
      role: _enum(Role.values, j['role'], Role.worker));
}

/// 사회보험 처리 방식
enum Insurance { four, employment, none }

extension InsuranceText on Insurance {
  String get label => switch (this) {
        Insurance.four => '4대보험',
        Insurance.employment => '고용보험만',
        Insurance.none => '공제 없음',
      };
}

/// 근로계약서 한 버전. 고치면 새 버전이 생기고 예전 버전은 남는다.
class Contract {
  Contract({
    required this.id,
    required this.createdAt,
    required this.by,
    required this.startDate,
    this.endDate,
    required this.hourlyWage,
    required this.days,
    required this.startMin,
    required this.endMin,
    required this.breakMin,
    required this.weeklyOff,
    required this.payDay,
    required this.place,
    required this.duties,
    required this.insurance,
    required this.fiveOrMore,
    this.ownerOk,
    this.workerOk,
    this.rejected,
  });

  final String id;
  final DateTime createdAt;
  final Role by;
  final DateTime startDate;
  final DateTime? endDate;
  final int hourlyWage;
  final List<int> days; // 근무 요일 (월=1 … 일=7)
  final int startMin; // 자정부터 분
  final int endMin;
  final int breakMin;
  final int weeklyOff; // 주휴일 요일
  final int payDay;
  final String place;
  final String duties;
  final Insurance insurance;
  final bool fiveOrMore; // 상시근로자 5인 이상 (연장·야간 가산 적용)
  DateTime? ownerOk;
  DateTime? workerOk;
  String? rejected; // 거절 사유

  /// 시작~종료 (자정을 넘기면 다음 날)
  int get spanMin =>
      endMin > startMin ? endMin - startMin : endMin + 1440 - startMin;
  int get dailyMin => spanMin - breakMin;
  int get weeklyMin => dailyMin * days.length;

  DateTime? okOf(Role r) => r == Role.owner ? ownerOk : workerOk;
  void setOk(Role r, DateTime t) {
    if (r == Role.owner) {
      ownerOk = t;
    } else {
      workerOk = t;
    }
  }

  bool get bothOk => ownerOk != null && workerOk != null;

  /// 다른 폰에서 바뀐 값을 같은 객체에 반영한다 (화면이 잡고 있는 참조를 살리기 위해)
  void mergeFrom(Contract o) {
    ownerOk = o.ownerOk;
    workerOk = o.workerOk;
    rejected = o.rejected;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'by': by.name,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate?.toIso8601String(),
        'hourlyWage': hourlyWage,
        'days': days,
        'startMin': startMin,
        'endMin': endMin,
        'breakMin': breakMin,
        'weeklyOff': weeklyOff,
        'payDay': payDay,
        'place': place,
        'duties': duties,
        'insurance': insurance.name,
        'fiveOrMore': fiveOrMore,
        'ownerOk': ownerOk?.toIso8601String(),
        'workerOk': workerOk?.toIso8601String(),
        'rejected': rejected,
      };

  static Contract fromJson(Map<String, dynamic> j) => Contract(
        id: j['id'] as String,
        createdAt: _date(j['createdAt'])!,
        by: _enum(Role.values, j['by'], Role.owner),
        startDate: _date(j['startDate'])!,
        endDate: _date(j['endDate']),
        hourlyWage: toInt(j['hourlyWage'])!,
        days: ((j['days'] as List?) ?? const []).map((e) => toInt(e)!).toList(),
        startMin: toInt(j['startMin'])!,
        endMin: toInt(j['endMin'])!,
        breakMin: toInt(j['breakMin']) ?? 0,
        weeklyOff: toInt(j['weeklyOff']) ?? 7,
        payDay: toInt(j['payDay']) ?? 10,
        place: j['place'] as String? ?? '',
        duties: j['duties'] as String? ?? '',
        insurance: _enum(Insurance.values, j['insurance'], Insurance.none),
        fiveOrMore: j['fiveOrMore'] as bool? ?? false,
        ownerOk: _date(j['ownerOk']),
        workerOk: _date(j['workerOk']),
        rejected: j['rejected'] as String?,
      );
}

/// 기록 변경 이력 한 줄. 지우거나 고치지 않는다.
class LogLine {
  LogLine(this.at, this.by, this.text);
  final DateTime at;
  final Role by;
  final String text;

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'by': by.name, 'text': text};
  static LogLine fromJson(Map<String, dynamic> j) => LogLine(_date(j['at'])!,
      _enum(Role.values, j['by'], Role.worker), j['text'] as String);
}

/// 상대의 승인을 기다리는 수정 요청
class EditRequest {
  EditRequest({
    required this.by,
    required this.at,
    required this.start,
    this.end,
    this.breakMin = 0,
    this.remove = false,
    required this.reason,
  });
  final Role by;
  final DateTime at;
  final DateTime start;
  final DateTime? end;
  final int breakMin;
  final bool remove;
  final String reason;

  Map<String, dynamic> toJson() => {
        'by': by.name,
        'at': at.toIso8601String(),
        'start': start.toIso8601String(),
        'end': end?.toIso8601String(),
        'breakMin': breakMin,
        'remove': remove,
        'reason': reason,
      };
  static EditRequest fromJson(Map<String, dynamic> j) => EditRequest(
        by: _enum(Role.values, j['by'], Role.worker),
        at: _date(j['at'])!,
        start: _date(j['start'])!,
        end: _date(j['end']),
        breakMin: toInt(j['breakMin']) ?? 0,
        remove: j['remove'] as bool? ?? false,
        reason: j['reason'] as String? ?? '',
      );
}

/// proposed: 승인 전이라 급여에 안 들어감, voided: 취소됨(이력은 남음)
enum ShiftStatus { active, proposed, voided }

/// 출퇴근 한 번. dayOff면 근무가 아니라 "쉬기로 한 날"(개근 판단에서 제외)
class Shift {
  Shift({
    required this.id,
    required this.start,
    this.end,
    this.breakMin = 0,
    this.dayOff = false,
    this.status = ShiftStatus.active,
    required this.by,
    this.ownerOk = false,
    this.workerOk = false,
    this.request,
    List<LogLine>? log,
  }) : log = log ?? [];

  final String id;
  DateTime start;
  DateTime? end;
  int breakMin;
  final bool dayOff;
  ShiftStatus status;
  final Role by;
  bool ownerOk;
  bool workerOk;
  EditRequest? request;
  final List<LogLine> log;

  void mergeFrom(Shift o) {
    start = o.start;
    end = o.end;
    breakMin = o.breakMin;
    status = o.status;
    ownerOk = o.ownerOk;
    workerOk = o.workerOk;
    request = o.request;
    log
      ..clear()
      ..addAll(o.log);
  }

  bool get open => status == ShiftStatus.active && !dayOff && end == null;
  bool get counted => status == ShiftStatus.active && !dayOff && end != null;
  DateTime get day => DateTime(start.year, start.month, start.day);
  int get netMin => end == null
      ? 0
      : (end!.difference(start).inMinutes - breakMin).clamp(0, 1440).toInt();
  bool okOf(Role r) => r == Role.owner ? ownerOk : workerOk;
  void setOk(Role r) {
    if (r == Role.owner) {
      ownerOk = true;
    } else {
      workerOk = true;
    }
  }

  /// 상대의 답을 기다리는 요청을 낸 쪽 (없으면 null)
  Role? get waitingFrom =>
      request?.by ?? (status == ShiftStatus.proposed ? by : null);

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start.toIso8601String(),
        'end': end?.toIso8601String(),
        'breakMin': breakMin,
        'dayOff': dayOff,
        'status': status.name,
        'by': by.name,
        'ownerOk': ownerOk,
        'workerOk': workerOk,
        'request': request?.toJson(),
        'log': log.map((l) => l.toJson()).toList(),
      };
  static Shift fromJson(Map<String, dynamic> j) => Shift(
        id: j['id'] as String,
        start: _date(j['start'])!,
        end: _date(j['end']),
        breakMin: toInt(j['breakMin']) ?? 0,
        dayOff: j['dayOff'] as bool? ?? false,
        status: _enum(ShiftStatus.values, j['status'], ShiftStatus.active),
        by: _enum(Role.values, j['by'], Role.worker),
        ownerOk: j['ownerOk'] as bool? ?? false,
        workerOk: j['workerOk'] as bool? ?? false,
        request: j['request'] == null
            ? null
            : EditRequest.fromJson(
                (j['request'] as Map).cast<String, dynamic>()),
        log: _list(j['log'], LogLine.fromJson),
      );
}

enum SlipStatus { sent, confirmed, disputed }

/// 급여명세서. by가 worker면 직원이 혼자 적은 "받은 급여" 기록이다.
class Payslip {
  Payslip({
    required this.id,
    required this.createdAt,
    required this.by,
    required this.year,
    required this.month,
    required this.payDate,
    required this.hourlyWage,
    required this.weeklyMin,
    required this.minutes,
    required this.holidayWeeks,
    required this.base,
    required this.holiday,
    required this.extra,
    required this.expectedExtra,
    required this.calcGross,
    required this.deductions,
    required this.lines,
    this.received,
    this.status = SlipStatus.sent,
    this.dispute,
    this.reply,
  });

  static const deductionNames = {
    'pension': '국민연금',
    'health': '건강보험',
    'ltc': '장기요양보험',
    'employment': '고용보험',
    'incomeTax': '소득세',
    'localTax': '지방소득세',
    'bizTax': '3.3% 사업소득세',
  };

  final String id;
  final DateTime createdAt;
  final Role by;
  final int year;
  final int month;
  final DateTime payDate;
  final int hourlyWage;
  final int weeklyMin;
  final int minutes;
  final int holidayWeeks;
  final int base;
  final int holiday;
  final int extra; // 연장·야간 가산
  final int expectedExtra;
  final int calcGross; // 만들 당시 기록으로 계산한 총액
  final Map<String, int> deductions;
  final List<String> lines; // 계산 방법
  int? received; // 실제 입금액
  SlipStatus status;
  String? dispute;
  String? reply;

  void mergeFrom(Payslip o) {
    received = o.received;
    status = o.status;
    dispute = o.dispute;
    reply = o.reply;
  }

  int get gross => base + holiday + extra;
  int get deducted => deductions.values.fold(0, (a, b) => a + b);
  int get net => gross - deducted;

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'by': by.name,
        'year': year,
        'month': month,
        'payDate': payDate.toIso8601String(),
        'hourlyWage': hourlyWage,
        'weeklyMin': weeklyMin,
        'minutes': minutes,
        'holidayWeeks': holidayWeeks,
        'base': base,
        'holiday': holiday,
        'extra': extra,
        'expectedExtra': expectedExtra,
        'calcGross': calcGross,
        'deductions': deductions,
        'lines': lines,
        'received': received,
        'status': status.name,
        'dispute': dispute,
        'reply': reply,
      };
  static Payslip fromJson(Map<String, dynamic> j) => Payslip(
        id: j['id'] as String,
        createdAt: _date(j['createdAt'])!,
        by: _enum(Role.values, j['by'], Role.owner),
        year: toInt(j['year'])!,
        month: toInt(j['month'])!,
        payDate: _date(j['payDate'])!,
        hourlyWage: toInt(j['hourlyWage'])!,
        weeklyMin: toInt(j['weeklyMin']) ?? 0,
        minutes: toInt(j['minutes']) ?? 0,
        holidayWeeks: toInt(j['holidayWeeks']) ?? 0,
        base: toInt(j['base']) ?? 0,
        holiday: toInt(j['holiday']) ?? 0,
        extra: toInt(j['extra']) ?? 0,
        expectedExtra: toInt(j['expectedExtra']) ?? 0,
        calcGross: toInt(j['calcGross']) ?? 0,
        deductions: {
          for (final e in ((j['deductions'] as Map?) ?? const {}).entries)
            '${e.key}': toInt(e.value) ?? 0,
        },
        lines: ((j['lines'] as List?) ?? const []).cast<String>(),
        received: toInt(j['received']),
        status: _enum(SlipStatus.values, j['status'], SlipStatus.sent),
        dispute: j['dispute'] as String?,
        reply: j['reply'] as String?,
      );
}

/// 일터(사장님 한 명 - 직원 한 명의 근로관계).
/// 한쪽만 있으면 개인 모드, 둘 다 연결되면 그룹 모드.
class Job {
  Job({
    required this.id,
    required this.shopName,
    required this.ownerName,
    required this.workerName,
    this.ownerId,
    this.workerId,
    this.inviteCode,
    List<Contract>? contracts,
    List<Shift>? shifts,
    List<Payslip>? slips,
  })  : contracts = contracts ?? [],
        shifts = shifts ?? [],
        slips = slips ?? [];

  final String id;
  String shopName;
  String ownerName;
  String workerName;
  String? ownerId;
  String? workerId;
  String? inviteCode; // 상대를 기다리는 동안만 있음
  final List<Contract> contracts; // 만든 순서
  final List<Shift> shifts;
  final List<Payslip> slips; // 만든 순서

  /// 다른 폰에서 받은 일터로 갱신. 같은 id의 계약·기록·명세서는 객체를 그대로 두고 값만 바꾼다.
  void mergeFrom(Job o) {
    shopName = o.shopName;
    ownerName = o.ownerName;
    workerName = o.workerName;
    ownerId = o.ownerId;
    workerId = o.workerId;
    inviteCode = o.inviteCode;
    _mergeList(contracts, o.contracts, (e) => e.id, (a, b) => a.mergeFrom(b));
    _mergeList(shifts, o.shifts, (e) => e.id, (a, b) => a.mergeFrom(b));
    _mergeList(slips, o.slips, (e) => e.id, (a, b) => a.mergeFrom(b));
  }

  static void _mergeList<T>(List<T> mine, List<T> theirs, String Function(T) id,
      void Function(T, T) merge) {
    final old = {for (final e in mine) id(e): e};
    final next = <T>[];
    for (final e in theirs) {
      final keep = old[id(e)];
      if (keep == null) {
        next.add(e);
      } else {
        merge(keep, e);
        next.add(keep);
      }
    }
    mine
      ..clear()
      ..addAll(next);
  }

  bool get linked => ownerId != null && workerId != null;
  String get modeLabel =>
      linked ? '그룹 모드' : (inviteCode != null ? '초대 대기' : '개인 모드');
  Role? roleOf(String id) =>
      ownerId == id ? Role.owner : (workerId == id ? Role.worker : null);

  bool confirmed(Contract c) =>
      c.rejected == null &&
      (linked ? c.bothOk : (c.ownerOk ?? c.workerOk) != null);

  Contract? get current {
    final ok = contracts.where(confirmed).toList();
    if (ok.isNotEmpty) return ok.last;
    final live = contracts.where((c) => c.rejected == null).toList();
    return live.isEmpty ? null : live.last;
  }

  /// 그날 적용되는 계약. 확정본이 없으면 확인 전 계약을 임시로 쓴다.
  Contract? contractOn(DateTime day) {
    bool covers(Contract c) =>
        !c.startDate.isAfter(day) &&
        (c.endDate == null || !c.endDate!.isBefore(day));
    final live =
        contracts.where((c) => c.rejected == null && covers(c)).toList();
    final ok = live.where(confirmed).toList();
    if (ok.isNotEmpty) return ok.last;
    return live.isEmpty ? null : live.last;
  }

  Shift? get openShift {
    for (final s in shifts) {
      if (s.open) return s;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shopName': shopName,
        'ownerName': ownerName,
        'workerName': workerName,
        'ownerId': ownerId,
        'workerId': workerId,
        'inviteCode': inviteCode,
        'contracts': contracts.map((e) => e.toJson()).toList(),
        'shifts': shifts.map((e) => e.toJson()).toList(),
        'slips': slips.map((e) => e.toJson()).toList(),
      };
  static Job fromJson(Map<String, dynamic> j) => Job(
        id: j['id'] as String,
        shopName: j['shopName'] as String? ?? '',
        ownerName: j['ownerName'] as String? ?? '',
        workerName: j['workerName'] as String? ?? '',
        ownerId: j['ownerId'] as String?,
        workerId: j['workerId'] as String?,
        inviteCode: j['inviteCode'] as String?,
        contracts: _list(j['contracts'], Contract.fromJson),
        shifts: _list(j['shifts'], Shift.fromJson),
        slips: _list(j['slips'], Payslip.fromJson),
      );
}

class WorkData {
  WorkData({List<Profile>? profiles, List<Job>? jobs, this.currentId})
      : profiles = profiles ?? [],
        jobs = jobs ?? [];
  final List<Profile> profiles;
  final List<Job> jobs;
  String? currentId;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'currentId': currentId,
        'profiles': profiles.map((e) => e.toJson()).toList(),
        'jobs': jobs.map((e) => e.toJson()).toList(),
      };
  static WorkData fromJson(Map<String, dynamic> j) => WorkData(
        currentId: j['currentId'] as String?,
        profiles: _list(j['profiles'], Profile.fromJson),
        jobs: _list(j['jobs'], Job.fromJson),
      );
}

// ───────── 표시용 ─────────
const weekdayNames = ['', '월', '화', '수', '목', '금', '토', '일'];
String _two(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}.${_two(d.month)}.${_two(d.day)}';
String md(DateTime d) => '${d.month}/${d.day}(${weekdayNames[d.weekday]})';
String hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String minToClock(int m) => '${_two((m ~/ 60) % 24)}:${_two(m % 60)}';
String durationText(int m) =>
    m % 60 == 0 ? '${m ~/ 60}시간' : (m < 60 ? '$m분' : '${m ~/ 60}시간 ${m % 60}분');
