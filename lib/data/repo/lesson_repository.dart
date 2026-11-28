import 'package:absence_management/core/current_servant.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// موضوع درس يوم اجتماع. المجموعة: classes/{classId}/lessons/{yyyy-MM-dd}
class LessonNote {
  final String date; // yyyy-MM-dd
  final String topic;
  final String verse;
  final String notes;
  final String byName;
  final DateTime updatedAt;

  const LessonNote({
    required this.date,
    required this.topic,
    this.verse = '',
    this.notes = '',
    this.byName = '',
    required this.updatedAt,
  });

  factory LessonNote.fromMap(String id, Map<String, dynamic> m) => LessonNote(
        date: m['date']?.toString() ?? id,
        topic: m['topic']?.toString() ?? '',
        verse: m['verse']?.toString() ?? '',
        notes: m['notes']?.toString() ?? '',
        byName: m['byName']?.toString() ?? '',
        updatedAt: DateTime.tryParse(m['updatedAt']?.toString() ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toMap() => {
        'date': date,
        'topic': topic,
        'verse': verse,
        'notes': notes,
        'byName': byName,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

class LessonRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _col(String classId) =>
      _firestore.collection('classes').doc(classId).collection('lessons');

  Future<List<LessonNote>> forClass(String classId) async {
    final snap = await _col(classId).orderBy('date', descending: true).get();
    return snap.docs.map((d) => LessonNote.fromMap(d.id, d.data())).toList();
  }

  /// بيحفظ موضوع يوم معين (لو موجود بيتعدّل). بيتحفظ على الجهاز فورًا لو مفيش نت.
  Future<LessonNote> save(String classId,
      {required String date,
      required String topic,
      String verse = '',
      String notes = ''}) async {
    final note = LessonNote(
      date: date,
      topic: topic.trim(),
      verse: verse.trim(),
      notes: notes.trim(),
      byName: await CurrentServant.name(),
      updatedAt: DateTime.now(),
    );
    _col(classId).doc(date).set(note.toMap()).catchError((Object e) {
      print('تعذر رفع موضوع الدرس: $e');
    });
    return note;
  }

  Future<void> delete(String classId, String date) =>
      _col(classId).doc(date).delete();

  /// توحيد الكتابة العربية علشان نكتشف المواضيع المتكررة
  /// (أ/إ/آ → ا، ة → ه، ى → ي، وشيل التشكيل والمسافات الزيادة).
  static String normalize(String text) {
    var t = text.trim().toLowerCase();
    t = t.replaceAll(RegExp('[ً-ْـ]'), '');
    t = t.replaceAll(RegExp('[أإآ]'), 'ا');
    t = t.replaceAll('ة', 'ه').replaceAll('ى', 'ي');
    t = t.replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ');
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// المواضيع اللي شبه الموضوع ده واتشرحت قبل كده (غير اليوم نفسه).
  static List<LessonNote> similar(
      List<LessonNote> all, String topic, String exceptDate) {
    final q = normalize(topic);
    if (q.length < 3) return const [];
    final words = q.split(' ').where((w) => w.length >= 3).toSet();
    return all.where((n) {
      if (n.date == exceptDate) return false;
      final t = normalize(n.topic);
      if (t.isEmpty) return false;
      if (t == q || t.contains(q) || q.contains(t)) return true;
      if (words.isEmpty) return false;
      final tw = t.split(' ').where((w) => w.length >= 3).toSet();
      final common = words.intersection(tw).length;
      return common >= 2 || (common >= 1 && words.length == 1);
    }).toList();
  }
}
