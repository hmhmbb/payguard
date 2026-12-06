import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/pay_models.dart' show toInt, won;
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/logic/payroll.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/services/work_pdf.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/screens/report_page.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/widgets/common.dart';
import 'package:payguard/screens/work/contract_tab.dart' show sharePdf;

class PayTab extends StatefulWidget {
  const PayTab({super.key, required this.job, this.month});
  final Job job;
  final DateTime? month;

  @override
  State<PayTab> createState() => _PayTabState();
}

class _PayTabState extends State<PayTab> {
  DiagnosisViewModel get app => context.read<DiagnosisViewModel>();
  WorkViewModel get work => context.read<WorkViewModel>();
  late DateTime month = widget.month ?? DateTime(work.now.year, work.now.month);

  Job get job => widget.job;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final me = work.role(job);
    final y = month.year, m = month.month;
    final c = work.calc(job, y, m);
    final slip = work.slip(job, y, m);
    final blocker = work.slipBlocker(job, y, m);
    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          MonthBar(month: month, onChanged: (v) => setState(() => month = v)),
          const SectionTitle('출퇴근 기록으로 계산한 급여'),
          Box(
            child: Column(children: [
              KeyValue('근무시간', durationText(c.minutes)),
              KeyValue('기본급', '${won(c.base)}원'),
              KeyValue('주휴수당 (${c.holidayWeeks}주)', '${won(c.holiday)}원'),
              if (c.extra > 0) KeyValue('연장·야간 가산', '${won(c.extra)}원'),
              const Divider(color: C.line),
              KeyValue('세전 합계', '${won(c.gross)}원', bold: true, color: C.warn),
              if (c.lines.isNotEmpty)
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('계산 방법',
                        style: TextStyle(fontSize: 14, color: C.muted)),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final l in c.lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('· $l',
                              style: const TextStyle(
                                  fontSize: 13, color: C.muted)),
                        ),
                    ],
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          for (final w in c.warnings) Notice(w),
          if (slip != null) ..._slip(context, slip, c, me),
          const SizedBox(height: 8),
          if (me == Role.owner) ...[
            if (blocker != null) Notice(blocker, color: C.accent),
            BigButton(
              label: slip == null ? '급여명세서 만들기' : '명세서 다시 만들기',
              icon: Icons.receipt_long_rounded,
              outlined: slip != null,
              onPressed: blocker != null ? null : () => _form(context, c),
            ),
          ] else if (slip == null || slip.by == Role.worker) ...[
            if (blocker != null) Notice(blocker, color: C.accent),
            BigButton(
              label: slip == null ? '받은 급여 적고 점검하기' : '받은 급여 다시 적기',
              icon: Icons.fact_check_rounded,
              outlined: slip != null,
              onPressed: blocker != null ? null : () => _form(context, c),
            ),
          ],
        ]);
  }

  void _form(BuildContext context, PayCalc c) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => SlipForm(job: job, month: month, calc: c)));

  List<Widget> _slip(BuildContext context, Payslip s, PayCalc c, Role me) {
    final official = s.by == Role.owner;
    final (String text, Color color) = !official
        ? ('내가 적은 기록', C.accent)
        : !job.linked
            ? ('혼자 작성', C.accent)
            : switch (s.status) {
                SlipStatus.sent => ('직원 확인 전', C.warn),
                SlipStatus.confirmed => ('직원 확인', C.ok),
                SlipStatus.disputed => ('이의 있음', C.danger),
              };
    return [
      Row(children: [
        Expanded(child: SectionTitle(official ? '급여명세서' : '받은 급여')),
        Tag(text, color: color),
      ]),
      if (s.calcGross != c.gross)
        const Notice('명세서를 만든 뒤 출퇴근 기록이 바뀌었어요. 금액을 다시 확인해 주세요.',
            color: C.danger),
      if (s.gross < s.calcGross)
        Notice('기록으로 계산한 금액보다 ${won(s.calcGross - s.gross)}원 적어요.',
            color: C.danger),
      Box(
        child: Column(children: [
          KeyValue('지급일', ymd(s.payDate)),
          KeyValue('기본급', '${won(s.base)}원'),
          KeyValue('주휴수당', '${won(s.holiday)}원'),
          KeyValue('연장·야간 가산', '${won(s.extra)}원'),
          for (final e in s.deductions.entries)
            KeyValue(
                Payslip.deductionNames[e.key] ?? e.key, '-${won(e.value)}원',
                color: C.muted),
          const Divider(color: C.line),
          KeyValue('실수령액', '${won(s.net)}원', bold: true),
          if (s.received != null)
            KeyValue('실제 입금액', '${won(s.received!)}원',
                color: s.received! < s.net ? C.danger : C.ok),
        ]),
      ),
      const SizedBox(height: 10),
      if (s.dispute != null)
        Notice('직원: ${s.dispute}', color: C.danger, icon: Icons.chat_rounded),
      if (s.reply != null)
        Notice('사장님: ${s.reply}', color: C.accent, icon: Icons.chat_rounded),
      if (official && me == Role.worker) ...[
        Row(children: [
          Expanded(
              child: BigButton(
                  label: '이의 제기',
                  outlined: true,
                  onPressed: () => _answer(context, s, false))),
          const SizedBox(width: 10),
          Expanded(
              child: BigButton(
                  label: '맞아요', onPressed: () => _answer(context, s, true))),
        ]),
        const SizedBox(height: 10),
      ],
      if (official && me == Role.owner && s.status == SlipStatus.disputed)
        BigButton(
          label: '이의에 답하기',
          icon: Icons.reply_rounded,
          onPressed: () async {
            final t = await askText(context, '이의에 답하기', '답변');
            if (t == null || !context.mounted) return;
            tryDo(context, () => work.replySlip(job, s, t), done: '답변을 보냈어요');
          },
        ),
      if (me == Role.worker)
        BigButton(
          label: '법정 기준으로 진단하기',
          icon: Icons.verified_user_rounded,
          outlined: true,
          onPressed: () {
            final r = app.diagnoseSlip(
                '${s.id}_${work.me!.id}', Payroll.toInput(job, s));
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ReportPage(record: r)));
          },
        ),
      if (official)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => sharePdf(context, () => WorkPdf.payslip(job, s)),
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('명세서 PDF'),
          ),
        ),
    ];
  }

  Future<void> _answer(BuildContext context, Payslip s, bool accept) async {
    var text = '';
    if (!accept) {
      final t = await askText(context, '무엇이 다른가요?', '예: 10월 3일 근무가 빠졌어요');
      if (t == null || !context.mounted) return;
      text = t;
    }
    final got =
        await askText(context, '실제 입금액', '아직 안 받았으면 비워 두세요 (원)', number: true);
    if (got == null || !context.mounted) return;
    tryDo(
        context,
        () => work.answerSlip(job, s,
            accept: accept, text: text, received: toInt(got)),
        done: accept ? '명세서를 확인했어요' : '이의를 보냈어요');
  }
}

