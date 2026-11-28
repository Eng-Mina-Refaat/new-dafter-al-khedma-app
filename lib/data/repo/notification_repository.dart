import 'package:absence_management/data/models/app_notification_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// عناوين الجمهور (مين يستلم الإشعار).
class NotificationAudience {
  NotificationAudience._();

  /// مخدوم واحد (Firebase Auth UID).
  static String student(String uid) => 'student:$uid';

  /// كل مخدومين فصل معين.
  static String classStudents(String classId) => 'class_students:$classId';

  /// خادم الفصل (اللي داخل بكود الفصل).
  static String classServants(String classId) => 'class:$classId';

  /// أدمن التطبيق.
  static const String admins = 'admins';
}

/// إشعارات داخل التطبيق من غير أي سيرفر: بتتخزن في Firestore
/// ويتم عرضها في جرس الإشعارات. حالة "مقروء" بتتحفظ على الجهاز نفسه.
class NotificationRepository {
  NotificationRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String _readKey = 'read_notification_ids';
  static const int _maxReadIds = 600;
  static const Duration _keepFor = Duration(days: 30);

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection('notifications');

  /// بيبعت إشعار. لو [id] اتحدد بيتكتب بنفس المعرّف (تحديث بدل تكرار).
  /// فشل الإرسال عمره ما بيوقف العملية الأساسية.
  Future<void> send({
    required String audience,
    required String type,
    required String title,
    required String body,
    String? id,
    String? classId,
    String? studentId,
  }) async {
    try {
      final data = AppNotification(
        id: id ?? '',
        audience: audience,
        type: type,
        title: title,
        body: body,
        createdAt: DateTime.now(),
        classId: classId,
        studentId: studentId,
      ).toMap();
      // مين بعت الإشعار (بيتستخدم في قواعد الأمان ولمعرفة المصدر)
      final senderUid = FirebaseAuth.instance.currentUser?.uid;
      if (senderUid != null) data['senderUid'] = senderUid;
      if (id != null && id.isNotEmpty) {
        await _col.doc(id).set(data);
      } else {
        await _col.add(data);
      }
    } catch (e) {
      print('تعذر إرسال الإشعار: $e');
    }
  }

  /// بيبعت نفس الإشعار لكذا جمهور (مثلًا كل الأدمنز).
  Future<void> sendToMany({
    required List<String> audiences,
    required String type,
    required String title,
    required String body,
    String? idPrefix,
    String? classId,
    String? studentId,
  }) async {
    for (final audience in audiences) {
      await send(
        audience: audience,
        type: type,
        title: title,
        body: body,
        id: idPrefix == null ? null : '${idPrefix}_$audience'.replaceAll('/', '_'),
        classId: classId,
        studentId: studentId,
      );
    }
  }

  /// متابعة لحظية للإشعارات (الأحدث أولًا، آخر 30 يوم، حد أقصى 60).
  /// الترتيب بيتم على الجهاز علشان مانحتاجش Index في Firestore.
  Stream<List<AppNotification>> watch(List<String> audiences) {
    final list = audiences.where((a) => a.isNotEmpty).toList();
    if (list.isEmpty) return Stream.value(const <AppNotification>[]);
    return _col.where('audience', whereIn: list).snapshots().map((snap) {
      final cutoff = DateTime.now().subtract(_keepFor);
      final items = snap.docs
          .map((d) => AppNotification.fromMap(d.id, d.data()))
          .where((n) => n.createdAt.isAfter(cutoff))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items.take(60).toList();
    });
  }

  // ───────────── مقروء / غير مقروء (محلي على الجهاز) ─────────────

  /// مفتاح القراءة: المعرّف + وقت الإنشاء، علشان لو الإشعار اتحدّث (نفس المعرّف)
  /// يرجع غير مقروء تاني.
  static String keyOf(AppNotification n) =>
      '${n.id}|${n.createdAt.millisecondsSinceEpoch}';

  Future<Set<String>> readIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_readKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> markRead(Iterable<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = prefs.getStringList(_readKey) ?? <String>[];
      final merged = <String>[...current];
      for (final id in ids) {
        if (!merged.contains(id)) merged.add(id);
      }
      final trimmed = merged.length > _maxReadIds
          ? merged.sublist(merged.length - _maxReadIds)
          : merged;
      await prefs.setStringList(_readKey, trimmed);
    } catch (_) {}
  }
}
