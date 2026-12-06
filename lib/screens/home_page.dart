import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/screens/report_page.dart';
import 'package:payguard/screens/scan_page.dart';
import 'package:payguard/widgets/theme.dart';

/// 시안 1번: 홈 및 진단 이력 타임라인
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  void _newScan(BuildContext context) {
    context.read<DiagnosisViewModel>().clearPhotos();
    Navigator.push(context, MaterialPageRoute(builder: (_) => ScanPage()));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DiagnosisViewModel>();
    final rs = state.records;
    return Stack(children: [
      ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
        children: [
          const Logo(),
          const SizedBox(height: 18),
          const Text('놓친 알바비,\n사진 한 장으로 찾아요',
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w800, height: 1.35)),
          const SizedBox(height: 14),
          if (rs.isNotEmpty) _summary(state, rs),
          const SizedBox(height: 22),
          const Text('내 알바 기록 타임라인',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (rs.isEmpty)
            Box(
              padding: const EdgeInsets.all(20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.receipt_long_rounded,
                        color: C.accent, size: 32),
                    const SizedBox(height: 10),
                    const Text('아직 진단한 급여가 없어요',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    const Text(
                        '근로계약서와 급여명세서를 찍으면 최저임금·주휴수당·4대보험을 법정 기준과 대조해 놓친 금액을 알려드려요.',
                        style: TextStyle(color: C.muted, height: 1.6)),
                    const SizedBox(height: 14),
                    BigButton(
                        label: '첫 진단 시작하기',
                        icon: Icons.photo_camera_rounded,
                        onPressed: () => _newScan(context)),
                  ]),
            )
          else
            for (var i = 0; i < rs.length; i++)
              _TimelineRow(
                r: rs[i],
                first: i == 0,
                last: i == rs.length - 1,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ReportPage(record: rs[i]))),
              ),
        ],
      ),
      if (rs.isNotEmpty)
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton.extended(
            backgroundColor: C.primary,
            foregroundColor: C.onPrimary,
            onPressed: () => _newScan(context),
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('새로 진단하기',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
    ]);
  }

  Widget _summary(DiagnosisViewModel state, List<PayRecord> rs) {
    final bad = rs.where((r) => !r.diagnosis.safe).length;
    return Box(
      color: C.surface2,
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('지금까지 찾은 놓친 돈',
                style: TextStyle(color: C.muted, fontSize: 13)),
            const SizedBox(height: 4),
            Text('${won(state.totalMissed)}원',
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w900, color: C.warn)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Tag('진단 ${rs.length}건'),
          const SizedBox(height: 6),
          Tag(bad == 0 ? '모두 안전' : '확인 필요 $bad건',
              color: bad == 0 ? C.ok : C.danger),
        ]),
      ]),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow(
      {required this.r,
      required this.first,
      required this.last,
      required this.onTap});
  final PayRecord r;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = r.diagnosis;
    final v = d.violations > 0
        ? Verdict.violation
        : (d.cautions > 0 ? Verdict.caution : Verdict.ok);
    final color = C.of(v);
    final issues = d.violations + d.cautions;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 28,
          child: Column(children: [
            Container(
                width: 2,
                height: 22,
                color: first ? Colors.transparent : C.line),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: color.withValues(alpha: 0.35), width: 4)),
            ),
            Expanded(
                child: Container(
                    width: 2, color: last ? Colors.transparent : C.line)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Box(
              onTap: onTap,
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.title,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Row(children: [
                          Icon(C.icon(v), size: 16, color: color),
                          const SizedBox(width: 4),
                          Text(
                              v == Verdict.ok ? '안전' : '${C.label(v)} $issues건',
                              style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13)),
                        ]),
                        if (d.totalMissed > 0) ...[
                          const SizedBox(height: 2),
                          Text('미지급 추정액: ${won(d.totalMissed)}원',
                              style: const TextStyle(
                                  color: C.muted, fontSize: 13)),
                        ],
                      ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: C.muted),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
