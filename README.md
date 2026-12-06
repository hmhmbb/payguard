# PayGuard (6팀)

알바생과 사장님이 함께 쓰는 급여 확인 앱입니다.

- **일터 기록**: 근로계약서, 출퇴근, 급여명세서를 기록하고 법정 기준(최저임금, 주휴수당, 4대보험)으로 계산합니다.
  - 개인 모드: 내 폰에만 기록합니다.
  - 그룹 모드: 초대 코드로 사장님 폰과 직원 폰을 연결하고, 서로 확인한 이력을 남깁니다.
- **사진 진단**: 명세서·계약서 사진 → 폰에서 OCR과 개인정보 가리기 → Gemini로 항목 정리 → 앱 코드로 계산 → 리포트, PDF.

## 폴더 구조 (MVVM + Provider)

```
lib/
  main.dart          앱 시작. MultiProvider로 ViewModel 두 개를 제공
  config/            설정값 (firebase_config.dart, ai_config.dart)
  models/            데이터 클래스 (pay_models, work_models, labor_rules)
  logic/             계산·변환 (pay_engine, payroll, privacy, local_parser, fallback_text)
  services/          외부 기능 (gemini_service, ocr_service, pdf_export, work_pdf, links)
  repositories/      저장소 (WorkRepository → LocalWorkRepository / CloudWorkRepository)
  viewmodels/        상태와 동작 (WorkViewModel, DiagnosisViewModel)
  screens/           화면 (screens/work/는 일터 화면)
  widgets/           공통 위젯과 테마
```

화면은 `context.watch<ViewModel>()`로 상태를 읽고, 버튼에서는 `context.read<ViewModel>()`로 함수를 부릅니다.
ViewModel은 Repository만 알고, 실제 저장 위치(폰 / Firebase)는 모릅니다.

## 실행

```
flutter pub get
flutter run
```

키 없이도 실행됩니다. 이때 일터 기록은 이 폰에만 저장되고, 사진 진단은 규칙 기반 추출과 기본 문장으로 동작합니다.

### Gemini 사용 (선택)

```
flutter run --dart-define=GEMINI_API_KEY=발급받은키
```

### Firebase로 두 폰 연결 (선택)

1. Firebase 콘솔에서 Android 앱을 등록하고, Authentication의 **익명 로그인**과 **Firestore**를 켭니다.
2. `firestore.rules` 내용을 Firestore 보안 규칙에 붙여 넣습니다.
3. 프로젝트 폴더에 `firebase.local.json`을 만듭니다 (깃에 올리지 않음):
   ```json
   {
     "FIREBASE_API_KEY": "...",
     "FIREBASE_APP_ID": "...",
     "FIREBASE_SENDER_ID": "...",
     "FIREBASE_PROJECT_ID": "..."
   }
   ```
4. 실행:
   ```
   flutter run --dart-define-from-file=firebase.local.json --dart-define=GEMINI_API_KEY=발급받은키
   ```

Firebase 연결에 실패하면 자동으로 폰 안 저장으로 실행됩니다.

## 테스트

```
flutter test
```

급여 계산, 개인정보 가리기, 규칙 기반 추출, 그룹 모드 권한 검사 등을 확인합니다.

Android Studio 처음 설정과 시연용 기능은 [SETUP.md](SETUP.md)에 있습니다.
