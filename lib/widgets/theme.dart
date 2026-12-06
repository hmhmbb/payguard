import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:payguard/models/pay_models.dart';

class C {
  static const bg = Color(0xFF0E1A30);
  static const surface = Color(0xFF172644);
  static const surface2 = Color(0xFF203258);
  static const line = Color(0xFF2B3E66);
  static const primary = Color(0xFFA9CBFF); // 연하늘 버튼
  static const onPrimary = Color(0xFF0E1A30);
  static const accent = Color(0xFF8FB8FF);
  static const text = Color(0xFFF2F5FA);
  static const muted = Color(0xFF9AA8C2);
  static const ok = Color(0xFF46D39A);
  static const warn = Color(0xFFFFC24B);
  static const danger = Color(0xFFFF6B6B);

  static Color of(Verdict v) => switch (v) {
        Verdict.ok => ok,
        Verdict.caution => warn,
        Verdict.violation => danger,
        Verdict.unknown => muted,
      };

  static String label(Verdict v) => switch (v) {
        Verdict.ok => '안전',
        Verdict.caution => '주의',
        Verdict.violation => '위반 의심',
        Verdict.unknown => '정보 부족',
      };

  static IconData icon(Verdict v) => switch (v) {
        Verdict.ok => Icons.verified_rounded,
        Verdict.caution => Icons.error_rounded,
        Verdict.violation => Icons.report_rounded,
        Verdict.unknown => Icons.help_rounded,
      };
}

ThemeData buildTheme() {
  final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: C.primary);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: base.colorScheme.copyWith(
        primary: C.primary, onPrimary: C.onPrimary, surface: C.surface),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      foregroundColor: C.text,
      elevation: 0,
      centerTitle: true,
      titleTextStyle:
          TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text),
    ),
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      isDense: true,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      labelStyle: const TextStyle(color: C.muted),
      suffixStyle: const TextStyle(color: C.muted),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.surface,
      indicatorColor: C.surface2,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? C.primary : C.muted)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontSize: 12,
          color: s.contains(WidgetState.selected) ? C.primary : C.muted,
          fontWeight: FontWeight.w600)),
    ),
  );
}

class Box extends StatelessWidget {
  const Box(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.color = C.surface,
      this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}

class BigButton extends StatelessWidget {
  const BigButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.icon,
      this.outlined = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
          Flexible(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700))),
        ]);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: outlined
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                  foregroundColor: C.primary,
                  side: const BorderSide(color: C.line),
                  shape: shape),
              child: child)
          : FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                  backgroundColor: C.primary,
                  foregroundColor: C.onPrimary,
                  shape: shape),
              child: child),
    );
  }
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.verified_user_rounded, color: C.accent, size: size + 4),
        const SizedBox(width: 6),
        Text('PayGuard',
            style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w800,
                color: C.text,
                letterSpacing: -0.3)),
      ]);
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = C.accent});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      );
}

/// 반원형 안전 점수 게이지 (시안 3번 화면)
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({super.key, required this.score, this.size = 200});
  final int score;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size * 0.62,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: score.toDouble()),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => CustomPaint(
            painter: _GaugePainter(v / 100),
            child: Align(
              alignment: const Alignment(0, 0.55),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('안전 점수',
                    style: TextStyle(fontSize: 12, color: C.muted)),
                Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('${v.round()}',
                          style: const TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.w900,
                              height: 1.1)),
                      const Text('/100',
                          style: TextStyle(fontSize: 14, color: C.muted)),
                    ]),
              ]),
            ),
          ),
        ),
      );
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final r = size.width / 2 - stroke;
    final center = Offset(size.width / 2, r + stroke);
    final rect = Rect.fromCircle(center: center, radius: r);
    final bg = Paint()
      ..color = C.surface2
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, bg);
    if (t <= 0) return;
    final fg = Paint()
      ..shader = const SweepGradient(
        startAngle: math.pi,
        endAngle: math.pi * 2,
        colors: [C.danger, C.warn, C.ok],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi * t.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.t != t;
}
