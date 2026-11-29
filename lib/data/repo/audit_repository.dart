import 'package:absence_management/data/models/audit_log_model.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// كتابة وقراءة سجل العمليات.
/// المجموعة: audit_logs
class AuditRepository {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  AuditRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  Future<void> log({
    required String action,
    required String details,
    String? actorName,
    String? classId,
    String? className,
    String? studentId,
    String? studentName,
    String? adminCode,
    String? churchName,
    String? classLabel,
  }) async {
    try {
      final user = _auth.currentUser;
      final actorId = user?.uid ?? 'anonymous';
      final name = actorName?.trim().isNotEmpty == true
          ? actorName!.trim()
          : (user?.displayName ?? user?.email ?? 'مستخدم');

      // استكمال بيانات الفصل تلقائيًا حتى تظهر العملية لأمين الاجتماع
      // وحتى يكون السجل مفهومًا دون الاعتماد على أن كل شاشة مررت هذه القيم.
      Map<String, dynamic> classData = {};
      if (classId != null && classId.isNotEmpty) {
        try {
          final classDoc = await _firestore.collection('classes').doc(classId).get(const GetOptions(source: Source.cache));
          classData = classDoc.data() ?? {};
        } catch (_) {
          // لا نمنع العملية الأساسية لو تعذر جلب بيانات الفصل.
        }
        if (classData.isEmpty) {
          try {
            final classDoc = await _firestore
                .collection('classes')
                .doc(classId)
                .get()
                .timeout(const Duration(seconds: 3));
            classData = classDoc.data() ?? {};
          } catch (_) {}
        }
      }

      final resolvedClassName = className ?? classData['className']?.toString();
      final resolvedAdminCode = adminCode ?? classData['adminCode']?.toString();
      final resolvedChurchName = churchName ?? classData['churchName']?.toString();
      String? resolvedClassLabel = classLabel;
      if (resolvedClassLabel == null && classData.isNotEmpty) {
        final label = ClassModel.fromMap(classData, classId ?? '').shortName;
        if (label.isNotEmpty) resolvedClassLabel = label;
      }

      final resolvedClassYear = classData['classYear']?.toString().trim();

      await _firestore.collection('audit_logs').add({
        'action': action,
        'actorId': actorId,
        'actorName': name,
        'details': details,
        'createdAt': DateTime.now().toIso8601String(),
        'createdAtTs': FieldValue.serverTimestamp(),
        if (classId != null) 'classId': classId,
        if (resolvedClassName != null) 'className': resolvedClassName,
        if (studentId != null) 'studentId': studentId,
        if (studentName != null) 'studentName': studentName,
        if (resolvedAdminCode != null) 'adminCode': resolvedAdminCode,
        if (resolvedChurchName != null) 'churchName': resolvedChurchName,
        if (resolvedClassLabel != null) 'classLabel': resolvedClassLabel,
        if (resolvedClassYear != null && resolvedClassYear.isNotEmpty)
          'classYear': resolvedClassYear,
      });
    } catch (e) {
      // السجل مش لازم يوقف العملية الأساسية
      print('Audit log failed: $e');
    }
  }

  Future<List<AuditLogModel>> fetchRecent({
    int limit = 500,
    String? classId,
    List<String> classIds = const [],
    String? adminCode,
    String? action,
  }) async {
    final allowedClassIds = <String>{...classIds};
    if (classId != null && classId.isNotEmpty) allowedClassIds.add(classId);
    final col = _firestore.collection('audit_logs');
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
    if ((adminCode == null || adminCode.isEmpty) && allowedClassIds.isEmpty) {
      // الأدمن: كل السجل بترتيب التاريخ
      final snap = await col.orderBy('createdAt', descending: true).limit(limit).get();
      docs = snap.docs;
    } else {
      // أمين الاجتماع / خادم الفصل: سجل اجتماعه وفصوله بس
      // (استعلامات بفلتر واحد = مش محتاجة indexes، والترتيب على الجهاز).
      final queries = <Query<Map<String, dynamic>>>[
        if (adminCode != null && adminCode.isNotEmpty)
          col.where('adminCode', isEqualTo: adminCode).limit(limit),
        for (final id in allowedClassIds) col.where('classId', isEqualTo: id).limit(limit),
      ];
      final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      Object? lastError;
      for (final q in queries) {
        try {
          for (final d in (await q.get()).docs) {
            byId[d.id] = d;
          }
        } catch (e) {
          lastError = e;
        }
      }
      if (byId.isEmpty && lastError != null) throw lastError;
      docs = byId.values.toList();
    }
    final logs = docs
        .map((d) => AuditLogModel.fromMap(d.id, d.data()))
        .where((log) {
          if (action != null && action.isNotEmpty && log.action != action) return false;
          if (adminCode != null && adminCode.isNotEmpty) {
            final belongsByCode = log.adminCode == adminCode;
            final belongsByLegacyClass = log.classId != null && allowedClassIds.contains(log.classId);
            if (!belongsByCode && !belongsByLegacyClass) return false;
          }
          if (classId != null && classId.isNotEmpty && log.classId != classId) return false;
          if (allowedClassIds.isNotEmpty && (adminCode == null || adminCode.isEmpty) &&
              !allowedClassIds.contains(log.classId)) return false;
          return true;
        }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return logs.length > limit ? logs.sublist(0, limit) : logs;
  }

  /// مسح سجلات معينة (بالـ id) على دفعات علشان التخزين.
  /// بترجع عدد السجلات اللي اتمسحت.
  Future<int> deleteLogs(List<String> ids) async {
    var deleted = 0;
    for (var i = 0; i < ids.length; i += 400) {
      final chunk = ids.skip(i).take(400).toList();
      final batch = _firestore.batch();
      for (final id in chunk) {
        batch.delete(_firestore.collection('audit_logs').doc(id));
      }
      await batch.commit();
      deleted += chunk.length;
    }
    return deleted;
  }
}
