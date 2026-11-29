/// نشاط المخدوم: آخر دخول، وبيانات الفصل/الاجتماع/الكنيسة، وحالة الإيقاف.
/// المجموعة: makhdom_activity (مستند لكل مخدوم، id = Firebase Auth UID).
class MakhdomActivity {
  final String id;
  final String code;
  final String name;
  final String classId;
  final String classYear;
  final String classGender;
  final String meetingName;
  final String churchName;
  final String adminCode;
  final DateTime? lastLoginAt;
  final DateTime? firstLoginAt;
  final int loginCount;

  /// true = الأدمن أوقفه/رفضه ومش هيقدر يدخل.
  final bool blocked;

  /// رقم واسم نسخة التطبيق اللي على موبايله (0 = نسخة قديمة قبل المتابعة).
  final int appBuild;
  final String appVersion;

  const MakhdomActivity({
    required this.id,
    required this.code,
    required this.name,
    required this.classId,
    this.classYear = '',
    this.classGender = '',
    this.meetingName = '',
    this.churchName = '',
    this.adminCode = '',
    this.lastLoginAt,
    this.firstLoginAt,
    this.loginCount = 0,
    this.blocked = false,
    this.appBuild = 0,
    this.appVersion = '',
  });

  /// نشط = دخل في آخر 7 أيام.
  bool get isRecentlyActive =>
      lastLoginAt != null && DateTime.now().difference(lastLoginAt!).inDays <= 7;

  /// آخر دخول كان من أكتر من [age] (لو مفيش آخر دخول متسجل بنرجع false).
  bool lastLoginOlderThan(Duration age) =>
      lastLoginAt != null && DateTime.now().difference(lastLoginAt!) > age;

  /// "سنة تانية — اولاد"
  String get classDisplay {
    final year = classYear.trim();
    final gender = classGender.trim();
    if (year.isEmpty && gender.isEmpty) return 'غير محدد';
    return [year, gender].where((e) => e.isNotEmpty).join(' — ');
  }

  String get activityLabel {
    final last = lastLoginAt;
    if (last == null) return 'لم يسجّل دخول بعد';
    final d = DateTime.now().difference(last);
    if (d.inMinutes < 1) return 'آخر دخول: الآن';
    if (d.inHours < 1) return 'آخر دخول: من ${d.inMinutes} دقيقة';
    if (d.inDays < 1) return 'آخر دخول: من ${d.inHours} ساعة';
    return 'آخر دخول: من ${d.inDays} يوم';
  }

  factory MakhdomActivity.fromMap(String id, Map<String, dynamic> map) {
    DateTime? parse(dynamic v) => DateTime.tryParse(v?.toString() ?? '');
    return MakhdomActivity(
      id: id,
      code: map['code']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      classId: map['classId']?.toString() ?? '',
      classYear: map['classYear']?.toString() ?? '',
      classGender: map['classGender']?.toString() ?? '',
      meetingName: map['meetingName']?.toString() ?? '',
      churchName: map['churchName']?.toString() ?? '',
      adminCode: map['adminCode']?.toString() ?? '',
      lastLoginAt: parse(map['lastLoginAt']),
      firstLoginAt: parse(map['firstLoginAt']),
      loginCount: (map['loginCount'] as num?)?.toInt() ?? 0,
      blocked: map['blocked'] == true,
      appBuild: (map['appBuild'] as num?)?.toInt() ?? 0,
      appVersion: map['appVersion']?.toString() ?? '',
    );
  }
}
