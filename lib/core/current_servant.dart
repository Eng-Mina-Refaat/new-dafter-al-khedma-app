import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// اسم المستخدم الحالي (خادم أو أدمن) علشان يظهر في التسجيلات
/// زي "اتصل بيه: مينا". بيتحفظ في الذاكرة بعد أول مرة.
class CurrentServant {
  CurrentServant._();

  static String? _uid;
  static String? _name;

  static Future<String> name() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'خادم';
    if (_uid == user.uid && _name != null) return _name!;
    String? found;
    final db = FirebaseFirestore.instance;
    for (final col in ['users', 'admins']) {
      try {
        final doc = await db
            .collection(col)
            .doc(user.uid)
            .get()
            .timeout(const Duration(seconds: 4));
        final n = doc.data()?['name']?.toString().trim();
        if (n != null && n.isNotEmpty) {
          found = n;
          break;
        }
      } catch (_) {}
    }
    found ??= user.displayName?.trim().isNotEmpty == true
        ? user.displayName!.trim()
        : (user.email ?? 'خادم').split('@').first;
    _uid = user.uid;
    _name = found;
    return found;
  }
}
