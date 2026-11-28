import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';

/// أدوات أعياد الميلاد.
class Birthdays {
  Birthdays._();

  static const List<String> monthNames = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  static const Map<String, int> weekDays = {
    'الاثنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'الأربعاء': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعة': DateTime.friday,
    'السبت': DateTime.saturday,
    'الأحد': DateTime.sunday,
  };

  /// تاريخ الميلاد متسجّل فعلًا؟
  /// (المخدومين اللي اتضافوا من غير تاريخ بيبقى عندهم 1/1/2000 أو تاريخ يوم الإضافة.)
  static bool hasValidBirthDate(StudentModel s) {
    final b = s.birthDate;
    if (b.year == 2000 && b.month == 1 && b.day == 1) return false;
    final now = DateTime.now();
    if (b.isAfter(DateTime(now.year - 3, now.month, now.day))) return false;
    return b.year > 1930;
  }

  static List<StudentModel> inMonth(List<StudentModel> students, int month) {
    return students
        .where((s) => hasValidBirthDate(s) && s.birthDate.month == month)
        .toList()
      ..sort((a, b) => a.birthDate.day.compareTo(b.birthDate.day));
  }

  /// عيد الميلاد الجاي (النهارده أو بعده).
  static DateTime nextBirthday(StudentModel s, [DateTime? from]) {
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var next = DateTime(today.year, s.birthDate.month, s.birthDate.day);
    if (next.isBefore(today)) {
      next = DateTime(today.year + 1, s.birthDate.month, s.birthDate.day);
    }
    return next;
  }

  static int daysUntil(StudentModel s) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return nextBirthday(s).difference(today).inDays;
  }

  /// السن اللي هيكمّله في عيد الميلاد الجاي.
  static int turningAge(StudentModel s) =>
      nextBirthday(s).year - s.birthDate.year;

  /// آخر يوم [weekday] في الشهر (مثلًا آخر جمعة).
  static DateTime lastWeekdayOfMonth(int year, int month, int weekday) {
    var d = DateTime(year, month + 1, 0); // آخر يوم في الشهر
    while (d.weekday != weekday) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return d;
  }

  /// النهارده آخر يوم اجتماع في الشهر أو بعده (لحد آخر الشهر)؟
  static bool isCelebrationTime(String meetingDay, [DateTime? at]) {
    final now = at ?? DateTime.now();
    final weekday = weekDays[meetingDay.trim()] ?? DateTime.friday;
    final last = lastWeekdayOfMonth(now.year, now.month, weekday);
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(last);
  }

  /// رسالة التهنئة على واتساب.
  static String greeting(StudentModel s, {String className = ''}) {
    final first = s.name.trim().split(RegExp(r'\s+')).first;
    return 'كل سنة وانت طيب يا $first 🎂🎉\n'
        'ربنا يفرّح قلبك ويبارك في عمرك ويحفظك دايمًا.\n'
        'مستنيينك في الاجتماع علشان نحتفل بيك 💜'
        '${className.isNotEmpty ? '\n— خدام $className' : ''}';
  }

  /// إشعار "أعياد ميلاد الشهر" لخدام الفصل — مرة واحدة في الشهر،
  /// في آخر يوم اجتماع في الشهر (آخر جمعة للفصول اللي اجتماعها الجمعة).
  /// السيرفر بيبعته كمان لوحده (Cloud Function)؛ ده احتياطي لو اتأخر.
  static Future<void> maybeNotifyServants({
    required String classId,
    required String meetingDay,
    required List<StudentModel> students,
    String className = '',
  }) async {
    final now = DateTime.now();
    if (!isCelebrationTime(meetingDay, now)) return;
    final list = inMonth(students, now.month);
    if (list.isEmpty) return;
    final month = monthNames[now.month - 1];
    final id =
        'birthdays_${classId}_${now.year}-${now.month.toString().padLeft(2, '0')}';
    await NotificationRepository().sendOnce(
      id: id,
      audience: NotificationAudience.classServants(classId),
      type: NotificationTypes.birthdays,
      title: '🎂 أعياد ميلاد شهر $month (${list.length})',
      body: buildBody(
        list.map((s) => (name: s.name, day: s.birthDate.day, month: now.month)),
        className: className,
      ),
      classId: classId,
    );
  }

  static String buildBody(
      Iterable<({String name, int day, int month})> people,
      {String className = ''}) {
    final lines = people.map((p) => '• ${p.name} (${p.day}/${p.month})');
    return '${className.isNotEmpty ? 'فصل $className:\n' : ''}'
        '${lines.join('\n')}\n'
        'احتفلوا بيهم في الاجتماع 🎉 — وتقدر تبعتلهم تهنئة واتساب من صفحة «أعياد الميلاد».';
  }
}
