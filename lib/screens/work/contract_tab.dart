import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/pay_models.dart' show toInt, won;
import 'package:payguard/models/labor_rules.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/services/work_pdf.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/widgets/common.dart';

class ContractTab extends StatelessWidget {
  const ContractTab({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final me = work.role(job);
    final all = job.contracts.reversed.toList();
    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          if (!job.linked)
            Notice(
                me == Role.worker
                    ? '혼자 적은 근로조건은 내 기록용이에요. 사장님이 서명한 계약서를 대신하지 않아요.'
                    : '직원이 확인하지 않은 계약서예요. PDF로 출력해 서명받고 한 부를 직원에게 주세요.',
                color: C.accent),
          if (all.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('아직 계약서가 없어요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: C.muted)),
            ),
          for (final c in all)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _card(context, c, me)),
          BigButton(
            label: all.isEmpty
                ? (me == Role.owner ? '계약서 작성' : '근로조건 적기')
                : '새 버전 만들기',
            icon: Icons.edit_document,
            outlined: all.isNotEmpty,
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => ContractForm(job: job))),
          ),
        ]);
  }

  Widget _card(BuildContext context, Contract c, Role me) {
    final work = context.read<WorkViewModel>();
    final mineToAnswer = job.linked && c.rejected == null && c.okOf(me) == null;
    final (String text, Color color) = c.rejected != null
        ? ('효력 없음', C.muted)
        : !job.linked
            ? ('혼자 작성', C.accent)
            : c.bothOk
                ? ('서로 확인', C.ok)
                : (mineToAnswer ? ('확인 필요', C.danger) : ('상대 확인 대기', C.warn));
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(
                  '${ymd(c.startDate)}부터${c.endDate == null ? '' : ' ${ymd(c.endDate!)}까지'}',
                  style: const TextStyle(fontWeight: FontWeight.w800))),
          Tag(text, color: color),
        ]),
        const SizedBox(height: 8),
        KeyValue('시급', '${won(c.hourlyWage)}원', bold: true),
        KeyValue('근무',
            '${c.days.map((d) => weekdayNames[d]).join('·')} ${minToClock(c.startMin)}~${minToClock(c.endMin)}'),
        KeyValue('휴게 / 주 근무', '${c.breakMin}분 / ${durationText(c.weeklyMin)}'),
        KeyValue(
            '주휴일 / 급여일', '${weekdayNames[c.weeklyOff]}요일 / 매월 ${c.payDay}일'),
        KeyValue('장소', c.place.isEmpty ? '-' : c.place),
        KeyValue('업무', c.duties.isEmpty ? '-' : c.duties),
        KeyValue('보험', c.insurance.label),
        KeyValue('사업장', c.fiveOrMore ? '5인 이상' : '5인 미만'),
        if (c.ownerOk != null) KeyValue('사장님 확인', ymd(c.ownerOk!)),
        if (c.workerOk != null) KeyValue('직원 확인', ymd(c.workerOk!)),
        if (c.rejected != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('사유: ${c.rejected}',
                style: const TextStyle(color: C.muted)),
          ),
        if (mineToAnswer) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: BigButton(
                label: '거절',
                outlined: true,
                onPressed: () async {
                  final why = await askText(context, '계약서를 거절할까요?', '사유');
                  if (why == null || !context.mounted) return;
                  tryDo(
                      context,
                      () => work.answerContract(job, c,
                          accept: false, reason: why));
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BigButton(
                label: '동의',
                onPressed: () async {
                  final ok = await confirmDialog(
                      context, '이 조건에 동의할까요?', '동의한 시간이 계약서에 남아요.',
                      ok: '동의');
                  if (!ok || !context.mounted) return;
                  tryDo(
                      context, () => work.answerContract(job, c, accept: true),
                      done: '계약서를 확인했어요');
                },
              ),
            ),
          ]),
        ],
        if (c.rejected == null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () =>
                  sharePdf(context, () => WorkPdf.contract(job, c)),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text('PDF'),
            ),
          ),
      ]),
    );
  }
}

Future<void> sharePdf(
    BuildContext context, Future<void> Function() make) async {
  try {
    await make();
  } catch (_) {
    if (context.mounted) snack(context, 'PDF를 만들지 못했어요. 처음 한 번은 인터넷 연결이 필요해요.');
  }
}

class ContractForm extends StatefulWidget {
  const ContractForm({super.key, required this.job});
  final Job job;

