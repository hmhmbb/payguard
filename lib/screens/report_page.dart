import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/screens/rights_page.dart';
import 'package:payguard/widgets/theme.dart';

/// 시안 3번: AI 정밀 진단 리포트 및 미지급액 산출
class ReportPage extends StatelessWidget {
  const ReportPage({super.key, required this.record});
  final PayRecord record;

  String _shareText() {
    final d = record.diagnosis;
    final b = StringBuffer(
        '[PayGuard 진단] ${record.title}\n안전 점수 ${d.score}/100 · 놓친 금액 ${won(d.totalMissed)}원\n');
    for (final i in d.items) {
      b.writeln(
          '- ${i.title}: ${C.label(i.verdict)} · ${i.headline}${i.missed > 0 ? ' (${won(i.missed)}원)' : ''}');
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DiagnosisViewModel>();
    final d = record.diagnosis;
    final w = record.input;
    final status = d.violations > 0
        ? '주의 · 위반 의심 ${d.violations}건${d.cautions > 0 ? ', 확인 필요 ${d.cautions}건' : ''}'
        : d.cautions > 0
            ? '확인 필요 ${d.cautions}건'
            : '안전 · 법정 기준을 지키고 있어요';
    final statusColor =
        d.violations > 0 ? C.danger : (d.cautions > 0 ? C.warn : C.ok);
    return Scaffold(
      appBar: AppBar(
        title: const Text('진단 결과 리포트'),
        actions: [
          IconButton(
            tooltip: '결과 복사',
            icon: const Icon(Icons.share_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _shareText()));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('진단 결과를 복사했어요')));
            },
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'delete') {
                state.delete(record);
                Navigator.pop(context);
              }
            },
            itemBuilder: (_) =>
                const [PopupMenuItem(value: 'delete', child: Text('이 기록 삭제'))],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Text(
            '${w.year != null && w.month != null ? '${w.year}년 ${w.month}월' : ''} 급여명세서 진단 결과',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          if ((w.workplace ?? '').isNotEmpty)
            Text(w.workplace!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.muted)),
          const SizedBox(height: 14),
          Center(child: ScoreGauge(score: d.score)),
          Text(status,
              textAlign: TextAlign.center,
              style:
                  TextStyle(color: statusColor, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          if (d.totalMissed > 0)
            Box(
              color: C.danger.withValues(alpha: 0.12),
              child: Row(children: [
                const Expanded(
                  child: Text('받지 못한 돈 (추정)',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text('${won(d.totalMissed)}원',
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: C.danger)),
              ]),
            ),
          const SizedBox(height: 12),
          for (var i = 0; i < d.items.length; i++) ...[
            _ItemCard(n: i + 1, item: d.items[i]),
            const SizedBox(height: 10),
          ],
          _comment(state),
          const SizedBox(height: 18),
          if (!d.safe)
            BigButton(
              label: '요약서 생성 및 권리 구제',
              icon: Icons.gavel_rounded,
              onPressed: () {
                state.makeDocuments(record);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => RightsPage(record: record)));
              },
            )
          else
            BigButton(
                label: '홈으로',
                outlined: true,
                onPressed: () => Navigator.pop(context)),
          const SizedBox(height: 10),
          Text(
              '${d.year}년 최저임금 ${won(d.minWage)}원 기준 자동 계산 결과예요. 법적 판단이 아니며, 정확한 판단은 고용노동부(1350) 상담으로 확인하세요.',
              style:
                  const TextStyle(fontSize: 12, color: C.muted, height: 1.5)),
        ],
      ),
    );
  }

  Widget _comment(DiagnosisViewModel state) {
    final loading = state.commentLoading.contains(record.id);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: C.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.auto_awesome_rounded, color: C.accent),
        const SizedBox(width: 12),
        Expanded(
          child: loading && record.comment == null
              ? const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      Text('AI가 진단 결과를 정리하고 있어요…',
                          style: TextStyle(height: 1.6)),
                      SizedBox(height: 8),
                      LinearProgressIndicator(color: C.primary),
                    ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(record.comment ?? '',
                      style: const TextStyle(height: 1.65)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(record.commentByAi ? 'AI 진단 코멘트' : '기본 코멘트',
                        style: const TextStyle(fontSize: 11, color: C.muted)),
                    const Spacer(),
                    if (!record.commentByAi && !loading)
                      GestureDetector(
                        onTap: () => state.makeComment(record),
                        child: const Text('AI로 다시 시도',
                            style: TextStyle(fontSize: 12, color: C.accent)),
                      ),
                  ]),
                ]),
        ),
      ]),
    );
  }
}

class _ItemCard extends StatefulWidget {
  const _ItemCard({required this.n, required this.item});
  final int n;
  final CheckItem item;

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  late bool open = widget.item.verdict == Verdict.violation;

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final color = C.of(i.verdict);
    return Box(
      onTap: () => setState(() => open = !open),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(C.icon(i.verdict), color: color),
          const SizedBox(width: 10),
          Expanded(
              child: Text('${widget.n}. ${i.title}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800))),
          Tag(C.label(i.verdict), color: color),
          Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: C.muted),
        ]),
        const SizedBox(height: 8),
        Text(i.headline,
            style: TextStyle(
                color: i.verdict == Verdict.ok ? C.ok : C.text,
                fontWeight: FontWeight.w600)),
        if (i.missed > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('[미지급 추정액: ${won(i.missed)}원]',
                style: const TextStyle(
                    color: C.danger, fontWeight: FontWeight.w800)),
          ),
        if (open) ...[
          const SizedBox(height: 10),
          for (final l in i.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('· $l',
                  style: const TextStyle(
                      fontSize: 13, color: C.muted, height: 1.5)),
            ),
          if (i.law.isNotEmpty)
            Text('관련 조항: ${i.law}',
                style: const TextStyle(fontSize: 12, color: C.accent)),
        ],
      ]),
    );
  }
}
