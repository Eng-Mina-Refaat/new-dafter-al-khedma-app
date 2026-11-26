class StudentModel {
  final String id;
  final String name;
  final String classId;
  final String phone;
  final String details;
  final DateTime birthDate;
  final String code;
  final Map<String, Map<String, bool>> attendance;

  /// سبب كل تحذير: التاريخ -> (اسم كارت التحذير -> السبب).
  /// حقل إضافي اختياري، المخدومين القدام مش عندهم الحقل ده.
  Map<String, Map<String, String>> warningReasons;
  int points = 0;

  /// أي كارت اسمه فيه كلمة "تحذير" بيتخصم من النقاط بدل ما يتضاف.
  static bool isWarningOption(String option) => option.contains('تحذير');

  static bool isBirthdayOption(String option) =>
      option == 'عيد الميلاد' || option == 'عيد ميلاد';

  /// قيمة الكارت: لو الفصل محدد نقاط للكارت بنستخدمها،
  /// غير كده الكارت = 1 نقطة والتحذير = -1.
  /// التحذير دايمًا بيخصم مهما كانت الإشارة اللي اتكتبت.
  static int optionValue(String option, [Map<String, int>? cardPoints]) {
    final warning = isWarningOption(option);
    final custom = cardPoints?[option];
    if (custom == null) return warning ? -1 : 1;
    return warning ? -custom.abs() : custom;
  }

  /// النقاط = مجموع قيم الكروت المتعلّم عليها (التحذير بيخصم).
  static int pointsFromAttendance(Map<String, Map<String, bool>> attendance,
      [Map<String, int>? cardPoints]) {
    int total = 0;
    attendance.forEach((date, options) {
      options.forEach((option, checked) {
        if (!checked) return;
        total += optionValue(option, cardPoints);
      });
    });
    return total;
  }

  int computePoints([Map<String, int>? cardPoints]) =>
      pointsFromAttendance(attendance, cardPoints);

  /// عدد مرات حصول المخدوم على كل كارت.
  Map<String, int> cardCounts() {
    final counts = <String, int>{};
    attendance.forEach((date, options) {
      options.forEach((option, checked) {
        if (checked) counts[option] = (counts[option] ?? 0) + 1;
      });
    });
    return counts;
  }

  int get warningsCount => attendance.values
      .expand((options) => options.entries)
      .where((entry) => entry.value && isWarningOption(entry.key))
      .length;

  /// قائمة التحذيرات (التاريخ + الكارت + السبب) مرتبة من الأحدث.
  List<({String date, String option, String reason})> warningsList() {
    final list = <({String date, String option, String reason})>[];
    attendance.forEach((date, options) {
      options.forEach((option, checked) {
        if (checked && isWarningOption(option)) {
          list.add((
            date: date,
            option: option,
            reason: warningReasons[date]?[option] ?? '',
          ));
        }
      });
    });
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  StudentModel(
      {required this.id,
      required this.name,
      required this.phone,
      required this.classId,
      required this.details,
      required this.attendance,
      required this.code,
      required this.points,
      required this.birthDate,
      this.warningReasons = const {}});

  static Map<String, Map<String, String>> _parseReasons(dynamic raw) {
    final result = <String, Map<String, String>>{};
    if (raw is Map) {
      raw.forEach((date, options) {
        if (options is Map) {
          result[date.toString()] = options.map(
            (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
          );
        }
      });
    }
    return result;
  }

  factory StudentModel.fromMap(
    Map<String, dynamic> map,
    String documentId, {
    String? classId,
    Map<String, int>? cardPoints,
  }) {
    final rawAttendance = map['attendance'];
    final attendance = <String, Map<String, bool>>{};
    if (rawAttendance is Map) {
      for (final entry in rawAttendance.entries) {
        final rawOptions = entry.value;
        if (rawOptions is Map) {
          attendance[entry.key.toString()] = rawOptions.map(
            (key, value) => MapEntry(key.toString(), value == true),
          );
        }
      }
    }
    // لو المخدوم عليه تحذيرات، النقاط بتتحسب من الحضور (التحذير بيخصم).
    // غير كده بنسيب النقاط المحفوظة زي ما هي.
    // لو الفصل متحدد له نقاط للكروت، النقاط بتتحسب من الحضور بالقيم دي.
    final hasCardPoints = cardPoints != null && cardPoints.isNotEmpty;
    final hasWarning = attendance.values.any((options) => options.entries
        .any((e) => e.value && StudentModel.isWarningOption(e.key)));
    return StudentModel(
      id: documentId,
      name: map['name'] ?? '',
      classId: ((map['classId'] as String?)?.isNotEmpty == true)
          ? map['classId'] as String
          : classId ?? '',
      code: map['code'] ?? '',
      birthDate: DateTime.tryParse(map['birthDate']?.toString() ?? '') ?? DateTime(2000),
      phone: map['phone']?.toString() ?? '',
      attendance: attendance,
      points: hasCardPoints
          ? StudentModel.pointsFromAttendance(attendance, cardPoints)
          : hasWarning
              ? StudentModel.pointsFromAttendance(attendance)
              : ((map['points'] as num?)?.toInt() ?? 0),
      details: map['details'] ?? '',
      warningReasons: _parseReasons(map['warningReasons']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'name': name,
      'phone': phone,
      'attendance': attendance,
      'code': code,
      'points': points,
      'details': details,
      'birthDate': birthDate.toIso8601String(),
      if (warningReasons.isNotEmpty) 'warningReasons': warningReasons,
    };
  }

  StudentModel copyWith({
    String? id,
    String? name,
    String? details,
    String? phone,
    Map<String, Map<String, bool>>? attendance,
    int? points,
    String? code,
    String? classId,
    DateTime? birthDate,
    Map<String, Map<String, String>>? warningReasons,
  }) {
    return StudentModel(
      details: details ?? this.details,
      id: id ?? this.id,
      classId: classId ?? this.classId,
      code: code ?? this.code,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      attendance: attendance ?? this.attendance,
      points: points ?? this.points,
      birthDate: birthDate ?? this.birthDate,
      warningReasons: warningReasons ?? this.warningReasons,
    );
  }
}
