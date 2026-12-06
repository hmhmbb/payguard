import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:payguard/models/pay_models.dart';

/// 노동청 상담용 요약서 PDF. 이름은 이 화면에서만 입력받아 폰 안에서 PDF에 넣는다 (AI로 보내지 않음).
class PdfExport {
  static Future<void> share(PayRecord r,
      {String name = '', String workplace = ''}) async {
    // 한글 글꼴은 처음 한 번 인터넷에서 받아 캐시한다
    final regular = await PdfGoogleFonts.notoSansKRRegular();
    final bold = await PdfGoogleFonts.notoSansKRBold();
    final d = r.diagnosis;
    final w = r.input;
    final doc =
        pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    final navy = PdfColor.fromHex('#16233F');
    final red = PdfColor.fromHex('#D64545');
    final gray = PdfColor.fromHex('#5A6478');

    String verdictText(Verdict v) => switch (v) {
          Verdict.ok => '준수',
          Verdict.caution => '주의',
          Verdict.violation => '위반 의심',
          Verdict.unknown => '정보 부족',
        };

    pw.Widget row(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                    width: 90,
                    child: pw.Text(k,
                        style: pw.TextStyle(color: gray, fontSize: 10))),
                pw.Expanded(
                    child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
              ]),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 44, 40, 40),
      footer: (c) => pw.Text(
        'PayGuard 자동 진단 결과로, 법적 효력이 있는 판단이 아닙니다. 최종 판단은 고용노동부(1350) 상담으로 확인하세요.',
        style: pw.TextStyle(fontSize: 8, color: gray),
      ),
      build: (c) => [
        pw.Text('노동청 상담용 요약서',
            style: pw.TextStyle(
                fontSize: 20, fontWeight: pw.FontWeight.bold, color: navy)),
        pw.SizedBox(height: 4),
        pw.Text(
            '${w.year ?? '-'}년 ${w.month ?? '-'}월분 급여 · 작성일 ${_date(DateTime.now())}',
            style: pw.TextStyle(fontSize: 10, color: gray)),
        pw.Divider(color: navy, thickness: 1.2),
        row('근로자', name.isEmpty ? '                (서명)' : name),
        row('사업장', workplace.isEmpty ? (w.workplace ?? '') : workplace),
        if (w.hourlyWage != null) row('계약 시급', '${won(w.hourlyWage!)}원'),
        if (w.weeklyHours != null)
          row('1주 소정근로시간',
              '${hoursText(w.weeklyHours!)}시간${w.weeklyDays != null ? ' (주 ${w.weeklyDays}일)' : ''}'),
        if (w.hours != null) row('해당 월 근로시간', '${hoursText(w.hours!)}시간'),
        if (w.gross != null) row('지급 총액', '${won(w.gross!)}원'),
        pw.SizedBox(height: 10),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: red),
              borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text('미지급·과다공제 추정 합계',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
            pw.Text('${won(d.totalMissed)}원',
                style: pw.TextStyle(
                    fontSize: 16, fontWeight: pw.FontWeight.bold, color: red)),
          ]),
        ),
        pw.SizedBox(height: 12),
        pw.Text('항목별 진단 (${d.year}년 최저임금 ${won(d.minWage)}원 기준)',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.SizedBox(height: 6),
        for (final i in d.items)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F3F5F9'),
                borderRadius: pw.BorderRadius.circular(4)),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                      '${i.title} — ${verdictText(i.verdict)}${i.missed > 0 ? ' · ${won(i.missed)}원' : ''}',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          color: i.verdict == Verdict.violation ? red : navy)),
                  pw.Text(i.headline, style: const pw.TextStyle(fontSize: 10)),
                  for (final l in i.lines)
                    pw.Text('· $l',
                        style: pw.TextStyle(fontSize: 9, color: gray)),
                  if (i.law.isNotEmpty)
                    pw.Text('관련 조항: ${i.law}',
                        style: pw.TextStyle(fontSize: 9, color: gray)),
                ]),
          ),
        if ((r.officeText ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 6),
          pw.Text('사실관계 요약',
              style:
                  pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
          pw.SizedBox(height: 4),
          pw.Text(_fill(r.officeText!, name, workplace),
              style: const pw.TextStyle(fontSize: 10, lineSpacing: 3)),
        ],
        pw.SizedBox(height: 10),
        pw.Text('첨부: 근로계약서 사본, 급여명세서 사본, 근무 기록(출퇴근 기록·근무표 등)',
            style: pw.TextStyle(fontSize: 9, color: gray)),
      ],
    ));

    final ym = '${w.year ?? ''}${(w.month ?? 0).toString().padLeft(2, '0')}';
    await Printing.sharePdf(
        bytes: await doc.save(), filename: 'PayGuard_요약서_$ym.pdf');
  }

  /// AI가 비워 둔 ○○○ 자리에 폰에서 입력한 이름·사업장을 채운다
  static String _fill(String t, String name, String workplace) {
    var s = t;
    if (workplace.isNotEmpty) {
      s = s.replaceFirst(RegExp(r'사업장\s*[:：]?\s*○○○'), '사업장: $workplace');
    }
    if (name.isNotEmpty) s = s.replaceAll('○○○', name);
    return s;
  }

  static String fill(String t, String name, String workplace) =>
      _fill(t, name, workplace);

  static String _date(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
}
