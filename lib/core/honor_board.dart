import 'dart:convert';

import 'package:absence_management/data/models/student_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// شارات التشجيع.
class HonorBadge {
  final String key;
  final String label;
  final String description;
  final IconData icon;
  final Color color;

  const HonorBadge(this.key, this.label, this.description, this.icon, this.color);

  static const top1 = HonorBadge('top1', 'الأول على الفصل',
      'أعلى نقاط في الفصل الشهر ده', Icons.workspace_premium_rounded, Color(0xFFD4A017));
  static const streak4 = HonorBadge('streak4', 'حضر 4 اجتماعات ورا بعض',
      'حضور 4 اجتماعات متتالية من غير غياب', Icons.local_fire_department_rounded, Color(0xFFE0663B));
  static const fullMonth = HonorBadge('full_month', 'حضور كامل الشهر ده',
      'حضر كل اجتماعات الشهر', Icons.event_available_rounded, Color(0xFF548B2A));
  static const firstSolver = HonorBadge('first_solver', 'أول واحد حل المسابقة',
      'أول مخدوم يخلّص أي مسابقة من مسابقات الشهر ده', Icons.bolt_rounded, Color(0xFF3D7BD9));

  static const List<HonorBadge> all = [top1, streak4, fullMonth, firstSolver];

  static HonorBadge? byKey(String key) {
    for (final b in all) {
      if (b.key == key) return b;
    }
    return null;
  }
}

class HonorEntry {
  final String id;
  final String name;
  final int points;
  final int rank;

  const HonorEntry(this.id, this.name, this.points, this.rank);

  Map<String, dynamic> toMap() =>
      {'id': id, 'name': name, 'points': points, 'rank': rank};

  factory HonorEntry.fromMap(Map<String, dynamic> m) => HonorEntry(
        m['id']?.toString() ?? '',
        m['name']?.toString() ?? '',
        (m['points'] as num?)?.toInt() ?? 0,
        (m['rank'] as num?)?.toInt() ?? 0,
      );
}

/// لوحة الشرف لفصل في شهر معين. بتتخزن في classes/{classId}/public/honor
/// (أسماء ونقاط أعلى 5 بس + الشارات — من غير تليفونات أو بيانات خاصة)
/// علشان المخدوم يقدر يشوفها.
class HonorBoard {
  final String month; // yyyy-MM
  final List<HonorEntry> top;
  final Map<String, List<String>> badges; // studentId -> badge keys
  final int heldMeetings;
  final DateTime updatedAt;

  /// كل مسابقة اتعملت الشهر ده وأول واحد خلّصها.
  final List<({String title, String studentId, String name})> competitionWinners;

  const HonorBoard({
    this.competitionWinners = const [],
    required this.month,
    required this.top,
    required this.badges,
    required this.heldMeetings,
    required this.updatedAt,
  });

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  bool get isCurrentMonth => month == monthKey(DateTime.now());

  List<String> badgesOf(String studentId) => badges[studentId] ?? const [];

  Map<String, dynamic> toMap() => {
        'month': month,
        'top': top.map((e) => e.toMap()).toList(),
        'badges': badges,
        'heldMeetings': heldMeetings,
        'updatedAt': updatedAt.toIso8601String(),
        'competitionWinners': [
          for (final w in competitionWinners)
            {'title': w.title, 'studentId': w.studentId, 'name': w.name},
        ],
      };

