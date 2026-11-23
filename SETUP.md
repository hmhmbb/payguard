# PayGuard 실행 방법 (Android Studio)

## 1. 프로젝트 만들기
1. zip을 `C:\payguard` 에 풀기
2. 그 폴더에서 터미널(Android Studio 아래 Terminal 탭) 열고:
   ```
   flutter create --org com.example --platforms android .
   ```
   (이미 있는 lib, pubspec.yaml은 덮어쓰지 않아요)
3. 새로 생긴 `test/widget_test.dart` 삭제 (MyApp을 찾는 기본 테스트라 에러남. `test/engine_test.dart`는 남기기)

## 2. 안드로이드 설정 2가지
1. `android_files/AndroidManifest.xml` 을 `android/app/src/main/AndroidManifest.xml` 에 덮어쓰기
2. `android/app/build.gradle.kts` 맨 아래에 추가 (한국어 글자 인식):
   ```kotlin
   dependencies {
       implementation("com.google.mlkit:text-recognition-korean:16.0.1")
   }
   ```

## 3. 패키지 받기
```
flutter pub get
```
버전 충돌이 나면 pubspec.yaml의 dependencies에서 http~path_provider 줄을 지우고:
```
flutter pub add http shared_preferences image_picker google_mlkit_text_recognition pdf printing url_launcher path_provider
```

## 4. API 키 넣고 실행
Run > Edit Configurations > Additional run args:
```
--dart-define=GEMINI_API_KEY=발급받은키
```
키 없이도 실행돼요 (규칙 기반 추출 + 기본 문장으로 동작).

## 5. 계산 테스트
```
flutter test
```
샘플 명세서 계산(최저임금 차액 35,200원 + 주휴수당 206,400원 = 241,600원), 개인정보 마스킹, 규칙 기반 추출을 확인해요.

## 시연용 숨김 기능
- **문서 스캔 화면 제목 길게 누르기**: 샘플 근로계약서·급여명세서를 불러와 실제 OCR→AI 해석을 그대로 돌림
- **기준·정보 탭 > 예시 기록 3건 넣기**: 홈 타임라인 채우기 (그중 8월 기록은 주휴수당 미지급으로 78점)
- `assets/samples/` 의 두 이미지를 모니터에 띄우고 폰 카메라로 찍어도 됨

## 흐름
사진 촬영 → (폰) ML Kit OCR → (폰) 이름·주민번호·연락처·주소·계좌 삭제 → (AI) Gemini가 항목·숫자 구조화 → 확인·수정 화면
→ (앱 코드) 최저임금·주휴수당·4대보험 계산 → 리포트 + AI 코멘트 → (AI) 사장님 메시지·노동청 요약서 → PDF 내보내기·1350·노동상담소 지도
