import 'package:absence_management/data/models/app_notification_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';

/// تذكيرات الافتقاد للخادم: المخدومين اللي غابوا عدد اجتماعات متتالية.
/// بتتحسب على الجهاز من الحضور المسجّل (من غير أي كتابة في Firestore).
class AbsenceReminders {
  AbsenceReminders._();

  /// عدد الاجتماعات المتتالية اللي بعدها بنفكّر الخادم يفتقد المخدوم.
  static const int threshold = 3;

  /// أقصى عدد تذكيرات بتتعرض مرة واحدة.
  static const int maxItems = 20;

  /// المخدوم "حاضر" لو اتسجل له أي كارت غير التحذير وعيد الميلاد
  /// (نفس قاعدة صفحة تسجيل الكروت).
  static bool _isPresent(Map<String, bool>? options) {
    if (options == null) return false;
    return options.entries.any((e) =>
        e.value &&
        !StudentModel.isWarningOption(e.key) &&
        !StudentModel.isBirthdayOption(e.key));
  }

  static List<AppNotification> compute(
    List<StudentModel> students,
    String classId, {
    int minAbsences = threshold,
  }) {
    // الاجتماعات اللي اتعقدت فعلًا = أي يوم فيه مخدوم واحد على الأقل حاضر.
    final heldDates = <String>{};
    for (final s in students) {
      s.attendance.forEach((date, options) {
        if (_isPresent(options)) heldDates.add(date);
      });
    }
    if (heldDates.length < minAbsences) return const [];
    final dates = heldDates.toList()..sort();
    final latest = dates.last;
    final latestTime = DateTime.tryParse(latest) ?? DateTime.now();

    final result = <({StudentModel student, int count})>[];
    for (final s in students) {
      var count = 0;
      for (final date in dates.reversed) {
        if (_isPresent(s.attendance[date])) break;
        count++;
      }
      if (count >= minAbsences) result.add((student: s, count: count));
    }
    result.sort((a, b) => b.count.compareTo(a.count));

    return result.take(maxItems).map((r) {
      return AppNotification(
        id: 'absent_${r.student.id}_${latest}_${r.count}',
        audience: NotificationAudience.classServants(classId),
        type: 'absence_reminder',
        title: 'افتقاد: ${r.student.name}',
        body: 'غايب آخر ${r.count} اجتماعات ورا بعض.\n'
            'كلّمه واطمّن عليه، وسجّل الافتقاد من «قائمة الافتقاد».',
        createdAt: latestTime,
        classId: classId,
        studentId: r.student.id,
        isVirtual: true,
      );
    }).toList();
  }
}
