/// سجل عملية واحدة في النظام (حذف فصل، تعديل حضور، تصفير نقاط، ...).
class AuditLogModel {
  final String id;
  final String action;
  final String actorId;
  final String actorName;
  final String? classId;
  final String? className;
  final String? studentId;
  final String? studentName;
  final String details;
  final DateTime createdAt;
  final String? adminCode;
  final String? churchName;

  /// اسم الفصل المختصر (مثال: "أولى اولاد") علشان نعرف العملية تمت على أنهي فصل.
  final String? classLabel;

  /// سنة الفصل كما هي مخزنة (مثال: "سنة تانية") علشان نذكر المخدوم في فصل سنة كام.
  final String? classYear;

  static const String actionDeleteClass = 'delete_class';
  static const String actionUpdateAttendance = 'update_attendance';
  static const String actionResetPoints = 'reset_points';
  static const String actionResetClassPoints = 'reset_class_points';
  static const String actionUpdateStudent = 'update_student';
  static const String actionDeleteStudent = 'delete_student';
  static const String actionTransferStudent = 'transfer_student';
  static const String actionAddStudents = 'add_students';
  static const String actionGrantAccess = 'grant_access';
  static const String actionRevokeAccess = 'revoke_access';

  AuditLogModel({
    required this.id,
    required this.action,
    required this.actorId,
    required this.actorName,
    required this.details,
    required this.createdAt,
    this.classId,
    this.className,
    this.studentId,
    this.studentName,
    this.adminCode,
    this.churchName,
    this.classLabel,
    this.classYear,
  });

  /// هل العملية دي إلغاء كارت (مش إضافة)؟ بنعرفها من نص التفاصيل.
  bool get isCardRemoval =>
      action == actionUpdateAttendance && details.trimLeft().startsWith('إلغاء');

  /// نص الفصل اللي يتعرض: "سنة تانية — اولاد" لو عندنا السنة، وإلا الاسم المختصر القديم.
  String? get classDisplay {
    final year = classYear?.trim() ?? '';
    final label = classLabel?.trim() ?? '';
    if (year.isNotEmpty) {
      // classLabel شكله "تانية اولاد": بناخد الجنس (الجزء بعد السنة) لو موجود.
      final yearShort = year.replaceFirst('سنة', '').trim();
      final gender = label.startsWith(yearShort)
          ? label.substring(yearShort.length).trim()
          : '';
      return gender.isEmpty ? year : '$year — $gender';
    }
    if (label.isNotEmpty) return label;
    final name = className?.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  /// مفتاح الاجتماع (الكنيسة + اسم الاجتماع) لتقسيم السجل عند الأدمن.
  String get meetingKey {
    final church = churchName?.trim() ?? '';
    final meeting = className?.trim() ?? '';
    if (church.isEmpty && meeting.isEmpty) return 'سجلات قديمة (بدون اجتماع)';
    return [church, meeting].where((e) => e.isNotEmpty).join(' — ');
  }

  String get actionLabelAr {
    switch (action) {
      case actionDeleteClass:
        return 'حذف فصل';
      case actionUpdateAttendance:
        return isCardRemoval ? 'إلغاء كرت' : 'إضافة كرت';
      case actionResetPoints:
        return 'تصفير نقاط مخدوم';
      case actionResetClassPoints:
        return 'تصفير نقاط فصل';
      case actionUpdateStudent:
        return 'تعديل بيانات مخدوم';
      case actionDeleteStudent:
        return 'حذف مخدوم';
      case actionTransferStudent:
        return 'نقل مخدوم';
      case actionGrantAccess:
        return 'إضافة صلاحية';
      case actionRevokeAccess:
        return 'شيل صلاحية';
      case actionAddStudents:
        return 'إضافة مخدومين';
      default:
        return action;
    }
  }

  Map<String, dynamic> toMap() => {
        'action': action,
        'actorId': actorId,
        'actorName': actorName,
        'details': details,
        'createdAt': createdAt.toIso8601String(),
        if (classId != null) 'classId': classId,
        if (className != null) 'className': className,
        if (studentId != null) 'studentId': studentId,
        if (studentName != null) 'studentName': studentName,
        if (adminCode != null) 'adminCode': adminCode,
        if (churchName != null) 'churchName': churchName,
        if (classLabel != null) 'classLabel': classLabel,
        if (classYear != null) 'classYear': classYear,
      };

  factory AuditLogModel.fromMap(String id, Map<String, dynamic> map) {
    return AuditLogModel(
      id: id,
      action: map['action']?.toString() ?? '',
      actorId: map['actorId']?.toString() ?? '',
      actorName: map['actorName']?.toString() ?? '',
      details: map['details']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      classId: map['classId']?.toString(),
      className: map['className']?.toString(),
      studentId: map['studentId']?.toString(),
      studentName: map['studentName']?.toString(),
      adminCode: map['adminCode']?.toString(),
      churchName: map['churchName']?.toString(),
      classLabel: map['classLabel']?.toString(),
      classYear: map['classYear']?.toString(),
    );
  }
}
