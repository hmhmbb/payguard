import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:payguard/models/work_models.dart';

/// 일터 데이터를 가져오고 저장하는 객체 (Repository).
/// WorkViewModel은 이 인터페이스만 알고, 실제 저장 위치는 몰라도 된다.
///   - LocalWorkRepository: 이 폰에만 저장 (SharedPreferences)
///   - CloudWorkRepository: Firebase에 저장해 상대 폰과 공유 (cloud_work_repository.dart)
abstract class WorkRepository {
  WorkData load();
  Future<void> save(WorkData data);

  /// 로그인한 계정 id. 폰 안에만 저장할 때는 null
  String? get accountId => null;

  /// 상대 폰에서 일터가 바뀌면 onJobs를 부른다 (폰 안 저장은 할 일 없음)
  void listen(void Function(List<Job> jobs) onJobs) {}

  /// 초대 코드로 상대 폰의 일터에 들어간다
  Future<void> join(String code, Profile me) async =>
      throw WorkError('다른 폰과 연결하려면 Firebase 설정이 필요해요');
}

class LocalWorkRepository extends WorkRepository {
  LocalWorkRepository(this._prefs);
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
  Future<void> save(WorkData data) =>
      _prefs.setString(_key, jsonEncode(data.toJson()));
}
