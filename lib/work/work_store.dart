import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'work_models.dart';

/// 저장 방식. 지금은 폰 안에만 저장하고, 서버를 붙일 때 이 인터페이스의 다른 구현으로 바꾼다.
abstract class WorkStore {
  WorkData load();
  Future<void> save(WorkData data);
}

class LocalWorkStore implements WorkStore {
  LocalWorkStore(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'work_v1';

  @override
  WorkData load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return WorkData();
    try {
      return WorkData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      _prefs.setString('${_key}_broken', raw); // 읽지 못한 원본은 지우지 않고 따로 남긴다
      return WorkData();
    }
  }

  @override
  Future<void> save(WorkData data) => _prefs.setString(_key, jsonEncode(data.toJson()));
}
