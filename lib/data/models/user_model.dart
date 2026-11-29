class UserModel {
  final String id;
  final String name;
  final String email;
  final String phone;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? lastActiveAt;

  /// true = حساب أدمن (موجود في مجموعة admins في Firestore).
  final bool isAdmin;

  final String status; // 'pending', 'approved', 'rejected'

  /// رقم واسم نسخة التطبيق اللي على موبايله (0 = نسخة قديمة قبل المتابعة).
  final int appBuild;
  final String appVersion;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.createdAt,
    this.isDeleted = false,
    this.status = 'pending',
    this.lastActiveAt,
    this.isAdmin = false,
    this.appBuild = 0,
    this.appVersion = '',
  });

  // ✅ إنشاء نسخة معدلة من الكائن
  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    DateTime? createdAt,
    String? status,
    DateTime? lastActiveAt,
    bool clearLastActive = false,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      lastActiveAt: clearLastActive ? null : (lastActiveAt ?? this.lastActiveAt),
      isDeleted: isDeleted,
      isAdmin: isAdmin,
      appBuild: appBuild,
      appVersion: appVersion,
    );
  }

  // ✅ تحويل الكائن إلى خريطة (Map)
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'createdAt': createdAt.toIso8601String(),
      'status': status,
      'isDeleted': isDeleted,
      if (lastActiveAt != null) 'lastActiveAt': lastActiveAt!.toIso8601String(),
    };
  }

  // ✅ إنشاء كائن من خريطة (Map)
  factory UserModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime? lastActive;
    final raw = map['lastActiveAt'];
    if (raw is String && raw.isNotEmpty) {
      lastActive = DateTime.tryParse(raw);
    } else if (raw is DateTime) {
      lastActive = raw;
    }
    return UserModel(
      id: id,
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      phone: map['phone'] ?? '',
      isDeleted: map['isDeleted'] ?? false,
      createdAt:
          DateTime.parse(map['createdAt'] ?? DateTime.now().toIso8601String()),
      status: map['status'] ?? 'pending',
      lastActiveAt: lastActive,
      appBuild: (map['appBuild'] as num?)?.toInt() ?? 0,
      appVersion: map['appVersion']?.toString() ?? '',
    );
  }

  /// نشط خلال آخر 7 أيام
  bool get isRecentlyActive {
    if (lastActiveAt == null) return false;
    return DateTime.now().difference(lastActiveAt!).inDays <= 7;
  }

  String get activityLabel {
    if (lastActiveAt == null) return 'لم يسجّل دخول بعد';
    final d = DateTime.now().difference(lastActiveAt!);
    if (d.inMinutes < 60) return 'نشط منذ ${d.inMinutes} د';
    if (d.inHours < 24) return 'نشط منذ ${d.inHours} س';
    if (d.inDays <= 7) return 'نشط منذ ${d.inDays} يوم';
    if (d.inDays <= 30) return 'آخر ظهور من ${d.inDays} يوم';
    return 'غير نشط';
  }

  @override
  String toString() {
    return 'UserModel(id: $id, name: $name, email: $email, phone: $phone, createdAt: $createdAt, status: $status)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is UserModel &&
        other.id == id &&
        other.name == name &&
        other.email == email &&
        other.phone == phone &&
        other.createdAt == createdAt &&
        other.status == status;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        name.hashCode ^
        email.hashCode ^
        phone.hashCode ^
        createdAt.hashCode ^
        status.hashCode;
  }
}
