import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'work_models.dart';
import 'work_state.dart' show WorkError;
import 'work_store.dart';

/// Firebase 설정. 키를 저장소에 올리지 않으려고 실행할 때 받는다.
///   flutter run --dart-define-from-file=firebase.local.json
/// 값이 없으면 앱은 예전처럼 이 폰에만 저장한다 (LocalWorkStore).
class CloudConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  static bool get enabled => apiKey.isNotEmpty && appId.isNotEmpty && projectId.isNotEmpty;

  static FirebaseOptions get options =>
      const FirebaseOptions(apiKey: apiKey, appId: appId, messagingSenderId: senderId, projectId: projectId);
}

/// Firestore에 저장해 사장님 폰과 직원 폰이 같은 일터를 본다.
///
/// 구조 (보안 규칙: firestore.rules)
///   users/{uid}       내 프로필 {name, role}
///   jobs/{jobId}      일터. members(참여한 계정 uid 목록)에 든 사람만 읽고 쓴다.
///                     contracts / shifts / slips 는 {id: 내용} 맵이라 항목마다 따로 고쳐져서
///                     두 사람이 동시에 다른 기록을 고쳐도 서로 덮어쓰지 않는다.
///   invites/{code}    초대 코드 → {jobId, need(상대 역할), by(만든 사람)}
class CloudWorkStore implements SharedWorkStore {
  CloudWorkStore._(this._db, this.accountId, this._data);

  final FirebaseFirestore _db;
  @override
  final String accountId;
  final WorkData _data;

  /// 마지막으로 서버와 맞춘 상태 (일터 id → 항목별 JSON). 바뀐 항목만 보내는 데 쓴다.
  final Map<String, Map<String, String>> _sent = {};
  final Map<String, List<String>> _members = {};
  String? _sentProfile;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  static const _lists = ['contracts', 'shifts', 'slips'];
  static const _fields = ['shopName', 'ownerName', 'workerName', 'ownerId', 'workerId', 'inviteCode'];

  /// 익명 로그인 → 내 프로필과 일터를 읽어 온다
  static Future<CloudWorkStore> open() async {
    await Firebase.initializeApp(options: CloudConfig.options);
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    final store = CloudWorkStore._(FirebaseFirestore.instance, user.uid, WorkData());
    final me = await store._db.doc('users/${user.uid}').get();
    if (me.exists) {
      final p = Profile.fromJson({...me.data()!, 'id': user.uid});
      store._data.profiles.add(p);
      store._data.currentId = p.id;
      store._sentProfile = jsonEncode(p.toJson());
    }
    for (final d in (await store._query.get()).docs) {
      store._data.jobs.add(store._read(d));
    }
    return store;
  }

  Query<Map<String, dynamic>> get _query => _db.collection('jobs').where('members', arrayContains: accountId);
  DocumentReference<Map<String, dynamic>> _job(String id) => _db.collection('jobs').doc(id);
  DocumentReference<Map<String, dynamic>> _invite(String code) => _db.collection('invites').doc(code);

  @override
  WorkData load() => _data;

  // ───────── 읽기 ─────────

  Job _read(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    List<Map<String, dynamic>> items(String k, String sortBy) =>
        [for (final v in ((m[k] as Map?) ?? const {}).values) (v as Map).cast<String, dynamic>()]
          ..sort((a, b) => '${a[sortBy]}'.compareTo('${b[sortBy]}'));
    final j = Job.fromJson({
      ...m,
      'id': d.id,
      'contracts': items('contracts', 'createdAt'),
      'shifts': items('shifts', 'start'),
      'slips': items('slips', 'createdAt'),
    });
    _members[d.id] = List<String>.from((m['members'] as List?) ?? const []);
    _sent[d.id] = _flat(j);
    return j;
  }

  @override
  void listen(void Function(List<Job> jobs) onJobs) {
    _sub?.cancel();
    _sub = _query.snapshots().listen((q) {
      final jobs = [for (final d in q.docs) _read(d)];
      _sent.removeWhere((id, _) => !jobs.any((j) => j.id == id));
      onJobs(jobs);
    }, onError: (Object e) => debugPrint('PayGuard 동기화 오류: $e'));
  }

  // ───────── 쓰기 ─────────

  /// 일터를 "필드 경로 → JSON" 으로 펼친다. 예: `shifts.<id>`
  static Map<String, String> _flat(Job j) {
    final m = j.toJson();
    return {
      for (final k in _fields) k: jsonEncode(m[k]),
      for (final k in _lists)
        for (final e in m[k] as List) '$k.${(e as Map)['id']}': jsonEncode(e),
    };
  }

