import 'dart:async';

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

  /// خادم واحد بعينه (Firebase Auth UID) — مثلًا صاحب المسابقة أو قبول حسابه.
  static String servant(String uid) => 'servant:$uid';

  /// أدمن التطبيق.
  static const String admins = 'admins';
}

/// أنواع الإشعارات وشكلها (الاسم اللي بيظهر + مدة الحذف التلقائي).
class NotificationTypes {
  NotificationTypes._();

  static const String competitionAdded = 'competition_added';
  static const String competitionStarted = 'competition_started';
  static const String cardsRecorded = 'cards_recorded';
  static const String absenceReminder = 'absence_reminder';
  static const String newServant = 'new_servant';
  static const String birthdays = 'birthdays';
  static const String competitionFinished = 'competition_finished';
  static const String accountApproved = 'account_approved';
  static const String meetingReminder = 'meeting_reminder';
  static const String birthdayGreeting = 'birthday_greeting';
  static const String test = 'test';
  static const String absenceFollowup = 'absence_followup';
  static const String accessRequest = 'access_request';
  static const String accessUpdate = 'access_update';

  /// بعد قد إيه الإشعار يتمسح لوحده. null = مايتمسحش تلقائيًا
  /// (زي طلبات الخدام الجداد اللي لازم الأدمن ياخد فيها قرار).
  static Duration? retention(String type) => switch (type) {
        cardsRecorded => const Duration(hours: 48),
        competitionStarted => const Duration(hours: 48),
        competitionFinished => const Duration(days: 7),
        competitionAdded => const Duration(days: 7),
        birthdays => const Duration(days: 10),
        accountApproved => const Duration(days: 7),
        meetingReminder => const Duration(hours: 24),
        birthdayGreeting => const Duration(days: 3),
        test => const Duration(hours: 1),
        absenceFollowup => const Duration(days: 7),
        accessRequest => const Duration(days: 7),
        accessUpdate => const Duration(days: 7),
        _ => null,
      };

  /// اسم التصنيف اللي بيظهر جنب الإشعار.
  static String label(String type) => switch (type) {
        competitionAdded => 'مسابقة جديدة',
        competitionStarted => 'مسابقة',
        cardsRecorded => 'الكروت',
        absenceReminder => 'افتقاد',
        newServant => 'طلب انضمام',
        birthdays => 'أعياد ميلاد',
        competitionFinished => 'نتيجة مسابقة',
        accountApproved => 'حسابك',
        meetingReminder => 'الاجتماع',
        birthdayGreeting => 'عيد ميلادك',
        test => 'تجربة',
        absenceFollowup => 'وحشتنا',
        accessRequest => 'طلب انضمام لفصل',
        accessUpdate => 'الصلاحيات',
        _ => 'إشعار',
      };
}

/// إشعارات داخل التطبيق: بتتخزن في Firestore وبتظهر في جرس الإشعارات
/// (وكمان على الموبايل عن طريق Cloud Function). حالة "مقروء" و"اتمسح عندي"
/// بتتحفظ على الجهاز نفسه.
class NotificationRepository {
  NotificationRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String _readKey = 'read_notification_ids';
  static const String _hiddenKey = 'hidden_notification_ids';
  static const int _maxReadIds = 600;
  static const Duration _keepFor = Duration(days: 30);

