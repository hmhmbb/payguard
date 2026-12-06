import 'package:flutter/material.dart';

import 'package:payguard/models/work_models.dart';
import 'package:payguard/widgets/theme.dart';

void snack(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

/// 실행하고 WorkError면 문구를 보여준다. 성공하면 true
bool tryDo(BuildContext context, void Function() f, {String? done}) {
  try {
    f();
    if (done != null) snack(context, done);
    return true;
  } on WorkError catch (e) {
    snack(context, e.message);
    return false;
  }
}

/// tryDo의 비동기 버전 (서버를 기다리는 작업)
Future<bool> tryDoAsync(BuildContext context, Future<void> Function() f,
    {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) snack(context, done);
    return true;
  } on WorkError catch (e) {
    if (context.mounted) snack(context, e.message);
    return false;
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String body,
        {String ok = '확인'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
        ],
      ),
    ) ??
    false;

/// 한 줄 입력. 취소하면 null
Future<String?> askText(BuildContext context, String title, String label,
        {bool number = false, String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _AskDialog(
          title: title, label: label, number: number, initial: initial),
    );

class _AskDialog extends StatefulWidget {
  const _AskDialog(
      {required this.title,
      required this.label,
      required this.number,
      required this.initial});
  final String title;
  final String label;
  final bool number;
  final String initial;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _c,
          autofocus: true,
          keyboardType:
              widget.number ? TextInputType.number : TextInputType.text,
          decoration: InputDecoration(labelText: widget.label),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('취소')),
          TextButton(
              onPressed: () => Navigator.pop(context, _c.text),
              child: const Text('확인')),
        ],
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(text,
            style:
                const TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
      );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.bold = false, this.color});
  final String k;
  final String v;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k,
              style: TextStyle(
                  color: bold ? C.text : C.muted,
                  fontWeight: bold ? FontWeight.w800 : null)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: bold ? 17 : null,
                    color: color)),
          ),
        ]),
      );
}

class Notice extends StatelessWidget {
  const Notice(this.text,
      {super.key, this.color = C.warn, this.icon = Icons.info_rounded});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Box(
          color: color.withValues(alpha: 0.12),
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
                child: Text(text,
                    style: const TextStyle(fontSize: 13, height: 1.45))),
          ]),
        ),
      );
}

class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.month, required this.onChanged});
  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            tooltip: '이전 달',
            onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_left_rounded)),
        Text('${month.year}년 ${month.month}월',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        IconButton(
            tooltip: '다음 달',
            onPressed: () => onChanged(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_right_rounded)),
      ]);
}

/// 값을 누르면 고르는 칸 (날짜·시간)
class PickBox extends StatelessWidget {
  const PickBox(
      {super.key,
      required this.label,
      required this.value,
      required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Box(
        color: C.surface2,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: C.muted)),
          const SizedBox(height: 2),
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      );
}

Future<int?> pickMinutes(BuildContext context, int initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: (initial ~/ 60) % 24, minute: initial % 60),
    builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}