  static Object _path(String key) {
    final i = key.indexOf('.');
    return i < 0 ? key : FieldPath([key.substring(0, i), key.substring(i + 1)]);
  }

  static String? _code(String? json) => json == null ? null : jsonDecode(json) as String?;

  Map<String, dynamic> _doc(Job j) {
    final m = j.toJson()..remove('id');
    for (final k in _lists) {
      m[k] = {for (final e in m[k] as List) (e as Map)['id']: e};
    }
    m['members'] = _members[j.id];
    return m;
  }

  Map<String, dynamic> _inviteDoc(Job j) => {
        'jobId': j.id,
        'need': j.roleOf(accountId)!.other.name,
        'by': accountId,
        'shop': j.shopName,
        'createdAt': FieldValue.serverTimestamp(),
      };

  /// 지난번과 달라진 항목만 한 번에(batch) 보낸다. 오프라인이면 Firestore가 모아 두었다가 보낸다.
  @override
  Future<void> save(WorkData data) async {
    final b = _db.batch();
    var any = false;

    for (final p in data.profiles) {
      if (p.id != accountId) continue;
      final s = jsonEncode(p.toJson());
      if (s != _sentProfile) {
        b.set(_db.doc('users/$accountId'), {'name': p.name, 'role': p.role.name});
        _sentProfile = s;
        any = true;
      }
    }

    for (final j in data.jobs) {
      if (j.roleOf(accountId) == null) continue;
      final cur = _flat(j);
      final old = _sent[j.id];
      if (old == null) {
        _members[j.id] = [accountId];
        b.set(_job(j.id), _doc(j));
        if (j.inviteCode != null) b.set(_invite(j.inviteCode!), _inviteDoc(j));
      } else {
        final changes = <Object, Object?>{
          for (final e in cur.entries)
            if (old[e.key] != e.value) _path(e.key): jsonDecode(e.value),
          for (final k in old.keys)
            if (!cur.containsKey(k)) _path(k): FieldValue.delete(),
        };
        if (changes.isEmpty) continue;
        b.update(_job(j.id), changes);
        final was = _code(old['inviteCode']);
        if (was != j.inviteCode) {
          if (was != null) b.delete(_invite(was));
          if (j.inviteCode != null) b.set(_invite(j.inviteCode!), _inviteDoc(j));
        }
      }
      _sent[j.id] = cur;
      any = true;
    }

    for (final id in _sent.keys.where((id) => !data.jobs.any((j) => j.id == id)).toList()) {
      final was = _code(_sent[id]!['inviteCode']);
      if (was != null) b.delete(_invite(was));
      b.delete(_job(id));
      _sent.remove(id);
      _members.remove(id);
      any = true;
    }

    if (!any) return;
    try {
      await b.commit();
    } catch (e) {
      // 거절된 쓰기는 Firestore가 되돌리고, 그 결과가 listen()으로 다시 들어온다
      debugPrint('PayGuard 저장 실패: $e');
    }
  }

  // ───────── 초대 코드 ─────────

  @override
  Future<void> join(String code, Profile me) async {
    final DocumentSnapshot<Map<String, dynamic>> inv;
    try {
      inv = await _invite(code).get().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw WorkError('인터넷 연결을 확인해 주세요');
    }
    if (!inv.exists) throw WorkError('초대 코드를 찾지 못했어요');
    final m = inv.data()!;
    if (m['by'] == accountId) throw WorkError('내가 만든 초대 코드예요');
    if (m['need'] != me.role.name) {
      throw WorkError(m['need'] == Role.worker.name
          ? '직원용 초대 코드예요. 직원 계정으로 입력해 주세요'
          : '사장님용 초대 코드예요. 사장님 계정으로 입력해 주세요');
    }
    final owner = me.role == Role.owner;
    final b = _db.batch()
      ..update(_job(m['jobId'] as String), {
        'members': FieldValue.arrayUnion([accountId]),
        owner ? 'ownerId' : 'workerId': accountId,
        owner ? 'ownerName' : 'workerName': me.name,
        'inviteCode': null,
        'joinCode': code, // 보안 규칙이 일터의 inviteCode와 같은지 확인한다
      })
      ..delete(_invite(code));
    try {
      await b.commit().timeout(const Duration(seconds: 10));
    } on FirebaseException catch (e) {
      throw WorkError(e.code == 'permission-denied' ? '이미 사용했거나 취소된 초대 코드예요' : '연결하지 못했어요 (${e.code})');
    } on TimeoutException {
      throw WorkError('인터넷 연결을 확인해 주세요');
    }
  }
}