  /// إشعارات منتهية اتحاول مسحها في الجلسة دي (علشان مانكررش المحاولة).
  static final Set<String> _cleanupTried = <String>{};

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
      final now = DateTime.now();
      final retention = NotificationTypes.retention(type);
      final data = AppNotification(
        id: id ?? '',
        audience: audience,
        type: type,
        title: title,
        body: body,
        createdAt: now,
        classId: classId,
        studentId: studentId,
        expiresAt: retention == null ? null : now.add(retention),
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

  /// بيبعت الإشعار بس لو مفيش إشعار بنفس المعرّف قبل كده
  /// (علشان مايتبعتش على الموبايلات أكتر من مرة). بيرجع true لو اتبعت.
  Future<bool> sendOnce({
    required String id,
    required String audience,
    required String type,
    required String title,
    required String body,
    String? classId,
    String? studentId,
  }) async {
    try {
      final existing = await _col.doc(id).get();
      if (existing.exists) return false;
    } catch (_) {
      return false; // مفيش نت: نحاول المرة الجاية
    }
    await send(
      id: id,
      audience: audience,
      type: type,
      title: title,
      body: body,
      classId: classId,
      studentId: studentId,
    );
    return true;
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
        id: idPrefix == null
            ? null
            : '${idPrefix}_$audience'.replaceAll('/', '_'),
        classId: classId,
        studentId: studentId,
      );
    }
  }

  /// متابعة لحظية للإشعارات (الأحدث أولًا، آخر 30 يوم، حد أقصى 60).
  /// الإشعارات اللي معادها خلص مابتظهرش، وبنحاول نمسحها من السيرفر.
  /// الترتيب بيتم على الجهاز علشان مانحتاجش Index في Firestore.
  Stream<List<AppNotification>> watch(List<String> audiences) {
    final list = audiences.where((a) => a.isNotEmpty).toSet().toList();
    if (list.isEmpty) return Stream.value(const <AppNotification>[]);
    // استعلام منفصل لكل جمهور (بدل whereIn) علشان قواعد الأمان تقدر
    // تتأكد إن كل واحد بيقرا إشعاراته هو بس.
    late StreamController<List<AppNotification>> controller;
    final latest = <String, List<AppNotification>>{};
    final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];

    void emit() {
      final cutoff = DateTime.now().subtract(_keepFor);
      final byId = <String, AppNotification>{
        for (final items in latest.values)
          for (final n in items) n.id: n,
      };
      final all = byId.values.toList();
      final expired = all
          .where((n) => n.isExpired || n.createdAt.isBefore(cutoff))
          .toList();
      if (expired.isNotEmpty) unawaited(_cleanup(expired));
      final items = all
          .where((n) => !n.isExpired && n.createdAt.isAfter(cutoff))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!controller.isClosed) controller.add(items.take(60).toList());
    }

    controller = StreamController<List<AppNotification>>(
      onListen: () {
        for (final audience in list) {
          subs.add(_col.where('audience', isEqualTo: audience).snapshots().listen(
            (snap) {
              latest[audience] = snap.docs
                  .map((d) => AppNotification.fromMap(d.id, d.data()))
                  .toList();
              emit();
            },
            onError: (_) {
              latest[audience] = const <AppNotification>[];
              emit();
            },
          ));
        }
      },
      onCancel: () async {
        for (final sub in subs) {
          await sub.cancel();
        }
        subs.clear();
      },
    );
    return controller.stream;
  }

  /// مسح الإشعارات المنتهية من السيرفر (توفير مساحة). لو القواعد مش سامحة
  /// بالحذف، مفيش مشكلة — هي كده كده مش بتظهر.
  Future<void> _cleanup(List<AppNotification> expired) async {
    for (final n in expired.take(20)) {
      if (!_cleanupTried.add(n.id)) continue;
      try {
        await _col.doc(n.id).delete().timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
  }

  // ───────────── الحذف ─────────────

  /// حذف إشعار: بيختفي من عندك فورًا، وبيتمسح من السيرفر لو مسموح
  /// (علشان المساحة). الإشعارات المحسوبة على الجهاز (زي تذكير الافتقاد)
  /// بتتخفي بس. بيرجع true لو اتمسح من السيرفر.
  Future<bool> delete(AppNotification n) async {
    await hide([keyOf(n)]);
    if (n.isVirtual) return false;
    try {
      await _col.doc(n.id).delete().timeout(const Duration(seconds: 8));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteMany(Iterable<AppNotification> items) async {
    final list = items.toList();
    await hide(list.map(keyOf));
    for (final n in list.where((n) => !n.isVirtual)) {
      try {
        await _col.doc(n.id).delete().timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
  }

  Future<Set<String>> hiddenIds() => _loadSet(_hiddenKey);

  /// الإشعارات المشتركة (خدام الفصل / الأدمنز): أول ما حد يفتحها بتتعلّم
  /// "اتشافت" عند الكل (بتسجيل seenAt و seenBy على الإشعار نفسه).
  Future<void> markSeenShared(Iterable<AppNotification> items, String byName) async {
    final unseen = items
        .where((n) => !n.isVirtual && n.isShared && n.seenAt == null)
        .take(400)
        .toList();
    if (unseen.isEmpty) return;
    try {
      final batch = _firestore.batch();
      final now = DateTime.now().toIso8601String();
      for (final n in unseen) {
        batch.update(_col.doc(n.id), {'seenAt': now, 'seenBy': byName});
      }
      await batch.commit().timeout(const Duration(seconds: 10));
    } catch (_) {
      // لو القواعد مش سامحة أو مفيش نت: بتفضل مقروءة عندك إنت بس
    }
  }

  Future<void> hide(Iterable<String> keys) => _addToSet(_hiddenKey, keys);

  // ───────────── مقروء / غير مقروء (محلي على الجهاز) ─────────────

  /// مفتاح القراءة: المعرّف + وقت الإنشاء، علشان لو الإشعار اتحدّث (نفس المعرّف)
  /// يرجع غير مقروء تاني.
  static String keyOf(AppNotification n) =>
      '${n.id}|${n.createdAt.millisecondsSinceEpoch}';

  Future<Set<String>> readIds() => _loadSet(_readKey);

  Future<void> markRead(Iterable<String> ids) => _addToSet(_readKey, ids);

  Future<Set<String>> _loadSet(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(key) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _addToSet(String key, Iterable<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = prefs.getStringList(key) ?? <String>[];
      final merged = <String>[...current];
      for (final id in ids) {
        if (!merged.contains(id)) merged.add(id);
      }
      final trimmed = merged.length > _maxReadIds
          ? merged.sublist(merged.length - _maxReadIds)
          : merged;
      await prefs.setStringList(key, trimmed);
    } catch (_) {}
  }
}
