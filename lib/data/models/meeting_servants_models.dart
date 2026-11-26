import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';

/// بيانات الاجتماع الخاصة بالخدام (مرتبطة بكود أمين الاجتماع).
/// متخزنة في `meetings/{meetingId}`.
class MeetingModel {
  final String id;
  final String adminCode;
  final String meetingDay;

  /// كروت حضور الخدام ونقاط كل كارت.
  final List<String> servantCards;
  final Map<String, int> servantCardPoints;

  const MeetingModel({
    required this.id,
    required this.adminCode,
    required this.meetingDay,
    required this.servantCards,
    required this.servantCardPoints,
  });

  static const List<String> defaultCards = ['حضور', 'قداس', 'تحذير'];
  static const Map<String, int> defaultPoints = {'حضور': 1, 'قداس': 1, 'تحذير': -1};

  factory MeetingModel.fromMap(Map<String, dynamic> map, String id) {
    return MeetingModel(
      id: id,
      adminCode: map['adminCode']?.toString() ?? '',
      meetingDay: map['meetingDay']?.toString() ?? 'الجمعة',
      servantCards: List<String>.from(map['servantCards'] ?? const <String>[]),
      servantCardPoints: ClassModel.parseCardPoints(map['servantCardPoints']),
    );
  }

  MeetingModel copyWith({
    String? meetingDay,
    List<String>? servantCards,
    Map<String, int>? servantCardPoints,
  }) {
    return MeetingModel(
      id: id,
      adminCode: adminCode,
      meetingDay: meetingDay ?? this.meetingDay,
      servantCards: servantCards ?? this.servantCards,
      servantCardPoints: servantCardPoints ?? this.servantCardPoints,
    );
  }
}

/// خادم في الاجتماع. متخزن في `meetings/{meetingId}/servants/{servantId}`.
class ServantModel {
  final String id;
  final String name;
  final String phone;
  final String notes;
  final Map<String, Map<String, bool>> attendance;
  Map<String, Map<String, String>> warningReasons;

  ServantModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.notes,
    required this.attendance,
    Map<String, Map<String, String>>? warningReasons,
  }) : warningReasons = warningReasons ?? {};

  factory ServantModel.fromMap(Map<String, dynamic> map, String id) {
    final attendance = <String, Map<String, bool>>{};
    final raw = map['attendance'];
    if (raw is Map) {
      raw.forEach((date, options) {
        if (options is Map) {
          attendance[date.toString()] =
              options.map((k, v) => MapEntry(k.toString(), v == true));
        }
      });
    }
    final reasons = <String, Map<String, String>>{};
    final rawReasons = map['warningReasons'];
    if (rawReasons is Map) {
      rawReasons.forEach((date, options) {
        if (options is Map) {
          reasons[date.toString()] =
              options.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
        }
      });
    }
    return ServantModel(
      id: id,
      name: map['name']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      notes: map['notes']?.toString() ?? '',
      attendance: attendance,
      warningReasons: reasons,
    );
  }

  Map<String, dynamic> toInfoMap() => {
        'name': name,
        'phone': phone,
        'notes': notes,
      };

  int points(Map<String, int> cardPoints) =>
      StudentModel.pointsFromAttendance(attendance, cardPoints);

  int get warningsCount => attendance.values
      .expand((o) => o.entries)
      .where((e) => e.value && StudentModel.isWarningOption(e.key))
      .length;

  /// حاضر = اتسجله أي كارت غير التحذير.
  bool isPresent(String date) =>
      attendance[date]?.entries.any((e) =>
          e.value && !StudentModel.isWarningOption(e.key)) ??
      false;

  /// تحويل لشكل StudentModel علشان نستخدم نفس ويدجت إحصائيات الكروت.
  StudentModel toStudentView(Map<String, int> cardPoints) => StudentModel(
        id: id,
        name: name,
        phone: phone,
        classId: '',
        details: notes,
        attendance: attendance,
        code: '',
        points: points(cardPoints),
        birthDate: DateTime(2000),
        warningReasons: warningReasons,
      );
}
