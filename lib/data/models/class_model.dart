class ClassModel {
  final String id;
  final String churchName;
  final String className;
  final String classYear;
  final String classCode;
  final String adminCode;
  final int studentsCount;
  final String meetingDay;
  final List<String> attendanceOptions;
  final String classGender;
  final String createdBy;

  /// معرّف الكنيسة (اسمها بعد التوحيد). فاضي في الفصول القديمة لحد ما
  /// الأدمن يجهّز سجل الكنايس والاجتماعات.
  final String churchId;

  /// نقاط كل كارت (اسم الكارت -> عدد النقاط).
  /// حقل إضافي اختياري: الفصول القديمة اللي مفيهاش الحقل ده
  /// بتفضل شغالة بالطريقة القديمة (كل كارت = نقطة، والتحذير = -1).
  final Map<String, int> cardPoints;

  ClassModel(
      {required this.id,
      required this.churchName,
      required this.className,
      required this.classYear,
      required this.classCode,
      required this.adminCode,
      required this.studentsCount,
      required this.meetingDay,
      required this.attendanceOptions,
      required this.classGender,
      required this.createdBy,
      this.churchId = '',
      this.cardPoints = const {}});

  /// قراءة آمنة لحقل cardPoints من Firestore.
  static Map<String, int> parseCardPoints(dynamic raw) {
    final result = <String, int>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        final parsed = value is num ? value.toInt() : int.tryParse('$value');
        if (parsed != null) result[key.toString()] = parsed;
      });
    }
    return result;
  }

  /// اسم الفصل المختصر اللي بيظهر فوق في صفحة تسجيل الكروت، مثال: "تانية اولاد".
  String get shortName {
    final year = classYear.replaceFirst('سنة', '').trim();
    final base = year.isNotEmpty ? year : className.trim();
    final gender = classGender.trim();
    return [base, gender].where((part) => part.isNotEmpty).join(' ');
  }

  Map<String, dynamic> toMap() {
    return {
      'churchName': churchName.isEmpty ? '' : churchName,
      'className': className.isEmpty ? '' : className,
      'classYear': classYear.isEmpty ? '' : classYear,
      'classCode': classCode.isEmpty ? '' : classCode,
      'adminCode': adminCode.isEmpty ? '' : adminCode,
      'studentsCount': studentsCount,
      'meetingDay': meetingDay,
      'attendanceOptions': attendanceOptions,
      'classGender': classGender,
      'createdBy': createdBy,
      if (cardPoints.isNotEmpty) 'cardPoints': cardPoints,
      if (churchId.isNotEmpty) 'churchId': churchId,
    };
  }

  factory ClassModel.fromMap(Map<String, dynamic> map, String documentId) {
    return ClassModel(
        id: documentId,
        churchName: map['churchName'] ?? '',
        className: map['className'] ?? '',
        classYear: map['classYear'] ?? '',
        classCode: map['classCode'] ?? '',
        adminCode: map['adminCode'] ?? '',
        createdBy: map['createdBy'] ?? '',
        studentsCount: map['studentsCount'] ?? 0,
        meetingDay: map['meetingDay'] ?? 'الجمعة',
        attendanceOptions: List<String>.from(map['attendanceOptions'] ?? []),
        classGender: map['classGender'] ?? '',
        churchId: map['churchId']?.toString() ?? '',
        cardPoints: parseCardPoints(map['cardPoints']));
  }
}
