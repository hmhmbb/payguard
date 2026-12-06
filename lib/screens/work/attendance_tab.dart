import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/logic/payroll.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/widgets/common.dart';

/// 출근·퇴근 버튼 (홈과 일터 화면에서 같이 쓴다)
class ClockPanel extends StatelessWidget {
  const ClockPanel({super.key, required this.job});
  final Job job;

  Future<void> _out(BuildContext context, Shift s) async {
    final work = context.read<WorkViewModel>();
    final span = work.now.difference(s.start).inMinutes;
    final planned = job.contractOn(s.day)?.breakMin ?? 0;
    final need = Payroll.legalBreak(span);
    final suggest = span < 240 ? 0 : (planned > need ? planned : need);
    final text = await askText(context, '퇴근할까요?', '실제로 쉰 시간(분)',
        number: true, initial: '$suggest');
    if (text == null || !context.mounted) return;
    final b = int.tryParse(text.trim().isEmpty ? '0' : text.trim());
    if (b == null) return snack(context, '쉰 시간을 숫자로 적어 주세요');
    tryDo(context, () => work.clockOut(job, breakMin: b),
        done: '퇴근했어요. 수고했어요!');
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final s = job.openShift;
    final status =
        s == null ? '지금은 근무 중이 아니에요' : '${md(s.start)} ${hm(s.start)} 출근';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.circle, size: 10, color: s == null ? C.muted : C.ok),
        const SizedBox(width: 8),
        Expanded(
            child: Text(status,
                style: TextStyle(
                    color: s == null ? C.muted : C.ok,
                    fontWeight: FontWeight.w700))),
      ]),
      if (work.canClock(job)) ...[
        const SizedBox(height: 12),
        BigButton(
          label: s == null ? '출근하기' : '퇴근하기',
          icon: s == null ? Icons.login_rounded : Icons.logout_rounded,
          outlined: s != null,
          onPressed: () => s == null
              ? tryDo(context, () => work.clockIn(job), done: '출근을 기록했어요')
              : _out(context, s),
        ),
      ],
    ]);
  }
}

class AttendanceTab extends StatefulWidget {
  const AttendanceTab({super.key, required this.job, this.month});
  final Job job;
  final DateTime? month;

  @override
  State<AttendanceTab> createState() => _AttendanceTabState();
}

class _AttendanceTabState extends State<AttendanceTab> {
  WorkViewModel get work => context.read<WorkViewModel>();
  late DateTime month = widget.month ?? DateTime(work.now.year, work.now.month);

  Job get job => widget.job;

  @override
  Widget build(BuildContext context) {
    final me = work.role(job);
    final list = job.shifts
        .where((s) =>
            (s.start.year == month.year && s.start.month == month.month) ||
            (s.waitingFrom != null && s.status != ShiftStatus.voided))
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    final todo = work.unconfirmed(job, month.year, month.month);
    final total = list
        .where((s) =>
            s.counted &&
            s.start.year == month.year &&
            s.start.month == month.month)
        .fold<int>(0, (a, s) => a + s.netMin);
    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Box(child: ClockPanel(job: job)),
          const SizedBox(height: 10),
          MonthBar(month: month, onChanged: (m) => setState(() => month = m)),
          Row(children: [
            Expanded(
                child: Text('총 ${durationText(total)}',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            TextButton.icon(
              onPressed: () => _open(context, ShiftForm(job: job)),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('빠진 기록 추가'),
            ),
          ]),
          if (todo.isNotEmpty && me == Role.owner) ...[
            BigButton(
              label: '출퇴근 ${todo.length}건 모두 확인',
              icon: Icons.done_all_rounded,
              onPressed: () async {
                final ok = await confirmDialog(
                    context, '모두 확인할까요?', '아래 기록이 실제 근무와 맞는지 먼저 살펴봐 주세요.');
                if (!ok || !context.mounted) return;
                tryDo(context, () => work.confirmShifts(job, todo),
                    done: '확인했어요');
              },
            ),
            const SizedBox(height: 10),
          ],
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('이 달의 기록이 없어요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: C.muted)),
            ),
          for (final s in list)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _row(context, s, me)),
        ]);
  }

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget _row(BuildContext context, Shift s, Role me) {
    final waiting = s.status == ShiftStatus.voided ? null : s.waitingFrom;
    final (String text, Color color) = switch (s.status) {
      ShiftStatus.voided => ('취소됨', C.muted),
      _ when waiting == me => ('상대 답 대기', C.warn),
      _ when waiting != null => ('답 필요', C.danger),
      _ when s.open => ('근무 중', C.ok),
      _ when job.linked && s.ownerOk && s.workerOk => ('서로 확인', C.ok),
      _ when job.linked => ('확인 전', C.accent),
      _ => ('내 기록', C.accent),
    };
    final time = s.dayOff
        ? '쉬는 날'
        : '${hm(s.start)} ~ ${s.end == null ? '' : hm(s.end!)}';
    return Box(
      padding: const EdgeInsets.all(14),
      onTap: () => _open(context, ShiftPage(job: job, shift: s)),
      child: Row(children: [
        SizedBox(
            width: 72,
            child: Text(md(s.start), style: const TextStyle(color: C.muted))),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(time,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    decoration: s.status == ShiftStatus.voided
                        ? TextDecoration.lineThrough
                        : null)),
            if (s.end != null)
              Text('${durationText(s.netMin)} · 휴게 ${s.breakMin}분',
                  style: const TextStyle(fontSize: 12, color: C.muted)),
          ]),
        ),
        Tag(text, color: color),
      ]),
    );
  }
}

