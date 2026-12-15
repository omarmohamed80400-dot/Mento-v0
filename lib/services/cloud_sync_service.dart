import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/task.dart';

/// Everything stored under `users/{uid}` in Firestore.
class CloudSnapshot {
  const CloudSnapshot({
    required this.tasks,
    this.settings,
    this.stats,
    this.allowedPackages,
  });

  final List<MentoTask> tasks;
  final Map<String, dynamic>? settings;
  final Map<String, dynamic>? stats;
  final List<String>? allowedPackages;
}

/// Contract for per-user cloud persistence. All methods throw on failure; the
/// sync layer treats uploads as best-effort and keeps them pending for retry.
abstract class CloudSyncService {
  Future<CloudSnapshot?> pull(String uid);
  Future<void> pushTasks(String uid, List<MentoTask> tasks);
  Future<void> pushStats(String uid, Map<String, dynamic> stats);
  Future<void> pushSettings(String uid, Map<String, dynamic> settings);
  Future<void> pushAllowedPackages(String uid, List<String> packages);
}

/// Firestore layout:
///   users/{uid}                    { settings, stats, allowedPackages, updatedAt }
///   users/{uid}/tasks/{taskId}     full task document
class FirestoreCloudSyncService implements CloudSyncService {
  FirestoreCloudSyncService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _tasksCol(String uid) =>
      _userDoc(uid).collection('tasks');

  @override
  Future<CloudSnapshot?> pull(String uid) async {
    final userDoc = await _userDoc(uid).get();
    final tasksQuery = await _tasksCol(uid).get();
    final data = userDoc.data();
    final tasks = tasksQuery.docs
        .map((doc) => MentoTask.fromFirestore(doc, fallbackId: doc.id))
        .where((task) => task.id.isNotEmpty && task.title.isNotEmpty)
        .toList()
      ..sort(_taskSort);

    Map<String, dynamic>? asMap(dynamic value) {
      if (value is Map) return Map<String, dynamic>.from(value);
      return null;
    }

    List<String>? asStringList(dynamic value) {
      if (value is List) return value.whereType<String>().toList(growable: false);
      return null;
    }

    return CloudSnapshot(
      tasks: tasks,
      settings: asMap(data?['settings']),
      stats: asMap(data?['stats']),
      allowedPackages: asStringList(data?['allowedPackages']),
    );
  }

  static int _taskSort(MentoTask a, MentoTask b) {
    if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
    final aTime = a.createdAt?.millisecondsSinceEpoch ?? 0;
    final bTime = b.createdAt?.millisecondsSinceEpoch ?? 0;
    return bTime.compareTo(aTime);
  }

  @override
  Future<void> pushTasks(String uid, List<MentoTask> tasks) async {
    final col = _tasksCol(uid);
    final existing = await col.get();
    final existingIds = existing.docs.map((d) => d.id).toSet();
    final incomingIds = tasks.map((t) => t.id).toSet();

    var batch = _db.batch();
    var pending = 0;

    Future<void> flush() async {
      if (pending == 0) return;
      await batch.commit();
      batch = _db.batch();
      pending = 0;
    }

    for (final staleId in existingIds.difference(incomingIds)) {
      batch.delete(col.doc(staleId));
      pending++;
      if (pending >= 400) await flush();
    }
    for (final task in tasks) {
      batch.set(col.doc(task.id), task.toFirestore());
      pending++;
      if (pending >= 400) await flush();
    }
    await flush();
    await _touch(uid);
  }

  @override
  Future<void> pushStats(String uid, Map<String, dynamic> stats) async {
    await _userDoc(uid).set(<String, dynamic>{
      'stats': stats,
      ..._touchFields,
    }, SetOptions(merge: true));
  }

  @override
  Future<void> pushSettings(String uid, Map<String, dynamic> settings) async {
    await _userDoc(uid).set(<String, dynamic>{
      'settings': settings,
      ..._touchFields,
    }, SetOptions(merge: true));
  }

  @override
  Future<void> pushAllowedPackages(String uid, List<String> packages) async {
    await _userDoc(uid).set(<String, dynamic>{
      'allowedPackages': packages,
      ..._touchFields,
    }, SetOptions(merge: true));
  }

  Future<void> _touch(String uid) async {
    await _userDoc(uid).set(_touchFields, SetOptions(merge: true));
  }

  Map<String, dynamic> get _touchFields => <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Used when Firebase is not configured or the user is signed out.
class NoopCloudSyncService implements CloudSyncService {
  const NoopCloudSyncService();

  @override
  Future<CloudSnapshot?> pull(String uid) async => null;

  @override
  Future<void> pushTasks(String uid, List<MentoTask> tasks) async {}

  @override
  Future<void> pushStats(String uid, Map<String, dynamic> stats) async {}

  @override
  Future<void> pushSettings(String uid, Map<String, dynamic> settings) async {}

  @override
  Future<void> pushAllowedPackages(String uid, List<String> packages) async {}
}
