import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:payguard/models/pay_models.dart' show won;
import 'package:payguard/models/work_models.dart';

/// 근로계약서·급여명세서 PDF
class WorkPdf {
  static Future<pw.Document> _doc() async => pw.Document(
        theme: pw.ThemeData.withFont(
          base: await PdfGoogleFonts.notoSansKRRegular(),
          bold: await PdfGoogleFonts.notoSansKRBold(),
        ),
      );

  static pw.Widget _table(List<(String, String)> rows) => pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.6),
        columnWidths: const {
          0: pw.FixedColumnWidth(120),
          1: pw.FlexColumnWidth()
        },
        children: [
          for (final (k, v) in rows)
            pw.TableRow(children: [
              pw.Container(
                color: PdfColors.grey200,
                padding: const pw.EdgeInsets.all(6),
                child: pw.Text(k,
                    style: pw.TextStyle(
                        fontSize: 10, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Padding(
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
            ]),
        ],
      );

  static pw.Widget _title(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 14),
        child: pw.Center(
            child: pw.Text(t,
                style: pw.TextStyle(
                    fontSize: 20, fontWeight: pw.FontWeight.bold))),
      );

  static pw.Widget _head(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
        child: pw.Text(t,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      );

  static String _sign(String name, DateTime? t) => t == null
      ? '$name            (서명)'
      : '$name   (앱에서 확인 ${ymd(t)} ${hm(t)})';

  static Future<void> contract(Job j, Contract c) async {
    final doc = await _doc();
    final official = c.ownerOk != null;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (_) => [
        _title(official ? '근로계약서' : '근로조건 기록 (직원 작성)'),
        _table([
          ('사업주', j.ownerName),
          ('근로자', j.workerName),
          (
            '계약기간',
            '${ymd(c.startDate)} ~ ${c.endDate == null ? '기간을 정하지 않음' : ymd(c.endDate!)}'
          ),
          ('근무 장소', c.place.isEmpty ? j.shopName : c.place),
          ('업무 내용', c.duties),
          ('근로일', '매주 ${c.days.map((d) => weekdayNames[d]).join(', ')}요일'),
          (
            '근로시간',
            '각 근로일 ${minToClock(c.startMin)} ~ ${minToClock(c.endMin)} (휴게 ${c.breakMin}분, 1일 ${durationText(c.dailyMin)}, 1주 ${durationText(c.weeklyMin)})'
          ),
          ('주휴일', '매주 ${weekdayNames[c.weeklyOff]}요일'),
          ('임금', '시급 ${won(c.hourlyWage)}원, 근로시간 × 시급으로 계산'),
          (
            '수당',
            '주휴수당은 법정 요건을 갖추면 지급${c.fiveOrMore ? ', 연장·야간근로는 50% 가산' : ''}'
          ),
          ('임금 지급', '매월 ${c.payDay}일(전월분), 근로자 명의 계좌로 입금'),
          ('연차유급휴가', '근로기준법이 정하는 바에 따름'),
          ('사회보험', c.insurance.label),
        ]),
        pw.SizedBox(height: 20),
        pw.Text('사업주: ${_sign(j.ownerName, c.ownerOk)}'),
        pw.SizedBox(height: 10),
        pw.Text('근로자: ${_sign(j.workerName, c.workerOk)}'),
        pw.SizedBox(height: 20),
        pw.Text(
            official
                ? '사업주는 이 계약서를 근로자에게 교부합니다. 작성 ${ymd(c.createdAt)}'
                : '사업주의 서명이 없는 개인 기록입니다.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      ],
    ));
    await Printing.sharePdf(
        bytes: await doc.save(), filename: 'PayGuard_계약서.pdf');
  }

  static Future<void> payslip(Job j, Payslip s) async {
    final doc = await _doc();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (_) => [
        _title('${s.year}년 ${s.month}월 급여명세서'),
        _table([
          ('사업장', j.shopName),
          ('성명', j.workerName),
          ('지급일', ymd(s.payDate)),
          ('근로시간', durationText(s.minutes)),
        ]),
        _head('지급 내역'),
        _table([
          ('기본급', '${won(s.base)}원'),
          ('주휴수당', '${won(s.holiday)}원'),
          ('연장·야간 가산', '${won(s.extra)}원'),
          ('지급 합계', '${won(s.gross)}원'),
        ]),
        _head('공제 내역'),
        _table([
          for (final e in s.deductions.entries)
            (Payslip.deductionNames[e.key] ?? e.key, '${won(e.value)}원'),
          ('공제 합계', '${won(s.deducted)}원'),
        ]),
        _head('실수령액  ${won(s.net)}원'),
        _head('계산 방법 (출퇴근 기록 기준)'),
        for (final l in s.lines)
          pw.Text('- $l', style: const pw.TextStyle(fontSize: 9)),
      ],
    ));
    await Printing.sharePdf(
        bytes: await doc.save(),
        filename: 'PayGuard_명세서_${s.year}_${s.month}.pdf');
  }
}
