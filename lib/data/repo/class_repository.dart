import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/meeting_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ClassRepository {
  final FirebaseFirestore firestore;

  ClassRepository({FirebaseFirestore? firestore})
      : firestore = firestore ?? FirebaseFirestore.instance;

  Future<void> addClass(ClassModel classModel) async {
    await firestore
        .collection('classes')
        .doc(classModel.id)
        .set(classModel.toMap());
  }

  Future<void> updateAdminCode(
      ClassModel classModel, String newAdminCode) async {
    String oldAdminCode = classModel.adminCode;
    final QuerySnapshot classesSnapshot = await firestore
        .collection('classes')
        .where('adminCode', isEqualTo: oldAdminCode)
        .get();

    // استخدام WriteBatch لتحديث عدة وثائق دفعة واحدة
    final batch = firestore.batch();

    // إضافة كل فصل إلى الـ batch للتحديث
    for (var doc in classesSnapshot.docs) {
      batch.update(doc.reference, {'adminCode': newAdminCode});
    }

    // تنفيذ جميع التحديثات دفعة واحدة
    await batch.commit();

    // تحديث بيانات الاجتماع المرتبطة بالكود القديم (لو موجودة)
    try {
      await MeetingRepository(firestore: firestore)
          .updateAdminCode(oldAdminCode, newAdminCode);
    } catch (_) {}

    // سجل الاجتماع وأمناءه وصلاحيات فصوله بتنتقل للكود الجديد
    try {
      await AccessRepository(firestore: firestore)
          .migrateMeetingCode(oldAdminCode, newAdminCode);
    } catch (_) {}
  }

  Future<void> updateClassCode(
      ClassModel classModel, String newClassCode) async {
    await firestore
        .collection('classes')
        .doc(classModel.id)
        .update({'classCode': newClassCode});
    // سجل أكواد الفصول (علشان طلبات الانضمام ومنع التكرار)
    final access = AccessRepository(firestore: firestore);
    await access.removeClassCode(classModel.classCode);
    try {
      await access.registerClassCode(newClassCode, classModel.id, classModel.adminCode);
    } catch (_) {}
  }

  /// تعديل نقاط الكروت بس (حقل cardPoints) من غير ما يلمس أي بيانات تانية.
  Future<void> updateCardPoints(
      String classId, Map<String, int> cardPoints) async {
    StudentRepository.invalidateStudentsCache();
    await firestore
        .collection('classes')
        .doc(classId)
        .update({'cardPoints': cardPoints});
  }

  /// تعديل كروت الفصل ونقاطها بس (attendanceOptions + cardPoints)
  /// من غير ما يلمس بيانات المخدومين أو الحضور المسجل.
  Future<void> updateCards(String classId, List<String> attendanceOptions,
      Map<String, int> cardPoints) async {
    StudentRepository.invalidateStudentsCache();
    await firestore.collection('classes').doc(classId).update({
      'attendanceOptions': attendanceOptions,
      'cardPoints': cardPoints,
    });
  }

  /// يُفضّل استخدام StudentRepository.deleteClassWithStudents للحذف الكامل
  /// (Firestore + Authentication). الدالة دي بتمسح مستند الفصل فقط.
  Future<void> deleteClass(String id) async {
    await firestore.collection('classes').doc(id).delete();
  }

  Future<List<ClassModel>> fetchClasses() async {
    final querySnapshot = await firestore.collection('classes').get();
    return querySnapshot.docs
        .map((doc) => ClassModel.fromMap(doc.data(), doc.id))
        .toList();
  }

  Future<bool> isClassExists(String userId) async {
    final doc = await firestore.collection('classes').doc(userId).get();
    return doc.exists;
  }

  Future<String?> getClassIdByCode(String classCode) async {
    final querySnapshot = await firestore
        .collection('classes')
        .where('classCode', isEqualTo: classCode)
        .limit(1)
        .get();

    return querySnapshot.docs.isNotEmpty ? querySnapshot.docs.first.id : null;
  }

  Future<List<ClassModel>> fetchClassesByAdminCode(String adminCode) async {
    final querySnapshot = await firestore
        .collection('classes')
        .where('adminCode', isEqualTo: adminCode)
        .get();
    return querySnapshot.docs
        .map((doc) => ClassModel.fromMap(doc.data(), doc.id))
        .toList();
  }

  Future<ClassModel?> getClassById(String classId) async {
    final doc = await firestore.collection('classes').doc(classId).get();

    if (doc.exists) {
      return ClassModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
    } else {
      return null;
    }
  }

  Future<bool> isCodeExists(String code) async {
    final count = await firestore
        .collection('classes')
        .where('classCode', isEqualTo: code)
        .count()
        .get();
    return count.count! > 0;
  }
}
