import 'dart:async';

import 'package:absence_management/data/repo/access_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// بيراقب صلاحية الخادم على الفصل (أو الاجتماع) وهو فاتحه.
/// لو الصلاحية اتشالت، أو الفصل/الاجتماع اتمسح، بينادي [onLost] مرة واحدة
/// علشان الصفحة تطلّعه برسالة. الأدمن مابيتراقبش.
class AccessWatcher {
  AccessWatcher._(this._onLost);

  final VoidCallback _onLost;
  final List<StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>> _subs = [];
  final Map<String, bool> _has = {};
  String _meetingKey = '';
  bool _hadAccess = false;
  bool _classSeen = false;
  bool _fired = false;
  bool _disposed = false;

  static String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// خادم جوه صفحة الفصل: صلاحيته = خادم على الفصل أو أمين اجتماعه.
  static Future<AccessWatcher?> forClass(String classId, VoidCallback onLost) async {
    final uid = _uid;
    if (uid == null) return null;
    if (await AccessRepository().isCurrentUserAdmin()) return null;
    final w = AccessWatcher._(onLost);
    final db = FirebaseFirestore.instance;
    w._watch(db.collection('classes').doc(classId), 'class', onExists: (data) {
      final code = data?['adminCode']?.toString().trim() ?? '';
      if (code.isEmpty || code.contains('/')) return;
      final key = 'meeting:$code';
      if (key == w._meetingKey) return;
      w._meetingKey = key;
      w._watch(db.collection('meeting_grants').doc('${code}__$uid'), key);
    });
    w._watch(db.collection('class_grants').doc('${classId}__$uid'), 'grant');
    return w;
  }

  /// أمين الاجتماع جوه صفحة الاجتماع.
  static Future<AccessWatcher?> forMeeting(String adminCode, VoidCallback onLost) async {
    final uid = _uid;
    if (uid == null || adminCode.trim().isEmpty || adminCode.contains('/')) return null;
    if (await AccessRepository().isCurrentUserAdmin()) return null;
    final w = AccessWatcher._(onLost);
    w._meetingKey = 'meeting:${adminCode.trim()}';
    w._watch(
      FirebaseFirestore.instance.collection('meeting_grants').doc('${adminCode.trim()}__$uid'),
      w._meetingKey,
    );
    w._classSeen = true; // مفيش فصل هنا
    w._has['class'] = true;
    return w;
  }

  void _watch(
    DocumentReference<Map<String, dynamic>> ref,
    String key, {
    void Function(Map<String, dynamic>? data)? onExists,
  }) {
    _subs.add(ref.snapshots(includeMetadataChanges: true).listen(
      (snap) {
        // "مش موجود" من الكاش بس مش دليل — نستنى رد السيرفر
        if (!snap.exists && snap.metadata.isFromCache) return;
        _has[key] = snap.exists;
        if (snap.exists && onExists != null) onExists(snap.data());
        _evaluate();
      },
      onError: (_) {
        // القواعد الجديدة بترفض القراءة لما الصلاحية تتشال
        _has[key] = false;
        _evaluate();
      },
    ));
  }

  void _evaluate() {
    if (_fired || _disposed) return;
    final classOk = _has['class'];
    if (classOk == true) _classSeen = true;
    final access = classOk != false &&
        (_has['grant'] == true || (_meetingKey.isNotEmpty && _has[_meetingKey] == true));
    if (access) _hadAccess = true;
    final classGone = _classSeen && classOk == false;
    final lost = _hadAccess && !access;
    if (classGone || lost) {
      _fired = true;
      _onLost();
    }
  }

  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }
}
