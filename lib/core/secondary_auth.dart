import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// نسخة Firebase Auth تانية منفصلة عن جلسة المستخدم الأساسية.
///
/// بنستخدمها علشان ننشئ/نحذف حسابات المخدومين من غير ما جلسة الخادم
/// أو الأدمن تتغير. قبل كده التطبيق كان بيسجل دخول بحساب المخدوم في الجلسة
/// الأساسية وبعدين يرجع يسجل دخول الخادم بكلمة مروره المحفوظة على الجهاز —
/// ده كان محتاج حفظ كلمة المرور، وكمان كان بيخلي بعض الكتابات في Firestore
/// تتعمل باسم المخدوم بدل الخادم.
class SecondaryAuth {
  SecondaryAuth._();

  static const String _appName = 'secondaryAuth';
  static FirebaseApp? _app;

  static Future<FirebaseAuth> instance() async {
    _app ??= await _resolveApp();
    return FirebaseAuth.instanceFor(app: _app!);
  }

  static Future<FirebaseApp> _resolveApp() async {
    for (final app in Firebase.apps) {
      if (app.name == _appName) return app;
    }
    return Firebase.initializeApp(
      name: _appName,
      options: Firebase.app().options,
    );
  }

  /// ينشئ حساب مخدوم ويرجع الـ UID بتاعه (من غير ما يغيّر جلسة المستخدم الحالي).
  static Future<String> createAccount(String email, String password) async {
    final auth = await instance();
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid == null) throw Exception('تعذر إنشاء حساب المخدوم');
      return uid;
    } finally {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }

  /// يحذف حساب مخدوم من Authentication (من غير ما يغيّر جلسة المستخدم الحالي).
  static Future<void> deleteAccount(String email, String password) async {
    final auth = await instance();
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await cred.user?.delete();
    } finally {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }
}
