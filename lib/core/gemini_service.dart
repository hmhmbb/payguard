import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Gemini API(REST) 호출.
///   flutter run --dart-define=GEMINI_API_KEY=발급받은키
/// (Android Studio: Run > Edit Configurations > Additional run args)
class GeminiService {
  static const String apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const String model = String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-3.6-flash');
  static const String fallbackModel =
      String.fromEnvironment('GEMINI_FALLBACK_MODEL', defaultValue: 'gemini-3.5-flash-lite');

  static bool get hasKey => apiKey.isNotEmpty;

  /// 일시적 오류(503/429/5xx)는 한 번 더, 시간 초과·없는 모델이면 바로 예비 모델로.
  Future<String> _generate(String prompt, {bool json = false, bool fast = false, int timeoutSec = 20}) async {
    const retryable = {429, 500, 502, 503, 504};
    final first = fast ? fallbackModel : model;
    final second = fast ? model : fallbackModel;
    final plan = [first, first, second];
    const waits = [0, 1, 0];
    Object? last;
    var skipTo = -1;
    for (var i = 0; i < plan.length; i++) {
      if (i < skipTo) continue;
      if (waits[i] > 0) await Future.delayed(Duration(seconds: waits[i]));
      try {
        return await _call(plan[i], prompt, json: json, timeoutSec: timeoutSec);
      } on GeminiException catch (e) {
        if (e.status == 404 && last != null) break;
        last = e;
        if (e.status == 404) {
          skipTo = 2;
          continue;
        }
        if (!retryable.contains(e.status)) break;
      } on TimeoutException {
        last = GeminiException(0, '응답 시간이 초과됐어요');
        skipTo = 2;
      }
    }
    if (last is GeminiException) throw last;
    throw GeminiException(0, '알 수 없는 오류');
  }

  Future<String> _call(String modelId, String prompt, {bool json = false, int timeoutSec = 20}) async {
    final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent');
    final body = <String, dynamic>{
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {
        if (json) 'responseMimeType': 'application/json',
        'temperature': json ? 0.1 : 0.4,
      },
    };
    final res = await http
        .post(uri,
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey}, body: jsonEncode(body))
        .timeout(Duration(seconds: timeoutSec));
    if (res.statusCode != 200) throw GeminiException(res.statusCode, utf8.decode(res.bodyBytes));
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final candidates = data['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) throw GeminiException(0, 'AI 응답이 비어 있어요');
    final parts = (candidates.first['content']?['parts'] as List?) ?? const [];
    return parts.map((p) => (p as Map)['text'] ?? '').join().trim();
  }

  Map<String, dynamic> _json(String text) {
    final s = text.indexOf('{');
    final e = text.lastIndexOf('}');
    if (s < 0 || e <= s) throw const FormatException('AI 응답에서 JSON을 찾지 못했어요');
    return jsonDecode(text.substring(s, e + 1)) as Map<String, dynamic>;
  }

  /// ① 문서 해석: 마스킹된 OCR 텍스트(계약서·명세서) → 근로조건 숫자
  Future<WorkInput> extract({required String contract, required String payslip}) async {
    final prompt = '''
너는 한국 아르바이트 근로계약서와 급여명세서를 읽는 데이터 추출기야.
아래 텍스트는 사진을 OCR로 읽은 것이라 줄 순서가 섞이거나 오타가 있을 수 있어. 표의 항목명과 숫자를 짝지어 해석해.
개인정보와 사업장명은 [이름], [사업장] 등으로 지워져 있어.

[근로계약서]
${contract.isEmpty ? '(없음)' : contract}

[급여명세서]
${payslip.isEmpty ? '(없음)' : payslip}

규칙:
- 문서에 적힌 값만 써. 없거나 확실하지 않으면 null. 추측해서 계산하지 마.
- 단, "1일 5시간, 주 5일"처럼 적혀 있으면 weeklyHours는 곱한 값(25)으로 써.
- 금액은 원 단위 정수, 시간은 숫자만.
- holidayWeeks: 명세서에 주휴수당 계산 주 수(예: "5시간×4주")가 있을 때만.
- bizTax: "사업소득세", "3.3%", "원천징수(3.3%)"처럼 3.3% 공제 합계(지방세 포함).
- year/month: 급여명세서의 귀속 연월.

JSON 객체 하나만 출력:
{"year": 숫자, "month": 숫자, "hourlyWage": 계약 시급, "weeklyHours": 1주 소정근로시간,
 "weeklyDays": 1주 근무일수, "monthlyHours": 이번 달 실제 근로시간, "holidayWeeks": 숫자 또는 null,
 "paidBase": 기본급, "paidHoliday": 주휴수당 또는 null, "paidTotal": 지급총액,
 "pension": 국민연금, "health": 건강보험, "ltc": 장기요양보험, "employment": 고용보험,
 "incomeTax": 소득세, "localTax": 지방소득세, "bizTax": 3.3% 공제액, "netPay": 실수령액}
''';
    return WorkInput.fromJson(_json(await _generate(prompt, json: true, timeoutSec: 25)));
  }

