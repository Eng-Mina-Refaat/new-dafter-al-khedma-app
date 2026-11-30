import 'dart:async';
import 'dart:math';

import 'package:absence_management/core/church_names.dart';
import 'package:absence_management/core/current_servant.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/models/audit_log_model.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/audit_repository.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خادم لقيناه بالبحث (علشان أمين الاجتماع يضيفه لفصل).
class ServantLookup {
  final String uid;
  final String name;
  final String phone;
  final String email;
  final String homeChurchId;

  const ServantLookup({
    required this.uid,
    required this.name,
    required this.phone,
    required this.email,
    required this.homeChurchId,
  });
}

/// نتيجة تجهيز سجل الكنايس والاجتماعات من الفصول الموجودة.
class RegistryReport {
  int churchesCreated = 0;
  int meetingsCreated = 0;
  int classesUpdated = 0;
  int grantsCreated = 0;
  int codesRegistered = 0;
  int lookupsCreated = 0;
  final List<String> problems = [];
}

/// صلاحيات الخدام: مين يشوف أنهي فصل، وأمناء الاجتماعات، وطلبات الانضمام،
/// وسجل الكنايس والاجتماعات.
///
/// المجموعات:
/// - churches/{churchId}
/// - church_meetings/{adminCode}
/// - class_grants/{classId}__{uid}
/// - meeting_grants/{adminCode}__{uid}
/// - access_requests/{uid}__{code}
/// - class_codes/{code}
class AccessRepository {
  AccessRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _churches => _db.collection('churches');
  CollectionReference<Map<String, dynamic>> get _meetings => _db.collection('church_meetings');
  CollectionReference<Map<String, dynamic>> get _classGrants => _db.collection('class_grants');
  CollectionReference<Map<String, dynamic>> get _meetingGrants => _db.collection('meeting_grants');
  CollectionReference<Map<String, dynamic>> get _requests => _db.collection('access_requests');
  CollectionReference<Map<String, dynamic>> get _codes => _db.collection('class_codes');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  static String _now() => DateTime.now().toIso8601String();

  // ───────────────────────── صلاحياتي ─────────────────────────

