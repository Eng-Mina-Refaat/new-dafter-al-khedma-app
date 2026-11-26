import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';

/// أنواع الكروت الأساسية اللي بنقارن عليها الحضور.
enum CardKind { meeting, mass, tasbeha, communion, warning, birthday, other }

/// تصنيف الكارت من اسمه (الأسماء بتتكتب بحرية في كل فصل).
CardKind classifyCard(String option) {
  final o = option.trim();
  if (StudentModel.isWarningOption(o)) return CardKind.warning;
  if (StudentModel.isBirthdayOption(o)) return CardKind.birthday;
  if (o.contains('قداس') || o.contains('قدّاس')) return CardKind.mass;
  if (o.contains('تسبح')) return CardKind.tasbeha;
  if (o.contains('تناول')) return CardKind.communion;
  if (o.contains('اجتماع') || o.contains('حضور')) {
    return CardKind.meeting;
  }
  return CardKind.other;
}

/// إحصائيات مجمّعة لاجتماع أمين الاجتماع عبر كل الفصول.
class MeetingStats {
  final int totalStudents;
  final int totalPoints;
  final int totalWarnings;
  final Map<String, int> cardTotals; // اسم الكرت → العدد الكلي في الاجتماع

  /// أسماء كروت الاجتماع بالترتيب (كروت الفصول الحالية ثم أي كارت اتسجل قبل كده).
  /// بنبني عليها إحصائيات الاجتماع علشان كل اجتماع ليه كروته الخاصة.
  final List<String> cardNames;
  final ClassStanding? topByPoints;
  final ClassStanding? topByQuiet; // أكتر فصل فيه كروت هدوء
  final ClassStanding? topByWarnings;
  final List<ClassStanding> classes;

  MeetingStats({
    required this.totalStudents,
    required this.totalPoints,
    required this.totalWarnings,
    required this.cardTotals,
    required this.cardNames,
    required this.topByPoints,
    required this.topByQuiet,
    required this.topByWarnings,
    required this.classes,
  });

  static bool _isQuietCard(String option) {
    final o = option.trim();
    return o.contains('هدوء') || o.contains('هادي') || o.contains('هدوء');
  }

  /// أعلى فصل في كارت بعينه (بالاسم بالظبط). بترجع null لو مفيش ولا مرة.
  ClassStanding? topByCard(String cardName) {
    if (classes.isEmpty) return null;
    final best = classes.reduce((a, b) =>
        (a.cardCounts[cardName] ?? 0) >= (b.cardCounts[cardName] ?? 0) ? a : b);
    return (best.cardCounts[cardName] ?? 0) == 0 ? null : best;
  }

  /// أعلى فصل في عدد مرات اختيار كروت تطابق كلمات مفتاحية (تجاهل حالة الحروف).
  ClassStanding? topByOptionKeywords(List<String> keywords) {
    if (classes.isEmpty) return null;
    int score(ClassStanding standing) {
      var total = 0;
      for (final entry in standing.cardCounts.entries) {
        final name = entry.key.toLowerCase();
        if (keywords.any((k) => name.contains(k.toLowerCase()))) total += entry.value;
      }
      return total;
    }
    final best = classes.reduce((a, b) => score(a) >= score(b) ? a : b);
    return score(best) == 0 ? null : best;
  }

  int countForOptionKeywords(ClassStanding standing, List<String> keywords) {
    return standing.cardCounts.entries
        .where((e) => keywords.any((k) => e.key.toLowerCase().contains(k.toLowerCase())))
        .fold<int>(0, (sum, e) => sum + e.value);
  }

  static MeetingStats fromClasses(
    List<ClassModel> classList,
    Map<String, List<StudentModel>> studentsByClassId,
  ) {
    final standings = <ClassStanding>[];
    final globalCards = <String, int>{};
    int totalStudents = 0;
    int totalPoints = 0;
    int totalWarnings = 0;

    for (final c in classList) {
      final students = studentsByClassId[c.id] ?? const <StudentModel>[];
      int classPoints = 0;
      int classWarnings = 0;
      int quietCount = 0;
      final classCards = <String, int>{};

      for (final s in students) {
        classPoints += s.points;
        classWarnings += s.warningsCount;
        final counts = s.cardCounts();
        counts.forEach((card, n) {
          classCards[card] = (classCards[card] ?? 0) + n;
          globalCards[card] = (globalCards[card] ?? 0) + n;
          if (_isQuietCard(card)) quietCount += n;
        });
      }

      totalStudents += students.length;
      totalPoints += classPoints;
      totalWarnings += classWarnings;

      standings.add(ClassStanding(
        classModel: c,
        studentsCount: students.length,
        totalPoints: classPoints,
        warningsCount: classWarnings,
        quietCount: quietCount,
        cardCounts: classCards,
      ));
    }

    // كروت الاجتماع بالترتيب: كروت الفصول أولًا، وبعدها أي كارت اتسجل واتشال.
    final names = <String>[];
    void addName(String n) {
      if (StudentModel.isBirthdayOption(n)) return; // عيد الميلاد تلقائي
      if (!names.contains(n)) names.add(n);
    }
    for (final c in classList) {
      c.attendanceOptions.forEach(addName);
    }
    globalCards.keys.forEach(addName);

    ClassStanding? best(int Function(ClassStanding) score) {
      if (standings.isEmpty) return null;
      return standings.reduce((a, b) => score(a) >= score(b) ? a : b);
    }

    return MeetingStats(
      totalStudents: totalStudents,
      totalPoints: totalPoints,
      totalWarnings: totalWarnings,
      cardTotals: globalCards,
      cardNames: names,
      topByPoints: best((s) => s.totalPoints),
      topByQuiet: best((s) => s.quietCount),
      topByWarnings: best((s) => s.warningsCount),
      classes: standings,
    );
  }
}

class ClassStanding {
  final ClassModel classModel;
  final int studentsCount;
  final int totalPoints;
  final int warningsCount;
  final int quietCount;
  final Map<String, int> cardCounts;

  ClassStanding({
    required this.classModel,
    required this.studentsCount,
    required this.totalPoints,
    required this.warningsCount,
    required this.quietCount,
    required this.cardCounts,
  });

  String get label => classModel.shortName.isNotEmpty
      ? classModel.shortName
      : classModel.className;
}


/// رقم يوم الأسبوع (DateTime.monday..sunday) من اسم يوم الاجتماع بالعربي.
int? weekdayFromArabic(String name) {
  final n = name
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('ة', 'ه')
      .trim();
  const map = {
    'الاثنين': DateTime.monday,
    'الاتنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'التلات': DateTime.tuesday,
    'الاربعاء': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعه': DateTime.friday,
    'السبت': DateTime.saturday,
    'الاحد': DateTime.sunday,
  };
  return map[n];
}

/// أيام الاجتماع المفروضة في شهر معين (مثلًا كل الجمع) لحد النهاردة بس.
List<DateTime> scheduledMeetingDates(
    DateTime month, String meetingDay, DateTime until) {
  final weekday = weekdayFromArabic(meetingDay);
  if (weekday == null) return const [];
  final last = DateTime(month.year, month.month + 1, 0);
  final end = last.isAfter(until) ? DateTime(until.year, until.month, until.day) : last;
  final result = <DateTime>[];
  for (var d = DateTime(month.year, month.month, 1);
      !d.isAfter(end);
      d = DateTime(d.year, d.month, d.day + 1)) {
    if (d.weekday == weekday) result.add(d);
  }
  return result;
}

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
