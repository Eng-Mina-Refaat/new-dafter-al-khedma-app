import 'package:cloud_firestore/cloud_firestore.dart';

/// إشعار داخل التطبيق (مخزّن في مجموعة Firestore: notifications).
class AppNotification {
  final String id;

  /// مين يشوف الإشعار: student:{uid} | class_students:{classId} | class:{classId} | admins
  final String audience;

  /// نوع الإشعار (لتحديد الأيقونة والتصنيف): competition_added | competition_started |
  /// cards_recorded | absence_reminder | new_servant | birthdays
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? classId;
  final String? studentId;

  /// وقت الحذف التلقائي (لو null الإشعار بيفضل لحد ما حد يمسحه — أقصى حد 30 يوم).
  final DateTime? expiresAt;

  /// إشعار محسوب محليًا (مش مخزّن في Firestore) زي تذكير الغياب.
  final bool isVirtual;

  /// أول مرة حد فتح الإشعار (للإشعارات المشتركة زي خدام الفصل أو الأدمنز):
  /// لو واحد شافه، بيتعلّم "اتشاف" عند الكل.
  final DateTime? seenAt;
  final String seenBy;

  const AppNotification({
    required this.id,
    required this.audience,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.classId,
    this.studentId,
    this.expiresAt,
    this.isVirtual = false,
    this.seenAt,
    this.seenBy = '',
  });

  /// إشعار بيتشاف من أكتر من شخص (خدام الفصل / الأدمنز).
  bool get isShared => audience.startsWith('class:') || audience == 'admins';

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  static DateTime? _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  factory AppNotification.fromMap(String id, Map<String, dynamic> map) {
    return AppNotification(
      id: id,
      audience: map['audience']?.toString() ?? '',
      type: map['type']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      createdAt: _parseDate(map['createdAt']) ?? DateTime.now(),
      classId: map['classId']?.toString(),
      studentId: map['studentId']?.toString(),
      expiresAt: _parseDate(map['expiresAt']),
      seenAt: _parseDate(map['seenAt']),
      seenBy: map['seenBy']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'audience': audience,
        'type': type,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (classId != null) 'classId': classId,
        if (studentId != null) 'studentId': studentId,
        // Timestamp علشان سياسة الحذف التلقائي (TTL) في Firestore تقدر تستخدمه.
        if (expiresAt != null) 'expiresAt': Timestamp.fromDate(expiresAt!),
      };
}
