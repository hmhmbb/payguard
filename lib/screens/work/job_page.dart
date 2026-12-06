import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'package:payguard/models/work_models.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';
import 'package:payguard/screens/work/attendance_tab.dart';
import 'package:payguard/widgets/common.dart';
import 'package:payguard/screens/work/contract_tab.dart';
import 'package:payguard/screens/work/pay_tab.dart';

/// 일터 하나: 출퇴근 / 계약서 / 급여
class JobPage extends StatelessWidget {
  const JobPage({super.key, required this.job, this.tab = 0, this.month});
  final Job job;
  final int tab;
  final DateTime? month;

  @override
  Widget build(BuildContext context) {
    final work = context.watch<WorkViewModel>();
    if (job.roleOf(work.me?.id ?? '') == null ||
        !work.data.jobs.contains(job)) {
      return const Scaffold();
    }
    final owner = work.role(job) == Role.owner;
    return DefaultTabController(
      length: 3,
      initialIndex: tab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(owner ? job.workerName : job.shopName),
          actions: [
            if (!job.linked)
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, v),
                itemBuilder: (_) => [
                  if (job.inviteCode == null)
                    PopupMenuItem(
                        value: 'invite',
                        child: Text('${work.role(job).other.label} 초대하기')),
                  if (job.inviteCode != null)
                    const PopupMenuItem(value: 'cancel', child: Text('초대 취소')),
                  const PopupMenuItem(value: 'delete', child: Text('이 일터 삭제')),
                ],
              ),
          ],
          bottom: const TabBar(
              tabs: [Tab(text: '출퇴근'), Tab(text: '계약서'), Tab(text: '급여')]),
        ),
        body: Column(children: [
          if (job.inviteCode != null) _invite(context),
          Expanded(
            child: TabBarView(children: [
              AttendanceTab(job: job, month: month),
              ContractTab(job: job),
              PayTab(job: job, month: month),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _invite(BuildContext context) {
    final work = context.read<WorkViewModel>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Box(
        color: C.surface2,
        onTap: () {
          Clipboard.setData(ClipboardData(text: job.inviteCode!));
          snack(context, '초대 코드를 복사했어요');
        },
        child: Row(children: [
          const Icon(Icons.handshake_rounded, color: C.accent),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${work.role(job).other.label}에게 알려 줄 초대 코드',
                  style: const TextStyle(fontSize: 12, color: C.muted)),
              Text(job.inviteCode!,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4)),
              Text(
                  work.shared
                      ? '상대 폰의 PayGuard에서 [초대 코드 입력]에 넣으면 연결돼요'
                      : '지금은 이 폰의 다른 프로필에서만 입력할 수 있어요',
                  style: const TextStyle(fontSize: 11, color: C.muted)),
            ]),
          ),
          const Icon(Icons.copy_rounded, size: 18, color: C.muted),
        ]),
      ),
    );
  }

  Future<void> _menu(BuildContext context, String v) async {
    final work = context.read<WorkViewModel>();
    if (v == 'invite') tryDo(context, () => work.invite(job));
    if (v == 'cancel') tryDo(context, () => work.cancelInvite(job));
    if (v == 'delete') {
      final ok = await confirmDialog(
          context, '이 일터를 지울까요?', '계약서, 출퇴근, 급여 기록이 모두 사라지고 되돌릴 수 없어요.',
          ok: '삭제');
      if (!ok || !context.mounted) return;
      if (tryDo(context, () => work.deleteJob(job))) Navigator.pop(context);
    }
  }
}
