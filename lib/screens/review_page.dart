import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/screens/report_page.dart';
import 'package:payguard/widgets/theme.dart';

/// AI가 읽은 값을 확인·수정하는 화면. 틀린 값은 여기서 바로 고친다.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.result});
  final ExtractResult result;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _F {
  const _F(this.key, this.label, this.suffix,
      {this.decimal = false, this.text = false});
  final String key;
  final String label;
  final String suffix;
  final bool decimal;
  final bool text;
}

const _groups = <(String, List<_F>)>[
  (
    '기본 정보',
    [
      _F('workplace', '사업장', '', text: true),
      _F('year', '연도', '년'),
      _F('month', '월', '월'),
    ]
  ),
  (
    '근로계약서',
    [
      _F('hourlyWage', '시급', '원'),
      _F('weeklyHours', '1주 소정근로시간', '시간', decimal: true),
      _F('weeklyDays', '1주 근무일수', '일'),
    ]
  ),
  (
    '이번 달 근무',
    [
      _F('monthlyHours', '실제 근로시간', '시간', decimal: true),
      _F('holidayWeeks', '개근한 주 수 (주휴 발생)', '주', decimal: true),
    ]
  ),
  (
    '지급 내역',
    [
      _F('paidBase', '기본급', '원'),
      _F('paidHoliday', '주휴수당 (항목 없으면 비움)', '원'),
      _F('paidTotal', '지급 총액', '원'),
    ]
  ),
  (
    '공제 내역',
    [
      _F('pension', '국민연금', '원'),
      _F('health', '건강보험', '원'),
      _F('ltc', '장기요양보험', '원'),
      _F('employment', '고용보험', '원'),
      _F('incomeTax', '소득세', '원'),
      _F('localTax', '지방소득세', '원'),
      _F('bizTax', '3.3% 사업소득세', '원'),
      _F('netPay', '실수령액', '원'),
    ]
  ),
];

class _ReviewPageState extends State<ReviewPage> {
  DiagnosisViewModel get state => context.read<DiagnosisViewModel>();
  final Map<String, TextEditingController> _c = {};

  @override
  void initState() {
    super.initState();
    final j = widget.result.input.toJson();
    if (j['year'] == null) j['year'] = DateTime.now().year;
    for (final g in _groups) {
      for (final f in g.$2) {
        final v = j[f.key];
        _c[f.key] = TextEditingController(
            text: v == null ? '' : (v is double ? hoursText(v) : '$v'));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  WorkInput _read() {
    final m = <String, dynamic>{};
    for (final g in _groups) {
      for (final f in g.$2) {
        final t = _c[f.key]!.text.trim();
        if (t.isEmpty) continue;
        m[f.key] = t; // 숫자 칸은 WorkInput.fromJson이 "10,320" 같은 문자열도 숫자로 바꾼다
      }
    }
    return WorkInput.fromJson(m);
  }

  void _go() {
    final w = _read();
    if (w.hourlyWage == null && w.paidBase == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('시급이나 기본급 중 하나는 있어야 진단할 수 있어요')));
      return;
    }
    final r = state.diagnose(w);
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ReportPage(record: r)));
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.result;
    final found = res.input
        .toJson()
        .entries
        .where((e) => e.value != null && e.key != 'workplace')
        .length;
    return Scaffold(
      appBar: AppBar(title: const Text('읽은 내용 확인')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          _banner(res, found),
          const SizedBox(height: 12),
          if (found > 0) _chips(res.input),
          for (final g in _groups) ...[
            const SizedBox(height: 18),
            Text(g.$1,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: C.accent)),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final f in g.$2)
                SizedBox(
                  width: f.text
                      ? double.infinity
                      : (MediaQuery.of(context).size.width - 50) / 2,
                  child: TextField(
                    controller: _c[f.key],
                    keyboardType: f.text
                        ? TextInputType.text
                        : TextInputType.numberWithOptions(decimal: f.decimal),
                    decoration: InputDecoration(
                        labelText: f.label, suffixText: f.suffix),
                  ),
                ),
            ]),
          ],
          if (res.contractText.isNotEmpty || res.payslipText.isNotEmpty) ...[
            const SizedBox(height: 18),
            Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('AI에 보낸 텍스트 보기 (개인정보 ${res.masked}건 삭제)',
                    style: const TextStyle(fontSize: 14, color: C.muted)),
                children: [
                  Box(
                    color: C.surface2,
                    child: SelectableText(
                      '[근로계약서]\n${res.contractText.isEmpty ? '(없음)' : res.contractText}\n\n[급여명세서]\n${res.payslipText.isEmpty ? '(없음)' : res.payslipText}',
                      style: const TextStyle(
                          fontSize: 12, height: 1.5, color: C.muted),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          BigButton(
              label: '진단 시작하기', icon: Icons.fact_check_rounded, onPressed: _go),
        ],
      ),
    );
  }

  Widget _banner(ExtractResult r, int found) {
    final IconData icon;
    final String title;
    final String sub;
    final Color color;
    if (r.contractText.isEmpty && r.payslipText.isEmpty && r.error == null) {
      icon = Icons.edit_note_rounded;
      color = C.accent;
      title = '직접 입력 모드';
      sub = '계약서·명세서를 보면서 아는 값만 채워 주세요. 빈 칸은 비워 둬도 돼요.';
    } else if (r.byAi) {
      icon = Icons.auto_awesome_rounded;
      color = C.ok;
      title = 'AI가 항목 $found개를 찾았어요';
      sub = '사진은 폰 안에서 글자로 바꾸고, 개인정보를 지운 텍스트만 AI에 보냈어요. 틀린 값이 있으면 고쳐 주세요.';
    } else {
      icon = Icons.rule_rounded;
      color = C.warn;
      title = '기본 규칙으로 항목 $found개를 찾았어요';
      sub = '${r.error ?? ''}\n빈 칸이나 틀린 값을 확인해 주세요.';
    }
    return Box(
      color: color.withValues(alpha: 0.12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text(sub.trim(),
                style:
                    const TextStyle(fontSize: 13, color: C.muted, height: 1.5)),
          ]),
        ),
      ]),
    );
  }

  /// 시안처럼 핵심 값을 칩으로 보여준다
  Widget _chips(WorkInput w) {
    final chips = <String>[
      if (w.weeklyHours != null) '주 소정근로시간: ${hoursText(w.weeklyHours!)}시간',
      if (w.hourlyWage != null) '시급: ${won(w.hourlyWage!)}원',
      if (w.paidBase != null) '기본급: ${won(w.paidBase!)}원',
      '주휴수당: ${w.paidHoliday == null ? '항목 없음' : '${won(w.paidHoliday!)}원'}',
      if (w.bizTax != null) '3.3% 공제: ${won(w.bizTax!)}원',
      if ([w.pension, w.health, w.employment].every((v) => v == null) &&
          w.bizTax == null)
        '4대보험: 공제 없음',
    ];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in chips)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: C.line)),
          child: Text('[$c]',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
    ]);
  }
}
