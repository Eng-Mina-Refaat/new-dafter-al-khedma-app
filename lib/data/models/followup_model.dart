import 'package:flutter/material.dart';

/// تسجيل افتقاد لمخدوم: الخادم اتصل / زاره / ماردش + ملاحظة.
/// المجموعة: classes/{classId}/followups/{id}
class FollowUpRecord {
  final String id;
  final String classId;
  final String studentId;
  final String studentName;

  /// called | visited | no_answer
  final String status;
  final String note;
  final DateTime createdAt;
  final String byUid;
  final String byName;

  const FollowUpRecord({
    required this.id,
    required this.classId,
    required this.studentId,
    required this.studentName,
    required this.status,
    required this.note,
    required this.createdAt,
    required this.byUid,
    required this.byName,
  });

  static const String called = 'called';
  static const String visited = 'visited';
  static const String noAnswer = 'no_answer';

  static const List<String> statuses = [called, visited, noAnswer];

  /// "ماردش" معناها لسه محتاج يتفقد تاني.
  bool get isReached => status != noAnswer;

  static String labelOf(String status) => switch (status) {
        called => 'اتصلت بيه',
        visited => 'زرته',
        noAnswer => 'ماردش',
        _ => 'افتقاد',
      };

  static IconData iconOf(String status) => switch (status) {
        called => Icons.phone_in_talk_rounded,
        visited => Icons.home_rounded,
        noAnswer => Icons.phone_missed_rounded,
        _ => Icons.check_rounded,
      };

  static Color colorOf(String status) => switch (status) {
        called => const Color(0xFF3D7BD9),
        visited => const Color(0xFF548B2A),
        noAnswer => const Color(0xFFD9822B),
        _ => const Color(0xFF7552C8),
      };

  factory FollowUpRecord.fromMap(
      String id, String classId, Map<String, dynamic> map) {
    return FollowUpRecord(
      id: id,
      classId: classId,
      studentId: map['studentId']?.toString() ?? '',
      studentName: map['studentName']?.toString() ?? '',
      status: map['status']?.toString() ?? called,
      note: map['note']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      byUid: map['byUid']?.toString() ?? '',
      byName: map['byName']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'studentId': studentId,
        'studentName': studentName,
        'status': status,
        'note': note,
        'createdAt': createdAt.toIso8601String(),
        'byUid': byUid,
        'byName': byName,
      };
}
