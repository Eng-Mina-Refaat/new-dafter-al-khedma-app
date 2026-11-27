/// إشعار داخل التطبيق (مخزّن في مجموعة Firestore: notifications).
class AppNotification {
  final String id;

  /// مين يشوف الإشعار: student:{uid} | class_students:{classId} | class:{classId} | admins
  final String audience;

  /// نوع الإشعار (لتحديد الأيقونة): competition_added | competition_started |
  /// cards_recorded | absence_reminder | new_servant
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? classId;
  final String? studentId;

  /// إشعار محسوب محليًا (مش مخزّن في Firestore) زي تذكير الغياب.
  final bool isVirtual;

  const AppNotification({
    required this.id,
    required this.audience,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.classId,
    this.studentId,
    this.isVirtual = false,
  });

  factory AppNotification.fromMap(String id, Map<String, dynamic> map) {
    return AppNotification(
      id: id,
      audience: map['audience']?.toString() ?? '',
      type: map['type']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      classId: map['classId']?.toString(),
      studentId: map['studentId']?.toString(),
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
      };
}
