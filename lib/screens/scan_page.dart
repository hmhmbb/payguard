import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

import 'package:payguard/models/pay_models.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/screens/review_page.dart';
import 'package:payguard/widgets/theme.dart';

/// 시안 2번: 문서 스캔 및 AI 해석
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin {
  DiagnosisViewModel get state => context.read<DiagnosisViewModel>();
  DocKind kind = DocKind.contract;
  late final AnimationController _scan = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  final _picker = ImagePicker();

  DiagnosisViewModel get s => state;

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await _picker.pickImage(
          source: src, imageQuality: 92, maxWidth: 2400);
      if (x == null) return;
      s.setPhoto(kind, x.path);
      // 계약서를 찍으면 다음은 명세서 차례
      if (kind == DocKind.contract && s.photos[DocKind.payslip] == null) {
        setState(() => kind = DocKind.payslip);
      }
    } catch (e) {
      _snack('사진을 가져오지 못했어요. 카메라·사진 권한을 확인하거나 직접 입력해 주세요.');
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _analyze() async {
    _scan.repeat(reverse: true);
    final r = await s.extract();
    _scan.stop();
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ReviewPage(result: r)));
  }

  void _manual() => Navigator.pushReplacement(
      context,
      MaterialPageRoute(
          builder: (_) =>
              ReviewPage(result: ExtractResult(WorkInput(), byAi: false))));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<DiagnosisViewModel>();
    final path = s.photos[kind];
    return Scaffold(
      appBar: AppBar(
        // 제목 길게 누르기: 시연용 샘플 문서 불러오기 (숨김 기능)
        title: GestureDetector(
          onLongPress: () async {
            await s.loadSamplePhotos();
            if (!mounted) return;
            _snack('샘플 계약서·명세서를 불러왔어요');
          },
          child: const Text('문서 스캔'),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: SegmentedButton<DocKind>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: C.surface2,
              selectedForegroundColor: C.primary,
              foregroundColor: C.muted,
              side: const BorderSide(color: C.line),
            ),
            segments: [
              ButtonSegment(
                  value: DocKind.contract,
                  label: Text(_segLabel('근로계약서', DocKind.contract))),
              ButtonSegment(
                  value: DocKind.payslip,
                  label: Text(_segLabel('급여명세서', DocKind.payslip))),
            ],
            selected: {kind},
            onSelectionChanged:
                s.busy ? null : (v) => setState(() => kind = v.first),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                color: Colors.black,
                width: double.infinity,
                child: Stack(fit: StackFit.expand, children: [
                  if (path != null)
                    Image.file(File(path), fit: BoxFit.contain)
                  else
                    _placeholder(),
                  if (s.busy) _scanning(),
                ]),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: BigButton(
                    label: path == null ? '카메라로 찍기' : '다시 찍기',
                    icon: Icons.photo_camera_rounded,
                    outlined: true,
                    onPressed: s.busy ? null : () => _pick(ImageSource.camera)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigButton(
                    label: '갤러리',
                    icon: Icons.photo_library_rounded,
                    outlined: true,
                    onPressed:
                        s.busy ? null : () => _pick(ImageSource.gallery)),
              ),
            ]),
            const SizedBox(height: 10),
            BigButton(
              label: s.busy ? 'AI가 해석하는 중…' : '진단 시작하기 (${s.photos.length}/2장)',
              icon: Icons.auto_awesome_rounded,
              onPressed: s.busy || s.photos.isEmpty ? null : _analyze,
            ),
            TextButton(
              onPressed: s.busy ? null : _manual,
              child:
                  const Text('사진 없이 직접 입력하기', style: TextStyle(color: C.muted)),
            ),
          ]),
        ),
      ]),
    );
  }

  String _segLabel(String t, DocKind k) => s.photos[k] != null ? '$t ✓' : t;

  Widget _placeholder() => Container(
        color: C.surface,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(
              kind == DocKind.contract
                  ? Icons.description_rounded
                  : Icons.receipt_long_rounded,
              size: 56,
              color: C.accent),
          const SizedBox(height: 14),
          Text(kind == DocKind.contract ? '근로계약서를 찍어 주세요' : '급여명세서를 찍어 주세요',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            kind == DocKind.contract
                ? '시급과 근무시간이 보이게 찍으면 돼요.\n한 장만 있어도 진단할 수 있어요.'
                : '지급·공제 항목이 모두 보이게 평평한 곳에서 찍어 주세요.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.muted, height: 1.6),
          ),
          const SizedBox(height: 18),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.lock_rounded, size: 14, color: C.ok),
            SizedBox(width: 4),
            Text('사진은 폰 밖으로 보내지 않아요',
                style: TextStyle(fontSize: 12, color: C.ok)),
          ]),
        ]),
      );

  Widget _scanning() => LayoutBuilder(builder: (context, c) {
        return AnimatedBuilder(
          animation: _scan,
          builder: (context, _) => Stack(children: [
            Container(color: Colors.black.withValues(alpha: 0.35)),
            Positioned(
              top: c.maxHeight * (0.08 + 0.84 * _scan.value),
              left: 0,
              right: 0,
              child: Container(
                height: 3,
                decoration: BoxDecoration(color: C.ok, boxShadow: [
                  BoxShadow(
                      color: C.ok.withValues(alpha: 0.7),
                      blurRadius: 16,
                      spreadRadius: 2),
                ]),
              ),
            ),
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                    color: C.bg.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(16)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: C.primary)),
                  const SizedBox(height: 12),
                  Text(s.stage.isEmpty ? 'AI가 데이터를 해석하고 있어요…' : s.stage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ]),
        );
      });
}
