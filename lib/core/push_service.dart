import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// معالج الرسايل لما التطبيق يكون مقفول أو في الخلفية.
/// الرسايل اللي فيها `notification` الموبايل بيعرضها لوحده،
/// فالمعالج ده موجود بس علشان Firebase يقدر يصحّي التطبيق لو احتاج.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// إشعارات الموبايل (Push) — بتظهر حتى لو التطبيق مقفول.
///
/// الفكرة: كل "جمهور" في مجموعة `notifications` (زي `admins` أو
/// `class:{classId}`) ليه Topic في Firebase Cloud Messaging بنفس الاسم
/// (بعد تبديل `:` بـ `_`). الجهاز بيشترك في الـ Topics الخاصة بالمستخدم،
/// والـ Cloud Function (في مجلد functions) بتبعت لكل Topic أول ما إشعار
/// جديد يتكتب في Firestore.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  static const String channelId = 'high_importance_channel';
  static const String _channelName = 'إشعارات دفتر الخدمة';
  static const String _prefsPrefix = 'push_topics_';
  static const String _groupsKey = 'push_topic_groups';

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionAsked = false;

  /// اسم الـ Topic المقابل للجمهور. FCM بيقبل حروف إنجليزي وأرقام و - _ . ~ % بس،
  /// ومعرّفات الفصول عربي (زي "الكنيسة - اعدادي (بنات)")، فبنشفّرها بـ %
  /// (نفس الطريقة بالظبط في functions/index.js) علشان كل فصل ياخد Topic خاص بيه.
  static String topicFor(String audience) {
    final i = audience.indexOf(':');
    if (i < 0) return _encode(audience);
    return '${audience.substring(0, i)}_${_encode(audience.substring(i + 1))}';
  }

  static String _encode(String value) => Uri.encodeComponent(value)
      .replaceAll('!', '%21')
      .replaceAll('*', '%2A')
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29');

  /// بيتنادى مرة واحدة في main بعد Firebase.initializeApp.
  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _local.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
      );

      // قناة الإشعارات (أندرويد 8+) — نفس الاسم اللي في AndroidManifest.
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            channelId,
            _channelName,
            description: 'مسابقات، كروت، تذكيرات وطلبات جديدة',
            importance: Importance.high,
          ));

      // لو التطبيق مفتوح قدّامك: FCM مابيعرضش الإشعار لوحده، فبنعرضه إحنا.
      FirebaseMessaging.onMessage.listen(_showForeground);

      // iOS: اعرض الإشعار حتى والتطبيق مفتوح.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
              alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('PushService.init: $e');
    }
  }

  /// طلب إذن الإشعارات (أندرويد 13+ و iOS). بيتطلب مرة واحدة في الجلسة.
  Future<void> _ensurePermission() async {
    if (_permissionAsked) return;
    _permissionAsked = true;
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('PushService.permission: $e');
    }
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final n = message.notification;
    if (n == null) return;
    try {
      await _local.show(
        message.messageId.hashCode,
        n.title,
        n.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@drawable/ic_notification',
            color: const Color(0xFF7552C8),
            // يعرض الرسالة كاملة (أكتر من سطر) لما الإشعار يتفتح
            styleInformation: BigTextStyleInformation(
              n.body ?? '',
              contentTitle: n.title,
            ),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('PushService.show: $e');
    }
  }

  /// بيشترك في جماهير مجموعة معينة ([group] زي 'admin' أو 'class' أو 'makhdom')،
  /// وبيلغي اشتراكات نفس المجموعة القديمة اللي مابقتش مطلوبة
  /// (مثلًا الخادم خرج من فصل ودخل فصل تاني).
  Future<void> setAudiences(String group, List<String> audiences) async {
    if (kIsWeb) return;
    final wanted =
        audiences.where((a) => a.isNotEmpty).map(topicFor).toSet();
    try {
      await _ensurePermission();
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefsPrefix$group';
      final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
      if (current.length == wanted.length && current.containsAll(wanted)) {
        return;
      }
      final messaging = FirebaseMessaging.instance;
      // Topic مستخدم في مجموعة تانية (مثلًا الفصل مفتوح ومتسجل في «فصولي»)
      // مانلغيش الاشتراك فيه.
      final otherTopics = <String>{};
      for (final g in prefs.getStringList(_groupsKey) ?? const <String>[]) {
        if (g == group) continue;
        otherTopics.addAll(prefs.getStringList('$_prefsPrefix$g') ?? const <String>[]);
      }
      for (final topic in current.difference(wanted).difference(otherTopics)) {
        await messaging.unsubscribeFromTopic(topic);
      }
      for (final topic in wanted.difference(current)) {
        await messaging.subscribeToTopic(topic);
      }
      await prefs.setStringList(key, wanted.toList());
      final groups = (prefs.getStringList(_groupsKey) ?? <String>[]).toSet()
        ..add(group);
      await prefs.setStringList(_groupsKey, groups.toList());
    } catch (e) {
      // مفيش نت مثلًا: هنحاول تاني المرة الجاية اللي الصفحة تفتح فيها.
      debugPrint('PushService.setAudiences: $e');
    }
  }

  /// عند تسجيل الخروج: إلغاء كل الاشتراكات علشان الجهاز مايستلمش
  /// إشعارات حساب تاني.
  Future<void> clearAll() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final groups = prefs.getStringList(_groupsKey) ?? const <String>[];
      final messaging = FirebaseMessaging.instance;
      for (final group in groups) {
        final key = '$_prefsPrefix$group';
        for (final topic in prefs.getStringList(key) ?? const <String>[]) {
          try {
            await messaging.unsubscribeFromTopic(topic);
          } catch (_) {}
        }
        await prefs.remove(key);
      }
      await prefs.remove(_groupsKey);
      // بيمسح التوكن كله كضمان إضافي إن مفيش اشتراك قديم يفضل.
      await messaging.deleteToken();
    } catch (e) {
      debugPrint('PushService.clearAll: $e');
    }
  }

  /// حالة الإشعارات على الموبايل ده (لصفحة "اختبار الإشعارات").
  Future<({bool allowed, int topics})> status() async {
    var allowed = false;
    var topics = 0;
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      allowed = settings.authorizationStatus ==
              AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      final prefs = await SharedPreferences.getInstance();
      for (final g in prefs.getStringList(_groupsKey) ?? const <String>[]) {
        topics += (prefs.getStringList('$_prefsPrefix$g') ?? const []).length;
      }
    } catch (_) {}
    return (allowed: allowed, topics: topics);
  }

  /// يطلب الإذن تاني (لو المستخدم رفضه قبل كده بيفتح من إعدادات الموبايل).
  Future<bool> requestPermissionAgain() async {
    try {
      final s = await FirebaseMessaging.instance.requestPermission(
          alert: true, badge: true, sound: true);
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  /// للخادم لما يخرج من الفصل (من غير تسجيل خروج كامل).
  Future<void> clearGroup(String group) => setAudiences(group, const []);
}
