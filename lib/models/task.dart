import 'package:cloud_firestore/cloud_firestore.dart';

/// A single task in Mento's Smart Tasks list.
///
/// Immutable so provider updates are atomic and the UI always receives a new
/// instance when a field changes.
class MentoTask {
  const MentoTask({
    required this.id,
    required this.title,
    required this.durationMinutes,
    this.isCompleted = false,
    this.createdAt,
    this.completedAt,
    this.dueAt,
  });

  final String id;
  final String title;
  final int durationMinutes;
  final bool isCompleted;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final DateTime? dueAt;

  bool get isOverdue {
    if (isCompleted || dueAt == null) return false;
    return DateTime.now().isAfter(dueAt!);
  }

  bool isDueOn(DateTime day) {
    final due = dueAt;
    if (due == null) return false;
    return due.year == day.year && due.month == day.month && due.day == day.day;
  }

  bool get hasDeadlineTodayOrPast {
    final due = dueAt;
    if (due == null || isCompleted) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !due.isAfter(today.add(const Duration(days: 1)));
  }

  MentoTask copyWith({
    String? title,
    int? durationMinutes,
    bool? isCompleted,
    DateTime? createdAt,
    DateTime? completedAt,
    DateTime? dueAt,
    bool clearCompletedAt = false,
    bool clearDueAt = false,
  }) {
    return MentoTask(
      id: id,
      title: title ?? this.title,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
    );
  }

  Map<String, dynamic> toLocalJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'durationMinutes': durationMinutes,
      'isCompleted': isCompleted,
      'createdAt': createdAt?.millisecondsSinceEpoch,
      'completedAt': completedAt?.millisecondsSinceEpoch,
      'dueAt': dueAt?.millisecondsSinceEpoch,
    };
  }

  factory MentoTask.fromLocalJson(Map<String, dynamic> json) {
    DateTime? epoch(dynamic value) {
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      if (value is num) {
        return DateTime.fromMillisecondsSinceEpoch(value.toInt());
      }
      return null;
    }

    return MentoTask(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 25,
      isCompleted: (json['isCompleted'] as bool?) ?? false,
      createdAt: epoch(json['createdAt']),
      completedAt: epoch(json['completedAt']),
      dueAt: epoch(json['dueAt']),
    );
  }

  Map<String, dynamic> toFirestore() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'durationMinutes': durationMinutes,
      'isCompleted': isCompleted,
      'createdAt': createdAt == null
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(createdAt!),
      'completedAt': completedAt == null
          ? null
          : Timestamp.fromDate(completedAt!),
      'dueAt': dueAt == null ? null : Timestamp.fromDate(dueAt!),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory MentoTask.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc, {
    String? fallbackId,
  }) {
    final data = doc.data() ?? const <String, dynamic>{};
    DateTime? asDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      return null;
    }

    return MentoTask(
      id: (data['id'] as String?) ?? fallbackId ?? doc.id,
      title: (data['title'] as String?) ?? '',
      durationMinutes: (data['durationMinutes'] as num?)?.toInt() ?? 25,
      isCompleted: (data['isCompleted'] as bool?) ?? false,
      createdAt: asDate(data['createdAt']),
      completedAt: asDate(data['completedAt']),
      dueAt: asDate(data['dueAt']),
    );
  }
}
