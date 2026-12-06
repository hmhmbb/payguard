import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/work_models.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/widgets/common.dart';

/// 처음 화면 또는 프로필 추가: 이름과 역할을 고른다
class StartPage extends StatefulWidget {
  const StartPage({super.key, this.adding = false});
  final bool adding;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final _name = TextEditingController();
  Role role = Role.worker;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _go() {
    if (tryDo(context,
            () => context.read<WorkViewModel>().addProfile(_name.text, role)) &&
        widget.adding) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    return Scaffold(
      appBar: widget.adding ? AppBar(title: const Text('프로필 추가')) : null,
      body: SafeArea(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            children: [
              if (!widget.adding) ...[
                const Logo(size: 26),
                const SizedBox(height: 20),
                const Text('사장님과 직원이\n같이 남기는 근무 기록',
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        height: 1.35)),
                const SizedBox(height: 8),
                const Text('계약서부터 출퇴근, 급여명세서까지 한곳에서 만들어요. 혼자 써도 되고 둘이 연결해도 돼요.',
                    style: TextStyle(color: C.muted, height: 1.6)),
              ],
              const SectionTitle('나는 누구인가요?'),
              _roleCard(
                  Role.worker, Icons.badge_rounded, '출퇴근을 기록하고 받은 급여를 확인해요'),
              const SizedBox(height: 10),
              _roleCard(
                  Role.owner, Icons.storefront_rounded, '계약서와 급여명세서를 쉽게 만들어요'),
              const SectionTitle('이름'),
              TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '계약서에 쓸 이름')),
              const SizedBox(height: 20),
              BigButton(label: '시작하기', onPressed: _go),
              const SizedBox(height: 12),
              Text(
                  work.shared
                      ? '상대도 PayGuard를 설치하면 초대 코드로 같은 일터를 함께 볼 수 있어요.'
                      : '지금은 이 폰에만 저장돼요. 사장님과 직원 프로필을 둘 다 만들어 바꿔 가며 볼 수 있어요.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12, color: C.muted, height: 1.5)),
              if (!widget.adding)
                TextButton(
                  onPressed: () => tryDo(context, work.addDemo),
                  child: const Text('예시 데이터로 둘러보기',
                      style: TextStyle(color: C.muted)),
                ),
            ]),
      ),
    );
  }

  Widget _roleCard(Role r, IconData icon, String sub) {
    final on = role == r;
    return Box(
      color: on ? C.surface2 : C.surface,
      onTap: () => setState(() => role = r),
      child: Row(children: [
        Icon(icon, color: on ? C.primary : C.muted, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.label,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(sub, style: const TextStyle(fontSize: 13, color: C.muted)),
          ]),
        ),
        Icon(
            on
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            color: on ? C.primary : C.muted),
      ]),
    );
  }
}

/// 프로필 바꾸기
void showProfiles(BuildContext context) {
  final work = context.read<WorkViewModel>();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.surface,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        const ListTile(
            title:
                Text('프로필 바꾸기', style: TextStyle(fontWeight: FontWeight.w800))),
        for (final p in work.data.profiles)
          ListTile(
            leading: Icon(
                p.role == Role.owner
                    ? Icons.storefront_rounded
                    : Icons.badge_rounded,
                color: C.accent),
            title: Text(p.name),
            subtitle:
                Text(p.role.label, style: const TextStyle(color: C.muted)),
            trailing: p == work.me
                ? const Icon(Icons.check_rounded, color: C.ok)
                : null,
            onTap: () {
              Navigator.pop(c);
              work.switchTo(p);
            },
          ),
        // Firebase 모드는 계정 하나에 프로필 하나
        if (!work.shared)
          ListTile(
            leading: const Icon(Icons.person_add_rounded, color: C.muted),
            title: const Text('프로필 추가'),
            onTap: () {
              Navigator.pop(c);
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const StartPage(adding: true)));
            },
          ),
      ]),
    ),
  );
}
