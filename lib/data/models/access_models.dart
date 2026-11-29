import 'package:absence_management/core/church_names.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _date(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

String _s(dynamic v) => v?.toString() ?? '';

/// مصدر الصلاحية: الخادم وصل للفصل/الاجتماع إزاي.
class AccessSource {
  AccessSource._();

  static const String creator = 'creator';
  static const String legacy = 'legacy';
  static const String request = 'request';
  static const String manual = 'manual';

  static String label(String source) => switch (source) {
        creator => 'عامل الفصل',
        legacy => 'من النسخة القديمة',
        request => 'طلب بالكود',
        manual => 'اتضاف يدوي',
        _ => '',
      };
}

/// كنيسة: `churches/{churchId}`.
class ChurchModel {
  final String id;
  final String name;

  const ChurchModel({required this.id, required this.name});

  factory ChurchModel.fromMap(String id, Map<String, dynamic> map) =>
      ChurchModel(id: id, name: _s(map['name']).isEmpty ? id : _s(map['name']));
}

/// اجتماع: `church_meetings/{adminCode}`.
/// كود أمين الاجتماع هو معرّف الاجتماع (زي ما التطبيق شغال بيه من الأول).
class ChurchMeeting {
  final String adminCode;
  final String name;
  final String churchId;
  final String churchName;
  final String meetingDay;

  const ChurchMeeting({
    required this.adminCode,
    required this.name,
    required this.churchId,
    required this.churchName,
    required this.meetingDay,
  });

  String get title => churchName.isEmpty ? name : '$name — $churchName';

  factory ChurchMeeting.fromMap(String id, Map<String, dynamic> map) =>
      ChurchMeeting(
        adminCode: id,
        name: _s(map['name']),
        churchId: _s(map['churchId']),
        churchName: _s(map['churchName']),
        meetingDay: _s(map['meetingDay']).isEmpty ? 'الجمعة' : _s(map['meetingDay']),
      );

  /// اجتماع محسوب من بيانات فصل (لو الأدمن لسه ماجهزش السجل).
  factory ChurchMeeting.fromClass(ClassModel c) => ChurchMeeting(
        adminCode: c.adminCode.trim(),
        name: c.className.trim(),
        churchId: c.churchId.isNotEmpty ? c.churchId : churchIdFor(c.churchName),
        churchName: c.churchName.trim(),
        meetingDay: c.meetingDay,
      );

  Map<String, dynamic> toMap() => {
        'adminCode': adminCode,
        'name': name,
        'churchId': churchId,
        'churchName': churchName,
        'meetingDay': meetingDay,
      };
}

/// صلاحية خادم على فصل: `class_grants/{classId}__{uid}`.
class ClassGrant {
  final String id;
  final String uid;
  final String classId;
  final String classLabel;
  final String adminCode;
  final String churchId;
  final String meetingName;
  final String churchName;
  final String servantName;
  final String servantPhone;
  final String source;
  final String grantedByName;
  final DateTime? createdAt;

  const ClassGrant({
    required this.id,
    required this.uid,
    required this.classId,
    required this.classLabel,
    required this.adminCode,
    required this.churchId,
    this.meetingName = '',
    this.churchName = '',
    required this.servantName,
    required this.servantPhone,
    required this.source,
    required this.grantedByName,
    this.createdAt,
  });

  static String docId(String classId, String uid) => '${classId}__$uid';

  /// اسم الفصل للعرض (لو الاسم المختصر فاضي بنعرض المعرّف).
  String get title => classLabel.isEmpty ? classId : classLabel;

  String get place => [meetingName, churchName].where((p) => p.isNotEmpty).join(' — ');

  factory ClassGrant.fromMap(String id, Map<String, dynamic> map) => ClassGrant(
        id: id,
        uid: _s(map['uid']),
        classId: _s(map['classId']),
        classLabel: _s(map['classLabel']),
        adminCode: _s(map['adminCode']),
        churchId: _s(map['churchId']),
        meetingName: _s(map['meetingName']),
        churchName: _s(map['churchName']),
        servantName: _s(map['servantName']),
        servantPhone: _s(map['servantPhone']),
        source: _s(map['source']),
        grantedByName: _s(map['grantedByName']),
        createdAt: _date(map['createdAt']),
      );
}

/// أمين اجتماع: `meeting_grants/{adminCode}__{uid}`.
class MeetingGrant {
  final String id;
  final String uid;
  final String adminCode;
  final String meetingName;
  final String churchId;
  final String churchName;
  final String servantName;
  final String servantPhone;
  final String source;
  final String grantedByName;
  final DateTime? createdAt;

  const MeetingGrant({
    required this.id,
    required this.uid,
    required this.adminCode,
    required this.meetingName,
    required this.churchId,
    required this.churchName,
    required this.servantName,
    required this.servantPhone,
    required this.source,
    required this.grantedByName,
    this.createdAt,
  });

