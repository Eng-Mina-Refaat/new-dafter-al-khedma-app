/// نموذج الإشعار في التطبيق
class NotificationModel {
  final String id;
  final String title;
  final String body;
  final String type; // 'competition', 'attendance', 'competition_start', 'absence_reminder', 'general'
  final String? targetUserId; // null = للجميع، أو ID محدد
  final String? targetRole; // 'makhdom', 'khadem', 'admin', 'amin'
  final Map<String, dynamic>? data; // بيانات إضافية (competitionId, classId, etc.)
  final DateTime createdAt;
  final bool isRead;
  final DateTime? readAt;

  NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.targetUserId,
    this.targetRole,
    this.data,
    required this.createdAt,
    this.isRead = false,
    this.readAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'body': body,
      'type': type,
      'targetUserId': targetUserId,
      'targetRole': targetRole,
      'data': data,
      'createdAt': createdAt.toIso8601String(),
      'isRead': isRead,
      if (readAt != null) 'readAt': readAt!.toIso8601String(),
    };
  }

  factory NotificationModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime? parse(dynamic v) => DateTime.tryParse(v?.toString() ?? '');
    return NotificationModel(
      id: id,
      title: map['title'] ?? '',
      body: map['body'] ?? '',
      type: map['type'] ?? 'general',
      targetUserId: map['targetUserId'],
      targetRole: map['targetRole'],
      data: map['data'] != null ? Map<String, dynamic>.from(map['data']) : null,
      createdAt: parse(map['createdAt']) ?? DateTime.now(),
      isRead: map['isRead'] == true,
      readAt: parse(map['readAt']),
    );
  }

  NotificationModel copyWith({
    String? id,
    String? title,
    String? body,
    String? type,
    String? targetUserId,
    String? targetRole,
    Map<String, dynamic>? data,
    DateTime? createdAt,
    bool? isRead,
    DateTime? readAt,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      targetUserId: targetUserId ?? this.targetUserId,
      targetRole: targetRole ?? this.targetRole,
      data: data ?? this.data,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
    );
  }
}