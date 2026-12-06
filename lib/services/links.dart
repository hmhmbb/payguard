import 'package:url_launcher/url_launcher.dart';

/// 전화·문자·지도·웹 열기
class Links {
  static Future<bool> _open(Uri u) async {
    try {
      return await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> call(String number) =>
      _open(Uri(scheme: 'tel', path: number));

  static Future<bool> sms(String body) =>
      _open(Uri.parse('sms:?body=${Uri.encodeComponent(body)}'));

  static Future<bool> web(String url) => _open(Uri.parse(url));

  /// 지도 앱에서 "내 주변" 검색. 지도 앱이 없으면 웹 지도로.
  static Future<bool> mapSearch(String query) async {
    final q = Uri.encodeComponent(query);
    if (await _open(Uri.parse('geo:0,0?q=$q'))) return true;
    return _open(
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'));
  }
}
