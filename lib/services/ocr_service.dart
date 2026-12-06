import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// 사진 → 글자. Google ML Kit 한국어 인식기로 폰 안에서 처리한다 (사진은 서버로 나가지 않음).
/// Android: android/app/build.gradle.kts 에
///   implementation("com.google.mlkit:text-recognition-korean:16.0.1") 가 있어야 한다.
class OcrService {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.korean);

  Future<String> readFile(String path) async {
    final result =
        await _recognizer.processImage(InputImage.fromFilePath(path));
    // 표 형태 문서는 블록 순서가 뒤섞이기 쉬워 위→아래, 왼→오 순으로 줄을 다시 정렬한다
    final lines = <TextLine>[for (final b in result.blocks) ...b.lines];
    lines.sort((a, b) {
      final dy = a.boundingBox.center.dy - b.boundingBox.center.dy;
      if (dy.abs() > a.boundingBox.height * 0.6) return dy.sign.toInt();
      return a.boundingBox.left.compareTo(b.boundingBox.left);
    });
    final out = StringBuffer();
    double? lastY;
    for (final l in lines) {
      final y = l.boundingBox.center.dy;
      if (lastY != null) {
        out.write((y - lastY).abs() > l.boundingBox.height * 0.6 ? '\n' : '  ');
      }
      out.write(l.text);
      lastY = y;
    }
    return out.toString().trim();
  }

  void dispose() => _recognizer.close();
}