/// 기록 하나: 요청 답하기, 수정, 이력
class ShiftPage extends StatelessWidget {
  const ShiftPage({super.key, required this.job, required this.shift});
  final Job job;
  final Shift shift;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final s = shift;
    final me = work.role(job);
    final voided = s.status == ShiftStatus.voided;
    final waiting = voided ? null : s.waitingFrom;
    return Scaffold(
      appBar: AppBar(title: Text(md(s.start))),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Box(
              child: Column(children: [
                if (s.dayOff)
                  KeyValue('종류', voided ? '쉬는 날 (취소됨)' : '쉬는 날')
                else ...[
                  KeyValue('출근', hm(s.start)),
                  KeyValue('퇴근',
                      s.end == null ? '-' : '${md(s.end!)} ${hm(s.end!)}'),
                  KeyValue('휴게', '${s.breakMin}분'),
                  KeyValue('근무시간', durationText(s.netMin), bold: true),
                ],
                if (job.linked)
                  KeyValue('확인',
                      '사장님 ${s.ownerOk ? '✓' : '-'} · 직원 ${s.workerOk ? '✓' : '-'}'),
              ]),
            ),
            const SizedBox(height: 12),
            if (waiting != null) ...[
              Notice(s.request == null
                  ? '${waiting.label}이 추가한 기록이에요. 승인해야 급여에 들어가요.'
                  : '${waiting.label} 요청: ${work.describe(s.request!)}'),
              if (waiting == me)
                BigButton(
                    label: '요청 취소',
                    outlined: true,
                    onPressed: () =>
                        tryDo(context, () => work.withdraw(job, s)))
              else
                Row(children: [
                  Expanded(
                      child: BigButton(
                          label: '거절',
                          outlined: true,
                          onPressed: () => tryDo(
                              context, () => work.answerShift(job, s, false),
                              done: '거절했어요'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: BigButton(
                          label: '승인',
                          onPressed: () => tryDo(
                              context, () => work.answerShift(job, s, true),
                              done: '승인했어요'))),
                ]),
            ] else if (!voided) ...[
              if (job.linked && s.counted && !s.okOf(me)) ...[
                BigButton(
                    label: '맞아요, 확인',
                    onPressed: () =>
                        tryDo(context, () => work.confirmShifts(job, [s]))),
                const SizedBox(height: 10),
              ],
              if (!s.dayOff)
                BigButton(
                  label: job.linked ? '수정 요청' : '시간 고치기',
                  icon: Icons.edit_rounded,
                  outlined: true,
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ShiftForm(job: job, shift: s))),
                ),
              TextButton(
                onPressed: () async {
                  final why = await askText(context, '이 기록을 취소할까요?', '사유');
                  if (why == null || !context.mounted) return;
                  tryDo(context,
                      () => work.editShift(job, s, remove: true, reason: why));
                },
                child: Text(job.linked ? '취소 요청' : '기록 취소',
                    style: const TextStyle(color: C.danger)),
              ),
            ],
            const SectionTitle('변경 이력'),
            for (final l in s.log)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                    '${ymd(l.at)} ${hm(l.at)} · ${l.by.label} · ${l.text}',
                    style: const TextStyle(
                        fontSize: 13, color: C.muted, height: 1.45)),
              ),
          ]),
    );
  }
}