  static String docId(String adminCode, String uid) => '${adminCode}__$uid';

  String get title => churchName.isEmpty ? meetingName : '$meetingName — $churchName';

  factory MeetingGrant.fromMap(String id, Map<String, dynamic> map) => MeetingGrant(
        id: id,
        uid: _s(map['uid']),
        adminCode: _s(map['adminCode']),
        meetingName: _s(map['meetingName']),
        churchId: _s(map['churchId']),
        churchName: _s(map['churchName']),
        servantName: _s(map['servantName']),
        servantPhone: _s(map['servantPhone']),
        source: _s(map['source']),
        grantedByName: _s(map['grantedByName']),
        createdAt: _date(map['createdAt']),
      );
}

/// حالات طلب الانضمام بالكود.
class AccessRequestStatus {
  AccessRequestStatus._();

  /// لسه السيرفر بيتأكد من الكود.
  static const String checking = 'new';
  static const String pending = 'pending';
  static const String approved = 'approved';
  static const String rejected = 'rejected';
  static const String invalid = 'invalid';
  static const String already = 'already';
}

/// طلب انضمام بالكود: `access_requests/{uid}__{code}`.
/// الخادم بيكتب الكود بس، وCloud Function بتكمّل بيانات الفصل والاجتماع.
class AccessRequest {
  final String id;
  final String uid;
  final String code;
  final bool legacy;
  final String status;
  final String reason;

  /// 'class' = خادم فصل، 'meeting' = أمين اجتماع.
  final String kind;
  final String classId;
  final String classLabel;
  final String adminCode;
  final String churchId;
  final String churchName;
  final String meetingName;
  final String servantName;
  final String servantPhone;

  /// كنيسة الخادم (من أول صلاحية اتسجلتله). فاضي = خادم جديد.
  final String servantChurchId;
  final String decidedByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AccessRequest({
    required this.id,
    required this.uid,
    required this.code,
    required this.legacy,
    required this.status,
    required this.reason,
    required this.kind,
    required this.classId,
    required this.classLabel,
    required this.adminCode,
    required this.churchId,
    required this.churchName,
    required this.meetingName,
    required this.servantName,
    required this.servantPhone,
    this.servantChurchId = '',
    required this.decidedByName,
    this.createdAt,
    this.updatedAt,
  });

  /// الخادم تبع كنيسة غير كنيسة الطلب؟ (الموافقة ساعتها للأدمن بس)
  bool get isOtherChurch =>
      servantChurchId.isNotEmpty && churchId.isNotEmpty && servantChurchId != churchId;

  bool get isMeeting => kind == 'meeting';

  /// اسم المكان اللي الطلب عليه (الفصل أو الاجتماع).
  String get targetLabel {
    if (isMeeting) {
      return churchName.isEmpty
          ? 'أمانة اجتماع $meetingName'
          : 'أمانة اجتماع $meetingName — $churchName';
    }
    final parts = [
      if (classLabel.isNotEmpty) classLabel,
      if (meetingName.isNotEmpty) meetingName,
      if (churchName.isNotEmpty) churchName,
    ];
    return parts.isEmpty ? classId : parts.join(' — ');
  }

  String get statusLabel => switch (status) {
        AccessRequestStatus.checking => 'بيتم التأكد من الكود...',
        AccessRequestStatus.pending => isMeeting
            ? 'مستني موافقة الأدمن'
            : 'مستني موافقة أمين الاجتماع',
        AccessRequestStatus.approved => 'اتقبل ✅',
        AccessRequestStatus.rejected => 'اترفض',
        AccessRequestStatus.already => 'إنت ليك صلاحية عليه بالفعل',
        AccessRequestStatus.invalid => reason == 'account'
            ? 'حسابك لسه مش متفعّل'
            : 'الكود ده مش موجود',
        _ => status,
      };

  factory AccessRequest.fromMap(String id, Map<String, dynamic> map) => AccessRequest(
        id: id,
        uid: _s(map['uid']),
        code: _s(map['code']),
        legacy: map['legacy'] == true,
        status: _s(map['status']),
        reason: _s(map['reason']),
        kind: _s(map['kind']).isEmpty ? 'class' : _s(map['kind']),
        classId: _s(map['classId']),
        classLabel: _s(map['classLabel']),
        adminCode: _s(map['adminCode']),
        churchId: _s(map['churchId']),
        churchName: _s(map['churchName']),
        meetingName: _s(map['meetingName']),
        servantName: _s(map['servantName']),
        servantPhone: _s(map['servantPhone']),
        servantChurchId: _s(map['servantChurchId']),
        decidedByName: _s(map['decidedByName']),
        createdAt: _date(map['createdAt']),
        updatedAt: _date(map['updatedAt']),
      );
}