/// 명세서 만들기(사장님) / 받은 급여 적기(직원)
class SlipForm extends StatefulWidget {
  const SlipForm(
      {super.key, required this.job, required this.month, required this.calc});
  final Job job;
  final DateTime month;
  final PayCalc calc;

  @override
  State<SlipForm> createState() => _SlipFormState();
}

class _SlipFormState extends State<SlipForm> {
  DiagnosisViewModel get app => context.read<DiagnosisViewModel>();
  WorkViewModel get work => context.read<WorkViewModel>();
  final Map<String, TextEditingController> _c = {};
  bool get owner => work.role(widget.job) == Role.owner;

  @override
  void initState() {
    super.initState();
    final c = widget.calc;
    final v = owner
        ? {
            'base': c.base,
            'holiday': c.holiday,
            'extra': c.extra,
            ...Payroll.deductions(
                c.gross, widget.job.current!.insurance, widget.month.year),
          }
        : <String, int>{};
    for (final k in [
      'base',
      'holiday',
      'extra',
      ...Payslip.deductionNames.keys,
      'received'
    ]) {
      _c[k] = TextEditingController(text: v[k] == null ? '' : '${v[k]}');
      _c[k]!.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _v(String k) => toInt(_c[k]!.text) ?? 0;
  int get gross => _v('base') + _v('holiday') + _v('extra');
  int get deducted => Payslip.deductionNames.keys.fold(0, (a, k) => a + _v(k));
  // 직원은 3.3%를 떼였다는 사실을 적을 수 있지만, 사장님 명세서에는 넣지 않는다 (근로자이므로)
  Iterable<String> get _deductionKeys =>
      Payslip.deductionNames.keys.where((k) => !owner || k != 'bizTax');

  Future<void> _save() async {
    if (!owner && _c['base']!.text.trim().isEmpty) {
      return snack(context, '받은 기본급을 적어 주세요');
    }
    final short = widget.calc.gross - gross;
    if (owner && short > 0) {
      final ok = await confirmDialog(context, '계산보다 적어요',
          '출퇴근 기록으로 계산한 금액보다 ${won(short)}원 적어요. 임금이 덜 지급될 수 있어요. 그래도 보낼까요?',
          ok: '그래도 만들기');
      if (!ok || !mounted) return;
    }
    final ok = tryDo(
        context,
        () => work.addSlip(
              widget.job,
              widget.month.year,
              widget.month.month,
              base: _v('base'),
              holiday: _v('holiday'),
              extra: _v('extra'),
              deductions: {for (final k in _deductionKeys) k: _v(k)},
              received: owner ? null : toInt(_c['received']!.text),
            ),
        done: owner ? '명세서를 만들었어요' : '저장했어요. 이제 진단할 수 있어요');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(owner ? '급여명세서 만들기' : '받은 급여 적기')),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              Notice(
                  owner
                      ? '보험료는 요율로 계산한 예상값이에요. 실제 고지액과 다를 수 있으니 확인하고, 소득세는 간이세액표를 보고 적어 주세요.'
                      : '받은 명세서나 통장을 보고 적어 주세요. 항목이 없으면 비워 두면 돼요.',
                  color: C.accent),
              const SectionTitle('지급'),
              _field('base', '기본급'),
              _field('holiday', '주휴수당'),
              _field('extra', '연장·야간 가산'),
              const SectionTitle('공제'),
              for (final k in _deductionKeys)
                _field(k, Payslip.deductionNames[k]!),
              if (!owner) ...[
                const SectionTitle('통장'),
                _field('received', '실제 입금액')
              ],
              const SizedBox(height: 8),
              Box(
                color: C.surface2,
                child: Column(children: [
                  KeyValue('지급 합계', '${won(gross)}원'),
                  KeyValue('공제 합계', '${won(deducted)}원'),
                  KeyValue('실수령액', '${won(gross - deducted)}원', bold: true),
                ]),
              ),
              const SizedBox(height: 16),
              BigButton(
                  label: owner && widget.job.linked ? '직원에게 보내기' : '저장',
                  onPressed: _save),
            ]),
      );

  Widget _field(String k, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _c[k],
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, suffixText: '원'),
        ),
      );
}
