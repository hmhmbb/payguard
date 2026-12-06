/// AI(Gemini) 설정 (수업 11장의 ai_config.dart와 같은 역할). 모델 이름은 자주 바뀌어서 여기 한곳에만 둔다.
/// 키는 실행할 때 넣는다:  flutter run --dart-define=GEMINI_API_KEY=발급받은키
const geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

/// 기본 모델과, 실패했을 때 한 번 더 시도할 예비 모델
const geminiModel =
    String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-3.6-flash');
const geminiFallbackModel = String.fromEnvironment('GEMINI_FALLBACK_MODEL',
    defaultValue: 'gemini-3.5-flash-lite');
