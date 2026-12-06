import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/config/ai_config.dart';
import 'package:payguard/services/gemini_service.dart';
import 'package:payguard/models/pay_models.dart';
import 'package:payguard/models/labor_rules.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/widgets/common.dart';

/// 기준·정보: 법정 기준표, AI·개인정보 처리 방식, 시연 도구
class InfoPage extends StatelessWidget {
  const InfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final state = context.read<DiagnosisViewModel>();
    final r = LaborRules.of(DateTime.now().year);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        const Text('기준·정보',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 18),
        const Text('연도별 최저임금',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          child: Column(children: [
            for (final y in LaborRules.years)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Text('$y년', style: const TextStyle(color: C.muted)),
                  const Spacer(),
                  Text('시간당 ${won(LaborRules.of(y).minWage)}원',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: y == DateTime.now().year ? C.warn : C.text)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        Text('${r.year}년 4대보험 근로자 부담',
            style:
                const TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          child: Column(children: [
            _row('국민연금', '${(r.pension * 100).toStringAsFixed(2)}%'),
            _row('건강보험', '${(r.health * 100).toStringAsFixed(3)}%'),
            _row('장기요양보험',
                '건강보험료의 ${(r.ltcOfHealth * 100).toStringAsFixed(2)}%'),
            _row('고용보험', '${(r.employment * 100).toStringAsFixed(1)}%'),
            _row('주휴수당 대상', '1주 15시간 이상'),
            _row('보험 가입 기준', '보통 월 60시간 이상'),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('두 가지 사용 방식',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('혼자 모드: 한쪽만 기록해요. 상대가 확인한 기록은 아니에요.',
                style: TextStyle(height: 1.5)),
            const SizedBox(height: 6),
            const Text('맞손 모드: 계약서·출퇴근 수정·명세서를 서로 확인하고 이력이 남아요.',
                style: TextStyle(height: 1.5)),
            const SizedBox(height: 6),
            Text(
                work.shared
                    ? '지금은 Firebase로 연결돼 있어요. 초대 코드로 상대 폰과 같은 일터를 봐요. 시간은 폰 시계를 써요.'
                    : '지금은 이 폰에만 저장되고 다른 폰과는 연결되지 않아요. 시간도 폰 시계를 써요.',
                style: const TextStyle(
                    fontSize: 12.5, color: C.muted, height: 1.5)),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('AI와 개인정보',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _step(
                '1', '사진 → 글자', '폰 안의 ML Kit 한국어 인식기가 처리해요. 사진은 서버로 나가지 않아요.'),
            _step('2', '개인정보 삭제', '이름·주민번호·연락처·주소·계좌번호를 폰 안에서 지워요.'),
            _step('3', 'AI 해석', '지운 텍스트만 Gemini에 보내 양식이 제각각인 문서를 숫자로 정리해요.'),
            _step('4', '법정 기준 계산', '최저임금·주휴수당·공제액 계산은 AI가 아니라 앱 코드가 해요.'),
            _step('5', '문서 작성', 'AI가 계산 결과만 보고 사장님 메시지와 노동청 요약서를 써요.'),
            const SizedBox(height: 6),
            Row(children: [
              Icon(
                  GeminiService.hasKey
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  size: 16,
                  color: GeminiService.hasKey ? C.ok : C.danger),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  GeminiService.hasKey
                      ? 'AI 연결됨 ($geminiModel)'
                      : 'API 키 없음: 기본 규칙으로 동작해요',
                  style: const TextStyle(fontSize: 12, color: C.muted),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('기록 관리',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.history_rounded, color: C.muted),
              title: const Text('예시 기록 3건 넣기'),
              subtitle: const Text('타임라인 화면을 보여줄 때 사용',
                  style: TextStyle(color: C.muted, fontSize: 12)),
              onTap: () {
                state.addDemoHistory();
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('예시 기록을 넣었어요')));
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline_rounded, color: C.danger),
              title: const Text('진단 기록 모두 삭제'),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('진단 기록을 지울까요?'),
                    content: const Text('폰에 저장된 진단 기록이 모두 사라져요.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('취소')),
                      TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('삭제')),
                    ],
                  ),
                );
                if (ok == true) state.clearAll();
              },
            ),
            ListTile(
              leading: const Icon(Icons.handshake_rounded, color: C.muted),
              title: const Text('맞손 모드 예시 넣기'),
              subtitle: const Text('사장님·직원 프로필과 지난달부터의 기록',
                  style: TextStyle(color: C.muted, fontSize: 12)),
              onTap: () => tryDo(context, work.addDemo,
                  done: work.shared ? '예시 일터를 넣었어요' : '예시를 넣고 사장님 프로필로 바꿨어요'),
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_forever_rounded, color: C.danger),
              title: const Text('일터 기록 모두 삭제'),
              onTap: () async {
                final ok = await confirmDialog(context, '일터 기록을 지울까요?',
                    '이 폰의 모든 프로필, 계약서, 출퇴근, 명세서가 사라지고 되돌릴 수 없어요.',
                    ok: '삭제');
                if (ok && context.mounted) tryDo(context, work.clearAll);
              },
            ),
          ]),
        ),
        const SizedBox(height: 14),
        const Text(
            'PayGuard의 결과는 자동 계산에 따른 참고 정보이며 법적 효력이 없어요. 휴일근로 가산, 수습 감액, 포괄임금 등은 반영하지 않으니 정확한 판단은 고용노동부 상담으로 확인하세요.',
            style: TextStyle(fontSize: 12, color: C.muted, height: 1.6)),
      ],
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(k, style: const TextStyle(color: C.muted)),
          const Spacer(),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _step(String n, String t, String d) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
              radius: 11,
              backgroundColor: C.surface2,
              child: Text(n,
                  style: const TextStyle(fontSize: 11, color: C.accent))),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(d,
                  style: const TextStyle(
                      fontSize: 12.5, color: C.muted, height: 1.45)),
            ]),
          ),
        ]),
      );
}
