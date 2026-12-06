import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'work_models.dart';

/// 저장 방식. 지금은 폰 안에만 저장하고, 서버를 붙일 때 이 인터페이스의 다른 구현으로 바꾼다.
abstract class WorkStore {
  WorkData load();
  Future<void> save(WorkData data);
}

/// 다른 폰과 함께 쓰는 저장소 (구현: lib/work/cloud_store.dart의 CloudWorkStore)
abstract class SharedWorkStore implements WorkStore {
  /// 로그인한 계정 id. 이 폰의 프로필 id로 쓴다
  String get accountId;

  /// 다른 폰에서 일터가 바뀌면 불린다
  void listen(void Function(List<Job> jobs) onJobs);

  /// 초대 코드로 상대의 일터에 들어간다. 실패하면 WorkError
  Future<void> join(String code, Profile me);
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