  /// ② 진단 코멘트 (2~3문장). 계산은 앱이 이미 끝냈고 AI는 설명만 한다.
  Future<String> comment(Diagnosis d) async {
    final prompt = '''
너는 아르바이트생의 급여를 점검해 주는 앱 "PayGuard"의 노무 도우미야.
앱이 근로기준법 기준으로 이미 계산한 진단 결과야 (개인정보 없음):
${jsonEncode(_facts(d))}

규칙:
- 한국어 2~3문장, 친근한 존댓말, 마크다운·이모지 금지.
- "법률 상담을 받으세요" 같은 원론 대신, 놓친 돈이 얼마이고 가장 먼저 무엇을 하면 되는지 말해.
- 금액은 위 데이터에 있는 숫자만 그대로 써. 새로 계산하거나 지어내지 마.
- 위반이 없으면 안심시키고, 다음 달에도 확인하라고 짧게 말해.
''';
    return _generate(prompt, fast: true, timeoutSec: 25);
  }

  /// ③ 권리 구제 문서: 사장님 대화용 메시지 + 노동청 상담용 요약
  Future<({String boss, String office})> documents(Diagnosis d, {required int? year, required int? month}) async {
    final prompt = '''
너는 아르바이트생이 밀린 임금을 정중하게 요구하도록 돕는 노무 도우미야.
앱이 계산한 진단 결과 (${year ?? '-'}년 ${month ?? '-'}월분, 개인정보 없음):
${jsonEncode(_facts(d))}

두 문서를 써:
1. boss: 사장님께 보낼 문자 메시지. 감정적 표현 없이 정중하게, 항목별 금액과 근거 법 조항을 짧게, 지급 요청과 확인 부탁으로 끝내. 6~8문장.
2. office: 고용노동부 상담(1350) 또는 진정 때 쓸 사실관계 요약. "1. 근로조건 / 2. 지급 내역 / 3. 위반 의심 사항과 금액 / 4. 요청 사항" 순서의 짧은 개조식.

규칙:
- 금액·시간·조항은 위 데이터에 있는 것만 그대로 써. 새 숫자를 만들지 마.
- 이름·사업장명이 필요한 자리는 "○○○"로 비워 둬.
- 마크다운 기호(#, **) 없이 일반 텍스트로.

JSON 하나만 출력: {"boss": "...", "office": "..."}
''';
    final j = _json(await _generate(prompt, json: true, timeoutSec: 30));
    return (boss: (j['boss'] ?? '').toString().trim(), office: (j['office'] ?? '').toString().trim());
  }

  Map<String, dynamic> _facts(Diagnosis d) => {
        '기준연도': d.year,
        '최저임금_시급': d.minWage,
        '안전점수': d.score,
        '총_놓친금액_원': d.totalMissed,
        '항목': [
          for (final i in d.items)
            {
              '항목': i.title,
              '판정': switch (i.verdict) {
                Verdict.ok => '준수',
                Verdict.caution => '주의',
                Verdict.violation => '위반 의심',
                Verdict.unknown => '정보 부족',
              },
              '결론': i.headline,
              '계산근거': i.lines,
              '놓친금액_원': i.missed,
              '관련조항': i.law,
            }
        ],
      };
}

class GeminiException implements Exception {
  GeminiException(this.status, this.body);
  final int status;
  final String body;

  String get friendly => switch (status) {
        503 => 'AI 서버가 혼잡해요 (503)',
        429 => '요청 한도를 넘었어요 (429)',
        500 || 502 || 504 => 'AI 서버 오류예요 ($status)',
        400 || 401 || 403 => 'API 키를 확인해 주세요 ($status)',
        404 => '모델 이름을 찾지 못했어요 (404)',
        0 => body,
        _ => 'AI 호출 실패 ($status)',
      };

  @override
  String toString() => friendly;
}
