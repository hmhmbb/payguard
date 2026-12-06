import 'package:firebase_core/firebase_core.dart';

/// Firebase 연결 정보 (수업 10장의 firebase_config.dart와 같은 역할).
/// 값은 저장소에 올리지 않고, 실행할 때 파일로 넣는다.
///   flutter run --dart-define-from-file=firebase.local.json
/// firebase.local.json 은 google-services.json에서 값 네 개를 옮긴 파일이다 (.gitignore에 등록).
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

/// 값이 없으면 Firebase 없이 이 폰에만 저장한다
const bool useFirebase = _apiKey != '' && _appId != '' && _projectId != '';

const firebaseOptions = FirebaseOptions(
  apiKey: _apiKey,
  appId: _appId,
  messagingSenderId: _senderId,
  projectId: _projectId,
);
