import 'package:absence_management/core/current_servant.dart';
import 'package:absence_management/data/models/followup_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// تسجيلات الافتقاد. كل فصل ليه مجموعة followups تحته
/// (classes/{classId}/followups) — مفيش أي تعديل على بيانات المخدومين نفسها.
class FollowUpRepository {
  FollowUpRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _col(String classId) =>
      _firestore.collection('classes').doc(classId).collection('followups');

  Future<FollowUpRecord> add({
    required String classId,
    required String studentId,
    required String studentName,
    required String status,
    String note = '',
  }) async {
    final ref = _col(classId).doc();
    final record = FollowUpRecord(
      id: ref.id,
      classId: classId,
      studentId: studentId,
      studentName: studentName,
      status: status,
      note: note.trim(),
      createdAt: DateTime.now(),
      byUid: FirebaseAuth.instance.currentUser?.uid ?? '',
      byName: await CurrentServant.name(),
    );
    // من غير await للسيرفر: بيتحفظ على الجهاز فورًا ويترفع لما النت يرجع.
    ref.set(record.toMap()).catchError((Object e) {
      print('تعذر رفع تسجيل الافتقاد: $e');
    });
    return record;
  }

  Future<void> delete(String classId, String id) =>
      _col(classId).doc(id).delete();

  /// آخر تسجيلات الافتقاد في الفصل (الأحدث أولًا).
  Future<List<FollowUpRecord>> forClass(String classId,
      {int limit = 300}) async {
    final snap = await _col(classId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs
        .map((d) => FollowUpRecord.fromMap(d.id, classId, d.data()))
        .toList();
  }

  /// تسجيلات افتقاد كذا فصل مع بعض (لأمين الخدمة). الفصل اللي يفشل بيرجع فاضي.
  Future<Map<String, List<FollowUpRecord>>> forClasses(
      Iterable<String> classIds,
      {int limitPerClass = 150}) async {
    final ids = classIds.toList();
    final results = await Future.wait(ids.map((id) =>
        forClass(id, limit: limitPerClass)
            .catchError((Object _) => <FollowUpRecord>[])));
    return {for (var i = 0; i < ids.length; i++) ids[i]: results[i]};
  }

  /// آخر تسجيل لكل مخدوم (من قائمة مرتبة الأحدث أولًا).
  static Map<String, FollowUpRecord> latestByStudent(
      Iterable<FollowUpRecord> records) {
    final map = <String, FollowUpRecord>{};
    for (final r in records) {
      final current = map[r.studentId];
      if (current == null || r.createdAt.isAfter(current.createdAt)) {
        map[r.studentId] = r;
      }
    }
    return map;
  }
}
