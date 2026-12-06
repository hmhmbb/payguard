import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:payguard/models/work_models.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/screens/work/attendance_tab.dart';
import 'package:payguard/widgets/common.dart';
import 'package:payguard/screens/work/job_page.dart';
import 'package:payguard/screens/work/start_page.dart';

/// 홈: 내 일터 목록과 할 일
class JobsPage extends StatelessWidget {
  const JobsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    final me = work.me;
    if (me == null) return const SizedBox.shrink();
    final owner = me.role == Role.owner;
    final jobs = work.jobs;
    final todos = work.todos;
    void open(Job j, [int tab = 0, DateTime? month]) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => JobPage(job: j, tab: tab, month: month)));
    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(children: [
            const Logo(),
            const Spacer(),
            ActionChip(
              avatar: Icon(
                  owner ? Icons.storefront_rounded : Icons.badge_rounded,
                  size: 18,
                  color: C.accent),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(me.name, overflow: TextOverflow.ellipsis),
              ),
              tooltip: '프로필 바꾸기',
              backgroundColor: C.surface2,
              side: BorderSide.none,
              onPressed: () => showProfiles(context),
            ),
          ]),
          const SizedBox(height: 16),
          Text(owner ? '우리 매장 직원' : '내 일터',
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          if (todos.isNotEmpty) ...[
            const SectionTitle('할 일'),
            for (final t in todos)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Box(
                  color: C.warn.withValues(alpha: 0.12),
                  padding: const EdgeInsets.all(12),
                  onTap: () => open(t.job, t.tab, t.month),
                  child: Row(children: [
                    const Icon(Icons.notifications_active_rounded,
                        color: C.warn, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t.text)),
                    const Icon(Icons.chevron_right_rounded, color: C.muted),
                  ]),
                ),
              ),
          ],
          const SizedBox(height: 14),
          if (jobs.isEmpty)
            Box(
              child: Text(
                  owner
                      ? '직원을 추가하면 계약서, 출퇴근, 명세서를 만들 수 있어요. 직원이 앱을 쓰지 않아도 돼요.'
                      : '일터를 추가하면 출퇴근을 기록할 수 있어요. 사장님이 앱을 쓰지 않아도 돼요.',
                  style: const TextStyle(color: C.muted, height: 1.6)),
            ),
          for (final j in jobs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Box(
                onTap: () => open(j),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(owner ? j.workerName : j.shopName,
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w800)),
                        ),
                        Tag(j.modeLabel, color: j.linked ? C.ok : C.accent),
                      ]),
                      const SizedBox(height: 4),
                      Text(owner ? j.shopName : '사장님 ${j.ownerName}',
                          style: const TextStyle(color: C.muted)),
                      const SizedBox(height: 12),
                      ClockPanel(job: j),
                    ]),
              ),
            ),
          const SizedBox(height: 6),
          BigButton(
            label: owner ? '직원 추가' : '일터 추가',
            icon: Icons.add_rounded,
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => AddJobPage())),
          ),
          const SizedBox(height: 10),
          BigButton(
            label: '초대 코드 입력',
            icon: Icons.handshake_rounded,
            outlined: true,
            onPressed: () async {
              final code = await askText(context, '초대 코드 입력', '6자리 코드');
              if (code == null || !context.mounted) return;
              await tryDoAsync(context, () => work.joinCode(code),
                  done: '연결됐어요. 이제 맞손 모드예요');
            },
          ),
        ]);
  }
}

/// 일터(직원) 추가: 혼자 모드와 맞손 모드 중 고른다
class AddJobPage extends StatefulWidget {
  const AddJobPage({super.key});

  @override
  State<AddJobPage> createState() => _AddJobPageState();
}

class _AddJobPageState extends State<AddJobPage> {
  WorkViewModel get work => context.read<WorkViewModel>();
  final _shop = TextEditingController();
  final _other = TextEditingController();
  bool together = false;

  @override
  void dispose() {
    _shop.dispose();
    _other.dispose();
    super.dispose();
  }

  void _add() {
    Job? j;
    if (!tryDo(
        context,
        () => j = work.addJob(
            shopName: _shop.text,
            otherName: _other.text,
            together: together))) {
      return;
    }
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => JobPage(job: j!, tab: 1)));
  }

  @override
  Widget build(BuildContext context) {
    final other = work.me!.role.other.label;
    return Scaffold(
      appBar:
          AppBar(title: Text(work.me!.role == Role.owner ? '직원 추가' : '일터 추가')),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const SectionTitle('어떻게 쓸까요?'),
            _mode(false, Icons.person_rounded, '혼자 모드',
                '나만 기록해요. $other은 앱을 쓰지 않아도 되고, 나중에 연결할 수 있어요.'),
            const SizedBox(height: 10),
            _mode(true, Icons.handshake_rounded, '맞손 모드',
                '초대 코드로 연결해 계약서, 출퇴근, 명세서를 서로 확인해요.'),
            const SectionTitle('기본 정보'),
            TextField(
                controller: _shop,
                decoration: const InputDecoration(labelText: '매장 이름')),
            const SizedBox(height: 10),
            TextField(
                controller: _other,
                decoration: InputDecoration(labelText: '$other 이름 (선택)')),
            const SizedBox(height: 20),
            BigButton(label: '추가하기', onPressed: _add),
          ]),
    );
  }

  Widget _mode(bool v, IconData icon, String title, String sub) {
    final on = together == v;
    return Box(
      color: on ? C.surface2 : C.surface,
      onTap: () => setState(() => together = v),
      child: Row(children: [
        Icon(icon, color: on ? C.primary : C.muted, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(sub,
                style: const TextStyle(
                    fontSize: 13, color: C.muted, height: 1.45)),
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
