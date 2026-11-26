import 'package:absence_management/data/models/notification_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// إنشاء إشعار جديد
  Future<String> createNotification(NotificationModel notification) async {
    try {
      final docRef = await _firestore.collection('notifications').add(notification.toMap());
      return docRef.id;
    } catch (e) {
      throw Exception('فشل إنشاء الإشعار: $e');
    }
  }

  /// إرسال إشعار لمستخدم محدد
  Future<void> sendToUser({
    required String userId,
    required String title,
    required String body,
    required String type,
    Map<String, dynamic>? data,
  }) async {
    final notification = NotificationModel(
      id: '', // سيتم تعيينه من قبل Firestore
      title: title,
      body: body,
      type: type,
      targetUserId: userId,
      data: data,
      createdAt: DateTime.now(),
    );
    await createNotification(notification);
  }

  /// إرسال إشعار لدور معين (جميع المستخدمين بهذا الدور)
  Future<void> sendToRole({
    required String role,
    required String title,
    required String body,
    required String type,
    Map<String, dynamic>? data,
    String? classId,
  }) async {
    final notification = NotificationModel(
      id: '',
      title: title,
      body: body,
      type: type,
      targetRole: role,
      data: {...?data, if (classId != null) 'classId': classId},
      createdAt: DateTime.now(),
    );
    await createNotification(notification);
  }

  /// إرسال إشعار لجميع الأدمن
  Future<void> sendToAdmins({
    required String title,
    required String body,
    required String type,
    Map<String, dynamic>? data,
  }) async {
    await sendToRole(
      role: 'admin',
      title: title,
      body: body,
      type: type,
      data: data,
    );
  }

  /// جلب إشعارات مستخدم معين
  Future<List<NotificationModel>> getUserNotifications(String userId, {int limit = 50}) async {
    try {
      final snapshot = await _firestore
          .collection('notifications')
          .where('targetUserId', isEqualTo: userId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => NotificationModel.fromMap(doc.id, doc.data()))
          .toList();
    } catch (e) {
      throw Exception('فشل جلب الإشعارات: $e');
    }
  }

  /// جلب إشعارات دور معين
  Future<List<NotificationModel>> getRoleNotifications(String role, {int limit = 50}) async {
    try {
      final snapshot = await _firestore
          .collection('notifications')
          .where('targetRole', isEqualTo: role)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => NotificationModel.fromMap(doc.id, doc.data()))
          .toList();
    } catch (e) {
      throw Exception('فشل جلب الإشعارات: $e');
    }
  }

  /// تعليم إشعار كمقروء
  Future<void> markAsRead(String notificationId) async {
    try {
      await _firestore.collection('notifications').doc(notificationId).update({
        'isRead': true,
        'readAt': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      throw Exception('فشل تحديث الإشعار: $e');
    }
  }

  /// تعليم جميع الإشعارات كمقروءة لمستخدم
  Future<void> markAllAsRead(String userId) async {
    try {
      final batch = _firestore.batch();
      final snapshot = await _firestore
          .collection('notifications')
          .where('targetUserId', isEqualTo: userId)
          .where('isRead', isEqualTo: false)
          .get();

      for (final doc in snapshot.docs) {
        batch.update(doc.reference, {
          'isRead': true,
          'readAt': DateTime.now().toIso8601String(),
        });
      }
      await batch.commit();
    } catch (e) {
      throw Exception('فشل تحديث الإشعارات: $e');
    }
  }

  /// عدد الإشعارات غير المقروءة
  Future<int> getUnreadCount(String userId) async {
    try {
      final snapshot = await _firestore
          .collection('notifications')
          .where('targetUserId', isEqualTo: userId)
          .where('isRead', isEqualTo: false)
          .count()
          .get();
      return snapshot.count ?? 0;
    } catch (e) {
      return 0;
    }
  }

  /// حذف إشعارات قديمة (أكثر من 30 يوماً)
  Future<void> cleanupOldNotifications() async {
    try {
      final cutoff = DateTime.now().subtract(const Duration(days: 30));
      final snapshot = await _firestore
          .collection('notifications')
          .where('createdAt', isLessThan: cutoff.toIso8601String())
          .get();

      final batch = _firestore.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      // تجاهل الأخطاء في التنظيف
    }
  }
}