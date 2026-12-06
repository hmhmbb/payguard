import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/services/pdf_export.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/services/links.dart';
import 'package:payguard/widgets/theme.dart';

/// 시안 4번: 권리 구제 요약서 및 행동 유도
class RightsPage extends StatefulWidget {
  const RightsPage({super.key, required this.record});
  final PayRecord record;

  @override
  State<RightsPage> createState() => _RightsPageState();
}

class _RightsPageState extends State<RightsPage> {
  DiagnosisViewModel get state => context.read<DiagnosisViewModel>();
  int tab = 0; // 0: 사장님께, 1: 노동청 상담용
  final _name = TextEditingController();
  late final _place = TextEditingController(
      text: widget.record.input.workplace?.replaceAll(' (예시)', '') ?? '');
  bool _exporting = false;

  PayRecord get r => widget.record;

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    super.dispose();
  }

  String get _text {
    final t = (tab == 0 ? r.bossText : r.officeText) ?? '';
    return PdfExport.fill(t, _name.text.trim(), _place.text.trim());
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pdf() async {
    setState(() => _exporting = true);
    try {
      await PdfExport.share(r,
          name: _name.text.trim(), workplace: _place.text.trim());
    } catch (e) {
      _snack('PDF를 만들지 못했어요. 처음 한 번은 인터넷 연결이 필요해요. ($e)');
    }
    if (mounted) setState(() => _exporting = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DiagnosisViewModel>();
    final loading = state.docsLoading.contains(r.id);
    return Scaffold(
      appBar: AppBar(
        title: const Text('권리 구제 요약서'),
        actions: [
          IconButton(
            tooltip: 'PDF 내보내기',
            icon: const Icon(Icons.download_rounded),
            onPressed: _exporting ? null : _pdf,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Box(
            color: C.surface2,
            child: Row(children: [
              const Expanded(
                  child: Text('받아야 할 돈 (추정)',
                      style: TextStyle(fontWeight: FontWeight.w700))),
              Text('${won(r.diagnosis.totalMissed)}원',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: C.warn)),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _name,
                    onChanged: (_) => setState(() {}),
                    decoration:
                        const InputDecoration(labelText: '내 이름 (폰에만 저장)'))),
            const SizedBox(width: 10),
            Expanded(
                child: TextField(
                    controller: _place,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: '사업장'))),
          ]),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: C.surface2,
              selectedForegroundColor: C.primary,
              foregroundColor: C.muted,
              side: const BorderSide(color: C.line),
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('사장님께 보내기')),
              ButtonSegment(value: 1, label: Text('노동청 상담용')),
            ],
            selected: {tab},
            onSelectionChanged: (v) => setState(() => tab = v.first),
          ),
          const SizedBox(height: 12),
          // 종이 문서처럼 보이는 미리보기
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: loading && (r.bossText == null)
                ? const Column(children: [
                    SizedBox(height: 12),
                    CircularProgressIndicator(color: C.onPrimary),
                    SizedBox(height: 12),
                    Text('AI가 요약서를 쓰고 있어요…',
                        style: TextStyle(color: C.onPrimary)),
                    SizedBox(height: 12),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Center(
                          child: Text(tab == 0 ? '사장님께 보낼 메시지' : '노동청 상담 요약서',
                              style: const TextStyle(
                                  color: C.onPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const Divider(color: Colors.black26),
                        SelectableText(_text,
                            style: const TextStyle(
                                color: Color(0xFF1C2433),
                                fontSize: 13.5,
                                height: 1.65)),
                      ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _text));
                _snack('복사했어요');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('복사'),
            ),
            if (tab == 0)
              TextButton.icon(
                onPressed: () async {
                  if (!await Links.sms(_text)) {
                    _snack('문자 앱을 열지 못했어요. 복사해서 보내 주세요.');
                  }
                },
                icon: const Icon(Icons.sms_rounded, size: 18),
                label: const Text('문자로 보내기'),
              ),
            const Spacer(),
            TextButton(
              onPressed:
                  loading ? null : () => state.makeDocuments(r, force: true),
              child: Text(loading ? '작성 중…' : '다시 쓰기',
                  style: const TextStyle(color: C.muted)),
            ),
          ]),
          const SizedBox(height: 8),
          BigButton(
            label: _exporting ? 'PDF 만드는 중…' : 'PDF 요약서 내보내기',
            icon: Icons.picture_as_pdf_rounded,
            onPressed: _exporting ? null : _pdf,
          ),
          const SizedBox(height: 6),
          const Text('이름은 AI로 보내지 않고 폰 안에서만 문서에 넣어요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: C.muted)),
          const SizedBox(height: 22),
          const Text('다음 행동',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _action(Icons.phone_in_talk_rounded, '고용노동부 상담 1350',
              '평일 9~18시 · 체불 진정 방법 안내', () => Links.call('1350')),
          _action(Icons.location_on_rounded, '가까운 무료 노동상담소 찾기',
              '지도에서 내 주변 노동상담소 검색', () => Links.mapSearch('노동상담소')),
          _action(Icons.balance_rounded, '대한법률구조공단 132', '체불 임금 무료 법률 상담',
              () => Links.call('132')),
          const SizedBox(height: 6),
          const Text(
              '임금 청구권은 3년이 지나면 소멸해요 (근로기준법 제49조). 계약서·명세서·근무 기록 사진을 꼭 보관하세요.',
              style: TextStyle(fontSize: 12, color: C.muted, height: 1.5)),
        ],
      ),
    );
  }

  Widget _action(IconData icon, String title, String sub,
          Future<bool> Function() onTap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Box(
          onTap: () async {
            if (!await onTap()) _snack('앱을 열지 못했어요');
          },
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(icon, color: C.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(sub,
                        style: const TextStyle(fontSize: 12, color: C.muted)),
                  ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: C.muted),
          ]),
        ),
      );
}