  factory HonorBoard.fromMap(Map<String, dynamic> m) {
    final rawBadges = m['badges'];
    final badges = <String, List<String>>{};
    if (rawBadges is Map) {
      rawBadges.forEach((k, v) {
        if (v is List) badges[k.toString()] = v.map((e) => '$e').toList();
      });
    }
    final rawTop = m['top'];
    final rawWinners = m['competitionWinners'];
    return HonorBoard(
      competitionWinners: rawWinners is List
          ? [
              for (final w in rawWinners.whereType<Map>())
                (
                  title: w['title']?.toString() ?? '',
                  studentId: w['studentId']?.toString() ?? '',
                  name: w['name']?.toString() ?? '',
                ),
            ]
          : const [],
      month: m['month']?.toString() ?? '',
      top: rawTop is List
          ? rawTop
              .whereType<Map>()
              .map((e) => HonorEntry.fromMap(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      badges: badges,
      heldMeetings: (m['heldMeetings'] as num?)?.toInt() ?? 0,
      updatedAt:
          DateTime.tryParse(m['updatedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

/// حساب ونشر لوحة الشرف.
class HonorService {
  HonorService._();

  static const int topCount = 5;

  /// آخر محتوى اتنشر لكل فصل (علشان مانكتبش نفس الحاجة كل شوية).
  static final Map<String, String> _lastPublished = {};

  static DocumentReference<Map<String, dynamic>> _doc(String classId) =>
      FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .collection('public')
          .doc('honor');

  static bool isPresent(Map<String, bool>? options) {
    if (options == null) return false;
    return options.entries.any((e) =>
        e.value &&
        !StudentModel.isWarningOption(e.key) &&
        !StudentModel.isBirthdayOption(e.key));
  }

  static String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  /// أيام الاجتماعات اللي اتعقدت فعلًا (أي يوم فيه مخدوم حاضر) لحد النهارده، مرتبة.
  static List<String> heldDates(List<StudentModel> students) {
    final today = _todayKey();
    final set = <String>{};
    for (final s in students) {
      s.attendance.forEach((date, options) {
        if (date.compareTo(today) <= 0 && isPresent(options)) set.add(date);
      });
    }
    return set.toList()..sort();
  }

  /// نقاط المخدوم في شهر معين (yyyy-MM).
  static int monthPoints(
      StudentModel s, String month, Map<String, int> cardPoints) {
    var total = 0;
    s.attendance.forEach((date, options) {
      if (!date.startsWith(month)) return;
      options.forEach((option, checked) {
        if (checked) total += StudentModel.optionValue(option, cardPoints);
      });
    });
    return total;
  }

  /// عدد الاجتماعات المتتالية اللي حضرها لحد آخر اجتماع.
  static int currentStreak(StudentModel s, List<String> held) {
    var count = 0;
    for (final date in held.reversed) {
      if (!isPresent(s.attendance[date])) break;
      count++;
    }
    return count;
  }

  /// أول مخدوم حل كل مسابقة اتعملت الشهر ده (لكل مسابقة الفايز بتاعها).
  static Future<List<({String title, String studentId, String name})>>
      _firstSolvers(String classId, DateTime now) async {
    final result = <({String title, String studentId, String name})>[];
    final monthStart = DateTime(now.year, now.month).toIso8601String();
    try {
      final comps = await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .collection('competitions')
          .where('createdAt', isGreaterThanOrEqualTo: monthStart)
          .get()
          .timeout(const Duration(seconds: 8));
      for (final c in comps.docs) {
        final first = await c.reference
            .collection('results')
            .orderBy('completedAt')
            .limit(1)
            .get()
            .timeout(const Duration(seconds: 8));
        if (first.docs.isNotEmpty) {
          final data = first.docs.first.data();
          final uid = data['userId']?.toString();
          if (uid != null && uid.isNotEmpty) {
            result.add((
              title: c.data()['title']?.toString() ?? 'مسابقة',
              studentId: uid,
              name: data['userName']?.toString() ?? '',
            ));
          }
        }
      }
    } catch (_) {}
    return result;
  }

  static Future<HonorBoard> compute(
    String classId,
    List<StudentModel> students,
    Map<String, int> cardPoints,
  ) async {
    final now = DateTime.now();
    final month = HonorBoard.monthKey(now);
    final held = heldDates(students);
    final heldThisMonth = held.where((d) => d.startsWith(month)).toList();

    final scored = students
        .map((s) => (s: s, pts: monthPoints(s, month, cardPoints)))
        .where((e) => e.pts > 0)
        .toList()
      ..sort((a, b) {
        final c = b.pts.compareTo(a.pts);
        return c != 0 ? c : a.s.name.compareTo(b.s.name);
      });

    final top = <HonorEntry>[];
    for (var i = 0; i < scored.length && i < topCount; i++) {
      // نفس النقاط = نفس المركز
      final rank = i > 0 && scored[i].pts == scored[i - 1].pts
          ? top[i - 1].rank
          : i + 1;
      top.add(HonorEntry(scored[i].s.id, scored[i].s.name, scored[i].pts, rank));
    }

    final winners = await _firstSolvers(classId, now);
    final solvers = winners.map((w) => w.studentId).toSet();
    final badges = <String, List<String>>{};
    void give(String id, String key) => (badges[id] ??= []).add(key);

    for (final e in top.where((e) => e.rank == 1)) {
      give(e.id, HonorBadge.top1.key);
    }
    for (final s in students) {
      if (currentStreak(s, held) >= 4) give(s.id, HonorBadge.streak4.key);
      if (heldThisMonth.length >= 2 &&
          heldThisMonth.every((d) => isPresent(s.attendance[d]))) {
        give(s.id, HonorBadge.fullMonth.key);
      }
      if (solvers.contains(s.id)) give(s.id, HonorBadge.firstSolver.key);
    }

    return HonorBoard(
      competitionWinners: winners,
      month: month,
      top: top,
      badges: badges,
      heldMeetings: heldThisMonth.length,
      updatedAt: now,
    );
  }

  /// بيحسب لوحة الشرف وينشرها للمخدومين (بس لو اتغيرت). فشلها مابيأثرش على أي حاجة.
  static Future<void> publish(
    String classId,
    List<StudentModel> students,
    Map<String, int> cardPoints,
  ) async {
    try {
      final board = await compute(classId, students, cardPoints);
      final map = board.toMap()..remove('updatedAt');
      final signature = jsonEncode(map);
      if (_lastPublished[classId] == signature) return;
      _lastPublished[classId] = signature;
      await _doc(classId).set(board.toMap());
    } catch (e) {
      print('تعذر تحديث لوحة الشرف: $e');
    }
  }

  static Future<HonorBoard?> load(String classId) async {
    final doc = await _doc(classId).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return HonorBoard.fromMap(data);
  }
}
