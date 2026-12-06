import 'package:flutter/material.dart';

import 'package:payguard/services/links.dart';
import 'package:payguard/widgets/theme.dart';

/// 도움받기: 상담 창구와 주변 노동상담소 찾기
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    void fail() => ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('앱을 열지 못했어요')));
    Widget item(IconData icon, String title, String sub,
            Future<bool> Function() go) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Box(
            onTap: () async {
              if (!await go()) fail();
            },
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: C.surface2, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: C.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(sub,
                          style: const TextStyle(
                              fontSize: 12.5, color: C.muted, height: 1.4)),
                    ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.muted),
            ]),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        const Text('도움받기',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('혼자 해결하기 어렵다면 무료로 도와주는 곳이 있어요.',
            style: TextStyle(color: C.muted)),
        const SizedBox(height: 18),
        const Text('내 주변에서 찾기',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        item(Icons.location_on_rounded, '무료 노동상담소', '지도에서 내 주변 노동상담소 검색',
            () => Links.mapSearch('노동상담소')),
        item(Icons.apartment_rounded, '근로자종합지원센터', '지자체가 운영하는 노동권익센터 검색',
            () => Links.mapSearch('근로자종합지원센터')),
        item(Icons.account_balance_rounded, '지방고용노동청·지청', '임금체불 진정을 접수하는 곳',
            () => Links.mapSearch('고용노동지청')),
        const SizedBox(height: 14),
        const Text('전화 상담',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        item(Icons.phone_in_talk_rounded, '고용노동부 고객상담센터 1350',
            '임금체불·최저임금·주휴수당 상담', () => Links.call('1350')),
        item(Icons.balance_rounded, '대한법률구조공단 132', '체불 임금 소송 무료 법률 지원',
            () => Links.call('132')),
        const SizedBox(height: 14),
        const Text('알아두면 좋은 것',
            style: TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
        const SizedBox(height: 10),
        Box(
          child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Fact('주휴수당', '1주 15시간 이상 일하고 그 주 소정근로일을 개근하면, 하루치 임금을 더 받아요.'),
                _Fact('최저임금', '수습 3개월 이내라도 1년 미만 계약이거나 단순노무직이면 감액할 수 없어요.'),
                _Fact('근로계약서',
                    '사업주는 계약서를 써서 근로자에게 줘야 해요. 안 주면 500만 원 이하 벌금 대상이에요.'),
                _Fact('3.3% 공제', '사장 지시에 따라 정해진 시간에 일했다면 프리랜서가 아니라 근로자예요.'),
                _Fact('증거 보관',
                    '계약서·명세서·근무표·출퇴근 기록·문자를 사진으로 남겨 두세요. 임금 청구는 3년 안에 해야 해요.'),
              ]),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.title, this.body);
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(body,
              style:
                  const TextStyle(fontSize: 13, color: C.muted, height: 1.5)),
        ]),
      );
}