  Stream<List<ClassGrant>> watchMyClassGrants() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _classGrants.where('uid', isEqualTo: uid).snapshots().map((s) =>
        s.docs.map((d) => ClassGrant.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => a.classLabel.compareTo(b.classLabel)));
  }

  Stream<List<MeetingGrant>> watchMyMeetingGrants() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _meetingGrants.where('uid', isEqualTo: uid).snapshots().map((s) =>
        s.docs.map((d) => MeetingGrant.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => a.meetingName.compareTo(b.meetingName)));
  }

  Stream<List<AccessRequest>> watchMyRequests() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _requests.where('uid', isEqualTo: uid).snapshots().map((s) {
      final list = s.docs.map((d) => AccessRequest.fromMap(d.id, d.data())).toList();
      list.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<List<MeetingGrant>> myMeetingGrants() async {
    final uid = _uid;
    if (uid == null) return const [];
    final s = await _meetingGrants.where('uid', isEqualTo: uid).get();
    return s.docs.map((d) => MeetingGrant.fromMap(d.id, d.data())).toList();
  }

  Future<List<ClassGrant>> myClassGrants() async {
    final uid = _uid;
    if (uid == null) return const [];
    final s = await _classGrants.where('uid', isEqualTo: uid).get();
    return s.docs.map((d) => ClassGrant.fromMap(d.id, d.data())).toList();
  }

  // ───────────────────────── طلبات الانضمام ─────────────────────────

  static String requestId(String uid, String code) => '${uid}__${safeDocId(code)}';

  /// طلب انضمام بكود فصل أو كود أمين اجتماع. السيرفر بيتأكد من الكود
  /// ويبعت لأمين الاجتماع (أو الأدمن). [legacy] = كود كان محفوظ على الموبايل
  /// من النسخة القديمة (الخادم كان شغال بيه فعلًا).
  Future<String> submitCodeRequest(String code, {bool legacy = false}) async {
    final uid = _uid;
    if (uid == null) throw Exception('لازم تسجل دخول الأول');
    final clean = code.trim();
    if (clean.isEmpty) throw Exception('اكتب الكود');
    final id = requestId(uid, clean);
    final ref = _requests.doc(id);
    try {
      final existing = await ref.get();
      if (existing.exists) {
        final status = existing.data()?['status']?.toString() ?? '';
        // طلب لسه شغال أو اتقبل: مانبعتش تاني
        if (status == AccessRequestStatus.pending ||
            status == AccessRequestStatus.checking ||
            status == AccessRequestStatus.approved) {
          return id;
        }
        await ref.delete();
      }
    } catch (_) {
      // مفيش نت: الكتابة هتتبعت لما النت يرجع
    }
    String name = '';
    String phone = '';
    try {
      final me = await _db.collection('users').doc(uid).get();
      name = me.data()?['name']?.toString() ?? '';
      phone = me.data()?['phone']?.toString() ?? '';
    } catch (_) {}
    if (name.isEmpty) name = await CurrentServant.name();
    await ref.set({
      'uid': uid,
      'code': clean,
      'legacy': legacy,
      'status': AccessRequestStatus.checking,
      'servantName': name,
      'servantPhone': phone,
      'createdAt': _now(),
      'updatedAt': _now(),
    });
    return id;
  }

  Stream<AccessRequest?> watchRequest(String id) => _requests.doc(id).snapshots().map(
      (d) => d.exists ? AccessRequest.fromMap(d.id, d.data()!) : null);

  Future<void> dismissMyRequest(AccessRequest r) async {
    try {
      await _requests.doc(r.id).delete();
    } catch (_) {}
  }

  /// الخادم كان داخل فصل (أو اجتماع) بكود محفوظ في النسخة القديمة:
  /// بنسجل صلاحيته مرة واحدة علشان مايتقفلش برّه بعد التحديث.
  Future<void> submitLegacyClaimIfNeeded() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final saved = await SavedAccess.load();
      if (saved == null || saved.code.trim().isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final key = 'legacy_claim_${uid}_${saved.code.trim()}';
      if (prefs.getBool(key) == true) return;
      await submitCodeRequest(saved.code, legacy: true);
      await prefs.setBool(key, true);
    } catch (_) {
      // هنحاول تاني المرة الجاية
    }
  }

  /// الطلبات المستنية: للأدمن كلها، ولأمين الاجتماع طلبات اجتماعاته بس.
  Stream<List<AccessRequest>> watchPendingRequests({List<String>? adminCodes}) {
    List<AccessRequest> parse(QuerySnapshot<Map<String, dynamic>> s) =>
        s.docs.map((d) => AccessRequest.fromMap(d.id, d.data())).toList();
    if (adminCodes == null) {
      return _requests
          .where('status', isEqualTo: AccessRequestStatus.pending)
          .snapshots()
          .map((s) => _sortRequests(parse(s)));
    }
    final codes = adminCodes.where(isValidMeetingCode).toSet().toList();
    if (codes.isEmpty) return Stream.value(const []);
    return _mergeStreams<AccessRequest>(
      [
        for (final c in codes)
          _requests
              .where('adminCode', isEqualTo: c)
              .where('status', isEqualTo: AccessRequestStatus.pending)
              .snapshots()
              .map(parse)
      ],
      _sortRequests,
    );
  }

  static List<AccessRequest> _sortRequests(List<AccessRequest> list) {
    final unique = <String, AccessRequest>{for (final r in list) r.id: r};
    final sorted = unique.values.toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    return sorted;
  }

  Future<void> approveRequest(AccessRequest r) async {
    final me = await CurrentServant.name();
    if (r.isMeeting) {
      await grantMeeting(
        uid: r.uid,
        servantName: r.servantName,
        servantPhone: r.servantPhone,
        meeting: ChurchMeeting(
          adminCode: r.adminCode,
          name: r.meetingName,
          churchId: r.churchId,
          churchName: r.churchName,
          meetingDay: '',
        ),
        source: AccessSource.request,
        notify: false,
      );
    } else {
      await grantClass(
        uid: r.uid,
        servantName: r.servantName,
        servantPhone: r.servantPhone,
        classId: r.classId,
        classLabel: r.classLabel,
        adminCode: r.adminCode,
        churchId: r.churchId,
        meetingName: r.meetingName,
        churchName: r.churchName,
        source: AccessSource.request,
        notify: false,
      );
    }
    await _requests.doc(r.id).update({
      'status': AccessRequestStatus.approved,
      'decidedBy': _uid ?? '',
      'decidedByName': me,
      'updatedAt': _now(),
    });
    await NotificationRepository().send(
      audience: NotificationAudience.servant(r.uid),
      type: NotificationTypes.accessUpdate,
      id: 'access_ok_${r.id}',
      title: '✅ طلبك اتقبل',
      body: '${r.targetLabel}\nتقدر تفتحه دلوقتي من «فصولي».',
    );
  }

  Future<void> rejectRequest(AccessRequest r) async {
    final me = await CurrentServant.name();
    await _requests.doc(r.id).update({
      'status': AccessRequestStatus.rejected,
      'decidedBy': _uid ?? '',
      'decidedByName': me,
      'updatedAt': _now(),
    });
    await NotificationRepository().send(
      audience: NotificationAudience.servant(r.uid),
      type: NotificationTypes.accessUpdate,
      id: 'access_no_${r.id}',
      title: 'طلب الانضمام ماتقبلش',
      body: '${r.targetLabel}\nلو فيه لبس كلّم أمين الاجتماع.',
    );
  }

  // ───────────────────────── إضافة وشيل صلاحيات ─────────────────────────

  Future<void> grantClass({
    required String uid,
    required String servantName,
    required String servantPhone,
    required String classId,
    required String classLabel,
    required String adminCode,
    required String churchId,
    String meetingName = '',
    String churchName = '',
    required String source,
    bool notify = true,
  }) async {
    final me = await CurrentServant.name();
    await _classGrants.doc(ClassGrant.docId(classId, uid)).set({
      'uid': uid,
      'classId': classId,
      'classLabel': classLabel,
      'adminCode': adminCode,
      'churchId': churchId,
      'meetingName': meetingName,
      'churchName': churchName,
      'servantName': servantName,
      'servantPhone': servantPhone,
      'source': source,
      'grantedBy': _uid ?? '',
      'grantedByName': me,
      'createdAt': _now(),
    });
    await _setHomeChurchIfMissing(uid, churchId);
    unawaited(AuditRepository().log(
      action: AuditLogModel.actionGrantAccess,
      details: 'إضافة $servantName خادم على فصل $classLabel',
      actorName: me,
      classId: classId,
      adminCode: adminCode,
    ));
    if (notify) {
      await NotificationRepository().send(
        audience: NotificationAudience.servant(uid),
        type: NotificationTypes.accessUpdate,
        id: 'access_add_${safeDocId(classId)}_$uid',
        title: '✅ اتضافت خادم على فصل $classLabel',
        body: 'ضافك $me. تقدر تفتح الفصل من «فصولي».',
      );
    }
  }

  Future<void> revokeClass(ClassGrant g) async {
    final me = await CurrentServant.name();
    await _classGrants.doc(g.id).delete();
    unawaited(AuditRepository().log(
      action: AuditLogModel.actionRevokeAccess,
      details: 'شيل ${g.servantName} من فصل ${g.classLabel}',
      actorName: me,
      classId: g.classId,
      adminCode: g.adminCode,
    ));
  }

  Future<void> grantMeeting({
    required String uid,
    required String servantName,
    required String servantPhone,
    required ChurchMeeting meeting,
    required String source,
    bool notify = true,
  }) async {
    final me = await CurrentServant.name();
    await _meetingGrants.doc(MeetingGrant.docId(meeting.adminCode, uid)).set({
      'uid': uid,
      'adminCode': meeting.adminCode,
      'meetingName': meeting.name,
      'churchId': meeting.churchId,
      'churchName': meeting.churchName,
      'servantName': servantName,
      'servantPhone': servantPhone,
      'source': source,
      'grantedBy': _uid ?? '',
      'grantedByName': me,
      'createdAt': _now(),
    });
    await _setHomeChurchIfMissing(uid, meeting.churchId);
    unawaited(AuditRepository().log(
      action: AuditLogModel.actionGrantAccess,
      details: 'تعيين $servantName أمين لاجتماع ${meeting.title}',
      actorName: me,
      adminCode: meeting.adminCode,
      churchName: meeting.churchName,
    ));
    if (notify) {
      await NotificationRepository().send(
        audience: NotificationAudience.servant(uid),
        type: NotificationTypes.accessUpdate,
        id: 'access_meet_${safeDocId(meeting.adminCode)}_$uid',
        title: '✅ بقيت أمين اجتماع ${meeting.name}',
        body: '${meeting.title}\nافتح «اجتماعاتي» في التطبيق.',
      );
    }
  }

  Future<void> revokeMeeting(MeetingGrant g) async {
    final me = await CurrentServant.name();
    await _meetingGrants.doc(g.id).delete();
    unawaited(AuditRepository().log(
      action: AuditLogModel.actionRevokeAccess,
      details: 'شيل ${g.servantName} من أمانة اجتماع ${g.title}',
      actorName: me,
      adminCode: g.adminCode,
      churchName: g.churchName,
    ));
  }

  /// أول صلاحية للخادم بتحدد كنيسته (علشان أمين الاجتماع مايضيفش خادم
  /// من كنيسة تانية — دي للأدمن بس).
  Future<void> _setHomeChurchIfMissing(String uid, String churchId) async {
    if (churchId.isEmpty) return;
    try {
      final ref = _db.collection('users').doc(uid);
      final doc = await ref.get();
      if (!doc.exists) return;
      final current = doc.data()?['homeChurchId']?.toString() ?? '';
      if (current.isEmpty) await ref.update({'homeChurchId': churchId});
    } catch (_) {}
  }

  Stream<List<ClassGrant>> watchClassGrantsOfMeeting(String adminCode) => _classGrants
      .where('adminCode', isEqualTo: adminCode)
      .snapshots()
      .map((s) => s.docs.map((d) => ClassGrant.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.servantName.compareTo(b.servantName)));

  Stream<List<MeetingGrant>> watchMeetingAdmins(String adminCode) => _meetingGrants
      .where('adminCode', isEqualTo: adminCode)
      .snapshots()
      .map((s) => s.docs.map((d) => MeetingGrant.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.servantName.compareTo(b.servantName)));

  static ServantLookup? _lookupFrom(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    if (m['status'] != 'approved' || m['isDeleted'] == true) return null;
    return ServantLookup(
      uid: d.id,
      name: m['name']?.toString() ?? '',
      phone: m['phone']?.toString() ?? '',
      email: m['email']?.toString() ?? '',
      homeChurchId: m['homeChurchId']?.toString() ?? '',
    );
  }

  /// الخدام اللي بيظهروا في البحث (وبيتفلتروا بالاسم على الجهاز):
  /// - الأدمن: كل الخدام المتوافق عليهم.
  /// - أمين الاجتماع: خدام اجتماعه بس (اللي ليهم صلاحية على أي فصل فيه + الأمناء).
  ///   الخادم الجديد بيدخل الاجتماع بطلب انضمام بكود الفصل، أو الأدمن يضيفه.
  Future<List<ServantLookup>> servantCandidates({required bool isAdmin, String adminCode = ''}) async {
    try {
      if (isAdmin) {
        final s = await _db
            .collection('users')
            .where('status', isEqualTo: 'approved')
            .limit(500)
            .get();
        return s.docs.map(_lookupFrom).whereType<ServantLookup>().toList()
          ..sort((a, b) => a.name.compareTo(b.name));
      }
      if (!isValidMeetingCode(adminCode)) return const [];
      final found = <String, ServantLookup>{};
      final grants = await _classGrants.where('adminCode', isEqualTo: adminCode).get();
      final admins = await _meetingGrants.where('adminCode', isEqualTo: adminCode).get();
      for (final d in [...grants.docs, ...admins.docs]) {
        final m = d.data();
        final uid = m['uid']?.toString() ?? '';
        if (uid.isEmpty || found.containsKey(uid)) continue;
        found[uid] = ServantLookup(
          uid: uid,
          name: m['servantName']?.toString() ?? '',
          phone: m['servantPhone']?.toString() ?? '',
          email: '',
          homeChurchId: m['churchId']?.toString() ?? '',
        );
      }
      return found.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    } catch (_) {
      return const [];
    }
  }

  /// بحث بالاسم (أوله) في كل الخدام — للخدام الجداد اللي لسه مالهمش كنيسة.
  Future<List<ServantLookup>> searchServantsByName(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final variants = <String>{q};
    // أول حرف ألف بأشكاله
    if (RegExp(r'^[اأإآ]').hasMatch(q)) {
      for (final a in ['ا', 'أ', 'إ']) {
        variants.add(a + q.substring(1));
      }
    }
    final found = <String, ServantLookup>{};
    for (final v in variants) {
      try {
        final s = await _db
            .collection('users')
            .orderBy('name')
            .startAt([v])
            .endAt(['$v\uf8ff'])
            .limit(10)
            .get();
        for (final d in s.docs) {
          final l = _lookupFrom(d);
          if (l != null) found[l.uid] = l;
        }
      } catch (_) {}
    }
    return found.values.toList();
  }

  /// بحث عن خادم متوافق عليه برقم التليفون أو الإيميل (بالظبط).
  Future<List<ServantLookup>> findServants(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final users = _db.collection('users');
    final queries = <Query<Map<String, dynamic>>>[];
    if (q.contains('@')) {
      queries.add(users.where('email', isEqualTo: q.toLowerCase()).limit(3));
    } else {
      final digits = q.replaceAll(RegExp(r'[^0-9+]'), '');
      final variants = <String>{q, digits};
      if (digits.startsWith('+20')) variants.add('0${digits.substring(3)}');
      if (digits.startsWith('20') && digits.length == 12) variants.add('0${digits.substring(2)}');
      for (final v in variants.where((v) => v.isNotEmpty)) {
        queries.add(users.where('phone', isEqualTo: v).limit(3));
      }
    }
    final found = <String, ServantLookup>{};
    for (final q2 in queries) {
      try {
        final s = await q2.get();
        for (final d in s.docs) {
          final m = d.data();
          if (m['status'] != 'approved' || m['isDeleted'] == true) continue;
          found[d.id] = ServantLookup(
            uid: d.id,
            name: m['name']?.toString() ?? '',
            phone: m['phone']?.toString() ?? '',
            email: m['email']?.toString() ?? '',
            homeChurchId: m['homeChurchId']?.toString() ?? '',
          );
        }
      } catch (_) {}
    }
    return found.values.toList();
  }

  /// المستخدم الحالي أدمن؟
  Future<bool> isCurrentUserAdmin() async {
    final uid = _uid;
    if (uid == null) return false;
    try {
      final d = await _db.collection('admins').doc(uid).get();
      final m = d.data();
      return d.exists && m?['isAdmin'] == true && m?['active'] != false;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── الكنايس والاجتماعات ─────────────────────────

  Stream<List<ChurchModel>> watchChurches() => _churches.snapshots().map((s) =>
      s.docs.map((d) => ChurchModel.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Stream<List<ChurchMeeting>> watchMeetings() => _meetings.snapshots().map((s) =>
      s.docs.map((d) => ChurchMeeting.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Future<List<ChurchModel>> fetchChurches() async => (await _churches.get())
      .docs
      .map((d) => ChurchModel.fromMap(d.id, d.data()))
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  Future<List<ChurchMeeting>> fetchMeetings() async => (await _meetings.get())
      .docs
      .map((d) => ChurchMeeting.fromMap(d.id, d.data()))
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  /// دمج كنيسة متسجلة بإسمين (مثلًا "أبي سيفين" و"ابي سيفين") في كنيسة واحدة.
  /// بيغيّر معرّف الكنيسة بس (churchId) — أسماء الفصول ومعرّفاتها زي ما هي.
  Future<void> mergeChurch(ChurchModel from, ChurchModel to) async {
    if (from.id == to.id) return;
    final refs = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
    for (final d in (await _meetings.where('churchId', isEqualTo: from.id).get()).docs) {
      refs[d.reference] = {'churchId': to.id, 'churchName': to.name};
    }
    for (final d in (await _db.collection('classes').where('churchId', isEqualTo: from.id).get()).docs) {
      refs[d.reference] = {'churchId': to.id};
    }
    for (final d in (await _classGrants.where('churchId', isEqualTo: from.id).get()).docs) {
      refs[d.reference] = {'churchId': to.id, 'churchName': to.name};
    }
    for (final d in (await _meetingGrants.where('churchId', isEqualTo: from.id).get()).docs) {
      refs[d.reference] = {'churchId': to.id, 'churchName': to.name};
    }
    for (final d in (await _db.collection('users').where('homeChurchId', isEqualTo: from.id).get()).docs) {
      refs[d.reference] = {'homeChurchId': to.id};
    }
    final entries = refs.entries.toList();
    for (var i = 0; i < entries.length; i += 400) {
      final batch = _db.batch();
      for (final e in entries.skip(i).take(400)) {
        batch.update(e.key, e.value);
      }
      await batch.commit();
    }
    await _churches.doc(from.id).delete();
  }

  Future<ChurchMeeting?> getMeeting(String adminCode) async {
    if (!isValidMeetingCode(adminCode)) return null;
    try {
      final d = await _meetings.doc(adminCode.trim()).get();
      return d.exists ? ChurchMeeting.fromMap(d.id, d.data()!) : null;
    } catch (_) {
      return null;
    }
  }

  /// بيانات الاجتماع: من السجل، ولو مش موجود من أول فصل فيه.
  Future<ChurchMeeting?> resolveMeeting(String adminCode, {ClassModel? sample}) async {
    final m = await getMeeting(adminCode);
    if (m != null) return m;
    if (sample != null && sample.adminCode.trim() == adminCode.trim()) {
      return ChurchMeeting.fromClass(sample);
    }
    return null;
  }

  Future<String> addChurch(String name) async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final id = churchIdFor(clean);
    final ref = _churches.doc(id);
    final existing = await ref.get();
    if (!existing.exists) {
      await ref.set({'name': clean, 'createdAt': _now(), 'createdBy': _uid ?? ''});
    }
    return id;
  }

  Future<bool> isMeetingCodeTaken(String code) async {
    final c = code.trim();
    final meeting = await _meetings.doc(c).get();
    if (meeting.exists) return true;
    final classes = await _db
        .collection('classes')
        .where('adminCode', isEqualTo: c)
        .limit(1)
        .get();
    return classes.docs.isNotEmpty;
  }

  Future<String> generateMeetingCode() async {
    final random = Random();
    for (var i = 0; i < 20; i++) {
      final code = (100000 + random.nextInt(900000)).toString();
      if (!await isMeetingCodeTaken(code)) return code;
    }
    throw Exception('تعذر توليد كود، حاول تاني');
  }

  Future<void> addMeeting({
    required ChurchModel church,
    required String name,
    required String meetingDay,
    required String adminCode,
  }) async {
    final code = adminCode.trim();
    if (!isValidMeetingCode(code)) throw Exception('الكود مينفعش يكون فيه "/"');
    if (await isMeetingCodeTaken(code)) throw Exception('الكود ده مستخدم لاجتماع تاني');
    await _meetings.doc(code).set({
      'adminCode': code,
      'name': name.trim(),
      'churchId': church.id,
      'churchName': church.name,
      'meetingDay': meetingDay,
      'createdAt': _now(),
      'createdBy': _uid ?? '',
    });
  }

  /// تعديل اسم/يوم الاجتماع: بيتغير في سجل الاجتماع وفي كل فصوله
  /// (اسم الاجتماع ويوم الاجتماع اللي بتستخدمهم صفحة الكروت والحضور)
  /// وفي الصلاحيات. معرّفات الفصول مابتتغيرش.
  Future<int> updateMeetingInfo(ChurchMeeting m, {String? name, String? meetingDay}) async {
    final code = m.adminCode;
    final newName = name?.trim();
    await _meetings.doc(code).update({
      if (newName != null && newName.isNotEmpty) 'name': newName,
      if (meetingDay != null) 'meetingDay': meetingDay,
    });
    final refs = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
    final classes = await _db.collection('classes').where('adminCode', isEqualTo: code).get();
    for (final d in classes.docs) {
      refs[d.reference] = {
        if (newName != null && newName.isNotEmpty) 'className': newName,
        if (meetingDay != null) 'meetingDay': meetingDay,
      };
    }
    if (newName != null && newName.isNotEmpty) {
      for (final d in (await _classGrants.where('adminCode', isEqualTo: code).get()).docs) {
        refs[d.reference] = {'meetingName': newName};
      }
      for (final d in (await _meetingGrants.where('adminCode', isEqualTo: code).get()).docs) {
        refs[d.reference] = {'meetingName': newName};
      }
    }
    await _updateAll(refs);
    return classes.docs.length;
  }

  Future<void> _updateAll(Map<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>> refs) async {
    final entries = refs.entries.where((e) => e.value.isNotEmpty).toList();
    for (var i = 0; i < entries.length; i += 400) {
      final batch = _db.batch();
      for (final e in entries.skip(i).take(400)) {
        batch.update(e.key, e.value);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteWhere(Query<Map<String, dynamic>> query) async {
    final docs = (await query.get()).docs;
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  Future<int> countMeetingClasses(String adminCode) async {
    final s = await _db.collection('classes').where('adminCode', isEqualTo: adminCode).get();
    return s.docs.length;
  }

  /// مسح اجتماع (أدمن): فصوله بمخدوميها، وأمناءه، وكل الصلاحيات والطلبات عليه.
  /// كل الخدام اللي كانوا داخلين عليه بيطلعوا. مابيرجعش.
  Future<int> deleteMeeting(ChurchMeeting m) async {
    final code = m.adminCode;
    final classes = await _db.collection('classes').where('adminCode', isEqualTo: code).get();
    final students = StudentRepository();
    for (final c in classes.docs) {
      await students.deleteClassWithStudents(c.id);
    }
    await _deleteWhere(_classGrants.where('adminCode', isEqualTo: code));
    await _deleteWhere(_meetingGrants.where('adminCode', isEqualTo: code));
    await _deleteWhere(_requests.where('adminCode', isEqualTo: code));
    await _deleteWhere(_codes.where('adminCode', isEqualTo: code));
    await _meetings.doc(code).delete();
    unawaited(AuditRepository().log(
      action: AuditLogModel.actionRevokeAccess,
      details: 'مسح اجتماع ${m.title} و${classes.docs.length} فصل وكل الصلاحيات عليه',
      actorName: await CurrentServant.name(),
      adminCode: code,
      churchName: m.churchName,
    ));
    return classes.docs.length;
  }

  /// مسح كنيسة (أدمن): كل اجتماعاتها (بفصولها وصلاحياتها) وسجلها.
  Future<int> deleteChurch(ChurchModel church) async {
    var classes = 0;
    final meetings = await _meetings.where('churchId', isEqualTo: church.id).get();
    for (final d in meetings.docs) {
      classes += await deleteMeeting(ChurchMeeting.fromMap(d.id, d.data()));
    }
    // صلاحيات فاضلة على فصول الكنيسة (لو فيه فصول من غير اجتماع)
    await _deleteWhere(_classGrants.where('churchId', isEqualTo: church.id));
    // الخدام اللي كانوا تبع الكنيسة دي يبقوا من غير كنيسة
    final users = await _db.collection('users').where('homeChurchId', isEqualTo: church.id).get();
    await _updateAll({for (final u in users.docs) u.reference: {'homeChurchId': FieldValue.delete()}});
    await _churches.doc(church.id).delete();
    return classes;
  }

  // ───────────────────────── أكواد الفصول ─────────────────────────

  /// هل كود الفصل مستخدم؟ (الأدمن بيدوّر في الفصول نفسها، والباقي في سجل الأكواد)
  Future<bool> isClassCodeTaken(String code) async {
    final c = code.trim();
    try {
      final d = await _codes.doc(safeDocId(c)).get();
      if (d.exists) return true;
    } catch (_) {}
    try {
      final count = await _db
          .collection('classes')
          .where('classCode', isEqualTo: c)
          .count()
          .get();
      return (count.count ?? 0) > 0;
    } catch (_) {
      // القواعد الجديدة مابتسمحش للخادم يدوّر في كل الفصول — سجل الأكواد كفاية
      return false;
    }
  }

  Future<void> registerClassCode(String code, String classId, String adminCode) async {
    final c = code.trim();
    if (c.isEmpty) return;
    await _codes.doc(safeDocId(c)).set({
      'code': c,
      'classId': classId,
      'adminCode': adminCode,
      'createdAt': _now(),
    });
  }

  Future<void> removeClassCode(String code) async {
    final c = code.trim();
    if (c.isEmpty) return;
    try {
      await _codes.doc(safeDocId(c)).delete();
    } catch (_) {}
  }

  /// الفصل اتمسح: نشيل صلاحياته وكوده من السجل.
  Future<void> removeClassAccess(String classId, {String adminCode = '', String classCode = ''}) async {
    try {
      Query<Map<String, dynamic>> q = _classGrants.where('classId', isEqualTo: classId);
      // أمين الاجتماع بيقرا صلاحيات اجتماعه بس، فلازم الفلتر بالكود
      if (adminCode.isNotEmpty) q = q.where('adminCode', isEqualTo: adminCode);
      final batch = _db.batch();
      for (final d in (await q.get()).docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    } catch (_) {}
    await removeClassCode(classCode);
  }

  // ───────────────────────── نقل فصل / تغيير كود اجتماع (أدمن) ─────────────────────────

  /// نقل فصل لاجتماع تاني: بيغيّر كود الأمين والكنيسة في الفصل وصلاحياته بس.
  Future<void> moveClassToMeeting(ClassModel c, ChurchMeeting target) async {
    final batch = _db.batch();
    batch.update(_db.collection('classes').doc(c.id), {
      'adminCode': target.adminCode,
      'churchId': target.churchId,
    });
    final grants = await _classGrants.where('classId', isEqualTo: c.id).get();
    for (final g in grants.docs) {
      batch.update(g.reference, {'adminCode': target.adminCode, 'churchId': target.churchId});
    }
    if (c.classCode.trim().isNotEmpty) {
      batch.set(_codes.doc(safeDocId(c.classCode)), {
        'code': c.classCode.trim(),
        'classId': c.id,
        'adminCode': target.adminCode,
        'createdAt': _now(),
      });
    }
    await batch.commit();
  }

  /// تغيير كود أمين الاجتماع (بعد ما الفصول نفسها اتحدّثت):
  /// بننقل سجل الاجتماع وأمناءه وصلاحيات فصوله للكود الجديد.
  Future<void> migrateMeetingCode(String oldCode, String newCode) async {
    final from = oldCode.trim();
    final to = newCode.trim();
    if (from == to || !isValidMeetingCode(to)) return;
    final batch = _db.batch();
    if (isValidMeetingCode(from)) {
      final meeting = await _meetings.doc(from).get();
      if (meeting.exists) {
        batch.set(_meetings.doc(to), {...meeting.data()!, 'adminCode': to});
        batch.delete(meeting.reference);
      }
      final admins = await _meetingGrants.where('adminCode', isEqualTo: from).get();
      for (final g in admins.docs) {
        final uid = g.data()['uid']?.toString() ?? '';
        if (uid.isEmpty) continue;
        batch.set(_meetingGrants.doc(MeetingGrant.docId(to, uid)), {...g.data(), 'adminCode': to});
        batch.delete(g.reference);
      }
    }
    final grants = await _classGrants.where('adminCode', isEqualTo: from).get();
    for (final g in grants.docs) {
      batch.update(g.reference, {'adminCode': to});
    }
    final codes = await _codes.where('adminCode', isEqualTo: from).get();
    for (final c in codes.docs) {
      batch.update(c.reference, {'adminCode': to});
    }
    await batch.commit();
  }

  // ───────────────────────── تجهيز البيانات القديمة (أدمن) ─────────────────────────

  /// بيبني سجل الكنايس والاجتماعات من الفصول الموجودة.
  /// بيضيف بس: مابيمسحش ولا بيغيّر أي حاجة موجودة (غير إنه بيكتب
  /// churchId في الفصول اللي مافيهاش).
  Future<RegistryReport> buildRegistryFromClasses() async {
    final report = RegistryReport();
    final classesSnap = await _db.collection('classes').get();
    final classes = classesSnap.docs.map((d) => ClassModel.fromMap(d.data(), d.id)).toList();

    final existingMeetings = {
      for (final d in (await _meetings.get()).docs) d.id: ChurchMeeting.fromMap(d.id, d.data())
    };
    final existingChurches = {for (final d in (await _churches.get()).docs) d.id};
    final existingGrants = {for (final d in (await _classGrants.get()).docs) d.id};
    final existingCodes = {for (final d in (await _codes.get()).docs) d.id};
    final users = {for (final d in (await _db.collection('users').get()).docs) d.id: d.data()};

    final writes = <void Function(WriteBatch)>[];

    String mostCommon(Iterable<String> values) {
      final counts = <String, int>{};
      for (final v in values.where((v) => v.trim().isNotEmpty)) {
        counts[v.trim()] = (counts[v.trim()] ?? 0) + 1;
      }
      if (counts.isEmpty) return '';
      return (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }

    // الاجتماعات حسب كود الأمين
    final byCode = <String, List<ClassModel>>{};
    for (final c in classes) {
      final code = c.adminCode.trim();
      if (code.isEmpty) {
        report.problems.add('فصل من غير كود أمين اجتماع: ${c.id}');
        continue;
      }
      if (!isValidMeetingCode(code)) {
        report.problems.add('كود أمين فيه "/" ولازم يتغير: ${c.id}');
        continue;
      }
      byCode.putIfAbsent(code, () => []).add(c);
    }

    final meetingOf = <String, ChurchMeeting>{};
    byCode.forEach((code, list) {
      final churchNames = list.map((c) => churchIdFor(c.churchName)).toSet();
      if (churchNames.length > 1) {
        report.problems.add('كود الأمين $code مستخدم في أكتر من كنيسة — راجعه من «مراجعة البيانات»');
      }
      final meetingNames = list.map((c) => c.className.trim()).toSet();
      if (meetingNames.length > 1) {
        report.problems.add('كود الأمين $code عليه أكتر من اسم اجتماع: ${meetingNames.join('، ')}');
      }
      final existing = existingMeetings[code];
      if (existing != null) {
        meetingOf[code] = existing;
        return;
      }
      final churchName = mostCommon(list.map((c) => c.churchName));
      final meeting = ChurchMeeting(
        adminCode: code,
        name: mostCommon(list.map((c) => c.className)),
        churchId: churchIdFor(churchName),
        churchName: churchName,
        meetingDay: mostCommon(list.map((c) => c.meetingDay)).isEmpty
            ? 'الجمعة'
            : mostCommon(list.map((c) => c.meetingDay)),
      );
      meetingOf[code] = meeting;
      report.meetingsCreated++;
      writes.add((b) => b.set(_meetings.doc(code), {
            ...meeting.toMap(),
            'createdAt': _now(),
            'createdBy': _uid ?? '',
            'source': 'migration',
          }));
    });

    // الكنايس
    final churchNames = <String, String>{};
    for (final m in meetingOf.values) {
      if (m.churchId.isNotEmpty) churchNames.putIfAbsent(m.churchId, () => m.churchName);
    }
    for (final c in classes) {
      final id = churchIdFor(c.churchName);
      churchNames.putIfAbsent(id, () => c.churchName.trim());
    }
    churchNames.forEach((id, name) {
      if (existingChurches.contains(id)) return;
      report.churchesCreated++;
      writes.add((b) => b.set(_churches.doc(id), {
            'name': name.isEmpty ? id : name,
            'createdAt': _now(),
            'createdBy': _uid ?? '',
            'source': 'migration',
          }));
    });

    for (final c in classes) {
      final meeting = meetingOf[c.adminCode.trim()];
      final churchId = meeting?.churchId ?? churchIdFor(c.churchName);

      // churchId للفصول اللي مافيهاش
      if (c.churchId.isEmpty) {
        report.classesUpdated++;
        writes.add((b) => b.update(_db.collection('classes').doc(c.id), {'churchId': churchId}));
      }

      // سجل كود الفصل
      final code = c.classCode.trim();
      if (code.isNotEmpty && !existingCodes.contains(safeDocId(code))) {
        existingCodes.add(safeDocId(code));
        report.codesRegistered++;
        writes.add((b) => b.set(_codes.doc(safeDocId(code)), {
              'code': code,
              'classId': c.id,
              'adminCode': c.adminCode.trim(),
              'createdAt': _now(),
            }));
      }

      // الخادم اللي عمل الفصل بياخد صلاحية عليه
      final creator = c.createdBy.trim();
      final user = users[creator];
      if (creator.isNotEmpty &&
          user != null &&
          user['isDeleted'] != true &&
          !existingGrants.contains(ClassGrant.docId(c.id, creator))) {
        report.grantsCreated++;
        writes.add((b) => b.set(_classGrants.doc(ClassGrant.docId(c.id, creator)), {
              'uid': creator,
              'classId': c.id,
              'classLabel': c.shortName,
              'adminCode': c.adminCode.trim(),
              'churchId': churchId,
              'meetingName': meeting?.name ?? c.className.trim(),
              'churchName': meeting?.churchName ?? c.churchName.trim(),
              'servantName': user['name']?.toString() ?? '',
              'servantPhone': user['phone']?.toString() ?? '',
              'source': AccessSource.creator,
              'grantedBy': 'system',
              'grantedByName': 'تلقائي (عامل الفصل)',
              'createdAt': _now(),
            }));
        if ((user['homeChurchId']?.toString() ?? '').isEmpty && churchId.isNotEmpty) {
          user['homeChurchId'] = churchId;
          writes.add((b) => b.update(_db.collection('users').doc(creator), {'homeChurchId': churchId}));
        }
      }
    }

    // فهرس دخول المخدومين: كل مخدوم يعرف فصله من غير ما يدوّر في كل الفصول
    // (بعد القواعد الجديدة المخدوم مش هيقدر يقرا فصول غير فصله).
    final lookups = {for (final d in (await _db.collection('student_lookup').get()).docs) d.id};
    final students = await _db.collectionGroup('students').get();
    for (final d in students.docs) {
      final classRef = d.reference.parent.parent;
      if (classRef == null || classRef.parent.id != 'classes') continue;
      if (lookups.contains(d.id)) continue;
      lookups.add(d.id);
      report.lookupsCreated++;
      final classId = classRef.id;
      final studentId = d.id;
      writes.add((b) => b.set(_db.collection('student_lookup').doc(studentId), {
            'classId': classId,
            'studentId': studentId,
          }));
    }

    for (var i = 0; i < writes.length; i += 400) {
      final batch = _db.batch();
      for (final w in writes.skip(i).take(400)) {
        w(batch);
      }
      await batch.commit();
    }
    return report;
  }
}

/// بيدمج كذا Stream في Stream واحد (آخر قيمة من كل واحد).
Stream<List<T>> _mergeStreams<T>(
  List<Stream<List<T>>> streams,
  List<T> Function(List<T>) combine,
) {
  late StreamController<List<T>> controller;
  final latest = <int, List<T>>{};
  final subs = <StreamSubscription<List<T>>>[];
  void emit() {
    controller.add(combine([for (final l in latest.values) ...l]));
  }

  controller = StreamController<List<T>>(
    onListen: () {
      for (var i = 0; i < streams.length; i++) {
        subs.add(streams[i].listen(
          (v) {
            latest[i] = v;
            emit();
          },
          onError: (_) {
            latest[i] = <T>[];
            emit();
          },
        ));
      }
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
      subs.clear();
    },
  );
  return controller.stream;
}
