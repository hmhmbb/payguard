import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'package:payguard/config/firebase_config.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/repositories/work_repository.dart';

/// Firebase에 일터를 저장해 사장님 폰과 직원 폰이 같은 일터를 본다.
///
/// Firestore 구조 (보안 규칙: 프로젝트 폴더의 firestore.rules)
///   users/{uid}      내 프로필 {name, role}
///   jobs/{jobId}     일터 하나 = 문서 하나. members(참여한 uid 목록)에 든 사람만 읽고 쓴다.
///   invites/{code}   초대 코드 → {jobId, need(들어올 사람의 역할), by(만든 사람)}
class CloudWorkRepository extends WorkRepository {
  CloudWorkRepository._(this.accountId);

  @override
  final String accountId; // 익명 로그인 uid = 이 폰의 프로필 id

  final _db = FirebaseFirestore.instance;
  final _data = WorkData();
  final Map<String, String> _sent =
      {}; // 일터 id → 마지막으로 서버와 맞춘 JSON (바뀐 일터만 보내려고)
  final Map<String, List<String>> _members = {}; // 일터 id → 참여한 uid 목록
  String? _sentProfile;

  CollectionReference<Map<String, dynamic>> get _jobs => _db.collection('jobs');
  CollectionReference<Map<String, dynamic>> get _invites =>
      _db.collection('invites');
  Query<Map<String, dynamic>> get _myJobs =>
      _jobs.where('members', arrayContains: accountId);

  /// Firebase 연결 → 익명 로그인 → 내 프로필과 일터를 한 번 읽어 온다
  static Future<CloudWorkRepository> open() async {
    await Firebase.initializeApp(options: firebaseOptions);
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    final repo = CloudWorkRepository._(user.uid);

    final me = await repo._db.collection('users').doc(user.uid).get();
    if (me.exists) {
      final p = Profile.fromJson({...me.data()!, 'id': user.uid});
      repo._data.profiles.add(p);
      repo._data.currentId = p.id;
      repo._sentProfile = jsonEncode(p.toJson());
    }
    final q = await repo._myJobs.get();
    repo._data.jobs.addAll(repo._readAll(q));
    return repo;
  }

  @override
  WorkData load() => _data;

  List<Job> _readAll(QuerySnapshot<Map<String, dynamic>> q) {
    final jobs = <Job>[];
    for (final d in q.docs) {
      try {
        final m = d.data();
        final job = Job.fromJson({...m, 'id': d.id});
        _members[d.id] = List<String>.from((m['members'] as List?) ?? const []);
        _sent[d.id] = jsonEncode(job.toJson());
        jobs.add(job);
      } catch (e) {
        debugPrint('읽지 못한 일터 문서 ${d.id}: $e');
      }
    }
    return jobs;
  }

  /// snapshots(): 상대 폰이 일터를 바꿀 때마다 새 목록이 들어온다 (Stream)
  @override
  void listen(void Function(List<Job> jobs) onJobs) {
    _myJobs.snapshots().listen((q) => onJobs(_readAll(q)),
        onError: (Object e) => debugPrint('동기화 오류: $e'));
  }

  /// 지난번과 달라진 일터만 문서째로 저장한다 (batch로 한 번에)
  @override
  Future<void> save(WorkData data) async {
    final batch = _db.batch();
    var changed = false;

    for (final p in data.profiles.where((p) => p.id == accountId)) {
      final json = jsonEncode(p.toJson());
      if (json == _sentProfile) continue;
      batch.set(_db.collection('users').doc(accountId),
          {'name': p.name, 'role': p.role.name});
      _sentProfile = json;
      changed = true;
    }

    for (final job in data.jobs) {
      if (job.roleOf(accountId) == null) continue;
      final json = jsonEncode(job.toJson());
      final before = _sent[job.id];
      if (json == before) continue;
      final oldCode = before == null
          ? null
          : (jsonDecode(before) as Map)['inviteCode'] as String?;
      _members[job.id] ??= [accountId]; // 새 일터는 나 혼자 참여
      batch.set(
          _jobs.doc(job.id), {...job.toJson(), 'members': _members[job.id]});
      if (oldCode != job.inviteCode) {
        if (oldCode != null) batch.delete(_invites.doc(oldCode));
        if (job.inviteCode != null) {
          batch.set(_invites.doc(job.inviteCode), _invite(job));
        }
      }
      _sent[job.id] = json;
      changed = true;
    }

    for (final id in _sent.keys.toList()) {
      if (data.jobs.any((j) => j.id == id)) continue; // 지운 일터만
      final oldCode = (jsonDecode(_sent[id]!) as Map)['inviteCode'] as String?;
      if (oldCode != null) batch.delete(_invites.doc(oldCode));
      batch.delete(_jobs.doc(id));
      _sent.remove(id);
      changed = true;
    }

    if (!changed) return;
    try {
      await batch.commit();
    } catch (e) {
      // 보안 규칙이 거절하면 Firestore가 되돌리고, 그 결과가 listen()으로 다시 들어온다
      debugPrint('저장 실패: $e');
    }
  }

  Map<String, dynamic> _invite(Job job) => {
        'jobId': job.id,
        'need': job.roleOf(accountId)!.other.name,
        'by': accountId,
        'createdAt': FieldValue.serverTimestamp(),
      };

  /// 초대 코드 입력: 초대 문서로 일터를 찾고, 빈 자리에 나를 넣는다
  @override
  Future<void> join(String code, Profile me) async {
    final DocumentSnapshot<Map<String, dynamic>> invite;
    try {
      invite =
          await _invites.doc(code).get().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw WorkError('인터넷 연결을 확인해 주세요');
    }
    if (!invite.exists) throw WorkError('초대 코드를 찾지 못했어요');
    final m = invite.data()!;
    if (m['by'] == accountId) throw WorkError('내가 만든 초대 코드예요');
    if (m['need'] != me.role.name) {
      throw WorkError(
          m['need'] == Role.worker.name ? '직원용 초대 코드예요' : '사장님용 초대 코드예요');
    }
    final owner = me.role == Role.owner;
    final batch = _db.batch()
      ..update(_jobs.doc(m['jobId'] as String), {
        'members': FieldValue.arrayUnion([accountId]),
        owner ? 'ownerId' : 'workerId': accountId,
        owner ? 'ownerName' : 'workerName': me.name,
        'inviteCode': null, // 한 번만 쓸 수 있다
        'joinCode': code, // 보안 규칙이 일터의 inviteCode와 같은지 확인한다
      })
      ..delete(_invites.doc(code));
    try {
      await batch.commit().timeout(const Duration(seconds: 10));
    } on FirebaseException {
      throw WorkError('이미 사용했거나 취소된 초대 코드예요');
    } on TimeoutException {
      throw WorkError('인터넷 연결을 확인해 주세요');
    }
  }
}
