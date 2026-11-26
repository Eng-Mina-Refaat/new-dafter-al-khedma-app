import 'package:cloud_firestore/cloud_firestore.dart';

/// تحديث كود الاجتماع المرتبط بكود أمين الاجتماع.
/// إدارة حضور الخدام أُزيلت من التطبيق، مع الاحتفاظ بتحديث الكود
/// حتى لا تنفصل بيانات الاجتماعات القديمة عند تغيير كود الأمين.
class MeetingRepository {
  final FirebaseFirestore _firestore;

  MeetingRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  Future<void> updateAdminCode(String oldCode, String newCode) async {
    final snapshot = await _firestore
        .collection('meetings')
        .where('adminCode', isEqualTo: oldCode)
        .get();
    for (final doc in snapshot.docs) {
      await doc.reference.update({'adminCode': newCode});
    }
  }
}