/// 근무 추가·수정, 쉬는 날 추가
class ShiftForm extends StatefulWidget {
  const ShiftForm({super.key, required this.job, this.shift});
  final Job job;
  final Shift? shift;

  @override
  State<ShiftForm> createState() => _ShiftFormState();
}

class _ShiftFormState extends State<ShiftForm> {
  WorkViewModel get work => context.read<WorkViewModel>();
  late DateTime day;
  late int startMin;
  late int endMin;
  late final TextEditingController _break;
  final _reason = TextEditingController();
  bool dayOff = false;

  @override
  void initState() {
    super.initState();
    final s = widget.shift;
    final now = work.now;
    day = s?.day ?? DateTime(now.year, now.month, now.day);
    final c = widget.job.contractOn(day) ?? widget.job.current;
    startMin =
        s == null ? (c?.startMin ?? 540) : s.start.hour * 60 + s.start.minute;
    endMin = s?.end == null
        ? (c?.endMin ?? 1080)
        : s!.end!.hour * 60 + s.end!.minute;
    _break = TextEditingController(
        text: '${s?.end == null ? (c?.breakMin ?? 0) : s!.breakMin}');
  }

  @override
  void dispose() {
    _break.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _save() {
    final ok = tryDo(context, () {
      if (dayOff) return work.addDayOff(widget.job, day, _reason.text);
      final b = int.tryParse(_break.text.trim()) ??
          (throw WorkError('휴게시간을 숫자로 적어 주세요'));
      final a = DateTime(day.year, day.month, day.day, 0, startMin);
      final e = DateTime(day.year, day.month,
          day.day + (endMin <= startMin ? 1 : 0), 0, endMin);
      if (widget.shift == null) {
        work.addShift(widget.job, a, e, b, _reason.text);
      } else {
        work.editShift(widget.job, widget.shift!,
            start: a, end: e, breakMin: b, reason: _reason.text);
      }
    }, done: widget.job.linked ? '상대에게 승인을 요청했어요' : '저장했어요');
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final adding = widget.shift == null;
    return Scaffold(
      appBar: AppBar(title: Text(adding ? '기록 추가' : '시간 수정')),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            if (adding) ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('근무')),
                  ButtonSegment(value: true, label: Text('쉬는 날')),
                ],
                selected: {dayOff},
                onSelectionChanged: (v) => setState(() => dayOff = v.first),
              ),
              const SizedBox(height: 14),
            ],
            if (dayOff)
              const Notice('매장 휴무나 휴가처럼 쉬기로 한 날은 주휴수당 개근 판단에서 빠져요.',
                  color: C.accent),
            PickBox(
              label: '날짜',
              value: ymd(day),
              onTap: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2020),
                    lastDate: work.now.add(const Duration(days: 365)));
                if (d != null) setState(() => day = d);
              },
            ),
            if (!dayOff) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: PickBox(
                    label: '출근',
                    value: minToClock(startMin),
                    onTap: () async {
                      final m = await pickMinutes(context, startMin);
                      if (m != null) setState(() => startMin = m);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickBox(
                    label: endMin <= startMin ? '퇴근 (다음 날)' : '퇴근',
                    value: minToClock(endMin),
                    onTap: () async {
                      final m = await pickMinutes(context, endMin);
                      if (m != null) setState(() => endMin = m);
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(
                  controller: _break,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: '휴게시간', suffixText: '분')),
            ],
            const SizedBox(height: 10),
            TextField(
                controller: _reason,
                decoration:
                    const InputDecoration(labelText: '사유 (예: 퇴근 버튼을 못 눌렀어요)')),
            const SizedBox(height: 20),
            BigButton(
                label: widget.job.linked ? '승인 요청하기' : '저장', onPressed: _save),
          ]),
    );
  }
}