  @override
  State<ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<ContractForm> {
  WorkViewModel get work => context.read<WorkViewModel>();
  late DateTime start;
  DateTime? end;
  late final TextEditingController _wage, _break, _payDay, _place, _duties;
  late Set<int> days;
  late int startMin, endMin, weeklyOff;
  late Insurance insurance;
  late bool five;

  @override
  void initState() {
    super.initState();
    final now = work.now;
    final c = widget.job.current;
    start = DateTime(now.year, now.month, now.day);
    if (c == null) start = DateTime(now.year, now.month, 1);
    _wage = TextEditingController(
        text: '${c?.hourlyWage ?? LaborRules.of(now.year).minWage}');
    _break = TextEditingController(text: '${c?.breakMin ?? 30}');
    _payDay = TextEditingController(text: '${c?.payDay ?? 10}');
    _place = TextEditingController(text: c?.place ?? widget.job.shopName);
    _duties = TextEditingController(text: c?.duties ?? '');
    days = {
      ...c?.days ?? [1, 2, 3, 4, 5]
    };
    startMin = c?.startMin ?? 17 * 60;
    endMin = c?.endMin ?? 22 * 60;
    weeklyOff = c?.weeklyOff ?? 7;
    insurance = c?.insurance ?? Insurance.four;
    five = c?.fiveOrMore ?? false;
  }

  @override
  void dispose() {
    for (final c in [_wage, _break, _payDay, _place, _duties]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final ok = tryDo(context, () {
      work.addContract(
        widget.job,
        startDate: start,
        endDate: end,
        hourlyWage: toInt(_wage.text) ?? 0,
        days: days.toList(),
        startMin: startMin,
        endMin: endMin,
        breakMin: toInt(_break.text) ?? 0,
        weeklyOff: weeklyOff,
        payDay: toInt(_payDay.text) ?? 0,
        place: _place.text,
        duties: _duties.text,
        insurance: insurance,
        fiveOrMore: five,
      );
    }, done: widget.job.linked ? '상대에게 확인을 요청했어요' : '저장했어요');
    if (ok) Navigator.pop(context);
  }

  Future<DateTime?> _pick(DateTime d) => showDatePicker(
      context: context,
      initialDate: d,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(
                work.role(widget.job) == Role.owner ? '근로계약서 작성' : '근로조건 적기')),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              const SectionTitle('기간'),
              Row(children: [
                Expanded(
                  child: PickBox(
                    label: '시작일',
                    value: ymd(start),
                    onTap: () async {
                      final d = await _pick(start);
                      if (d != null) setState(() => start = d);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickBox(
                    label: '종료일',
                    value: end == null ? '정하지 않음' : ymd(end!),
                    onTap: () async {
                      final d = await _pick(end ?? start);
                      setState(() => end = d);
                    },
                  ),
                ),
              ]),
              const SectionTitle('임금'),
              TextField(
                  controller: _wage,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: '시급', suffixText: '원')),
              const SizedBox(height: 10),
              TextField(
                  controller: _payDay,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: '급여일 (다음 달)', suffixText: '일')),
              const SectionTitle('근무'),
              Wrap(spacing: 6, children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(weekdayNames[d]),
                    selected: days.contains(d),
                    showCheckmark: false,
                    onSelected: (v) =>
                        setState(() => v ? days.add(d) : days.remove(d)),
                  ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: PickBox(
                    label: '시작',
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
                    label: endMin <= startMin ? '종료 (다음 날)' : '종료',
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
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: weeklyOff,
                decoration: const InputDecoration(labelText: '주휴일'),
                items: [
                  for (var d = 1; d <= 7; d++)
                    DropdownMenuItem(
                        value: d, child: Text('${weekdayNames[d]}요일'))
                ],
                onChanged: (v) => setState(() => weeklyOff = v!),
              ),
              const SectionTitle('그 밖의 조건'),
              TextField(
                  controller: _place,
                  decoration: const InputDecoration(labelText: '근무 장소')),
              const SizedBox(height: 10),
              TextField(
                  controller: _duties,
                  decoration: const InputDecoration(labelText: '업무 내용')),
              const SizedBox(height: 10),
              DropdownButtonFormField<Insurance>(
                initialValue: insurance,
                decoration: const InputDecoration(labelText: '보험 공제'),
                items: [
                  for (final i in Insurance.values)
                    DropdownMenuItem(value: i, child: Text(i.label))
                ],
                onChanged: (v) => setState(() => insurance = v!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('상시근로자 5인 이상'),
                subtitle: const Text('켜면 연장·야간 가산 50%를 계산해요',
                    style: TextStyle(color: C.muted, fontSize: 12)),
                value: five,
                onChanged: (v) => setState(() => five = v),
              ),
              const SizedBox(height: 14),
              BigButton(
                  label: widget.job.linked ? '상대에게 보내기' : '저장',
                  onPressed: _save),
            ]),
      );
}
