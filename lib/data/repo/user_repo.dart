import 'dart:async';

import 'package:absence_management/core/push_service.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/user_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class UserRepo {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final storage = FlutterSecureStorage(
      aOptions: AndroidOptions(
    encryptedSharedPreferences: true,
  ));

  Future<List<UserModel>> fetchUsers() async {
    try {
      final querySnapshot = await _firestore.collection('users').get();
      return querySnapshot.docs
          .map((doc) => UserModel.fromMap(doc.id, doc.data()))
          .toList();
    } catch (e) {
      throw Exception('خطأ أثناء جلب المستخدمين: ${e.toString()}');
    }
  }

  /// بيمسح أي إيميل/كلمة مرور محفوظين من نسخ قديمة من التطبيق.
  Future<void> clearSavedCredentials() async {
    try {
      await storage.delete(key: 'email');
      await storage.delete(key: 'password');
    } catch (_) {}
  }

  Future<void> deleteUserAccount() async {
    await currentUser?.delete();
  }

  /// هل الـ UID ده أدمن؟ (مستند في مجموعة admins فيه isAdmin == true ومش متعطّل).
  /// لو [throwOnError] اتفعّل بنرمي الخطأ (مثلًا مفيش نت) بدل ما نرجع false.
  Future<bool> isAdminUid(String uid, {bool throwOnError = false}) async {
    try {
      final doc = await _firestore.collection('admins').doc(uid).get();
      final data = doc.data();
      return doc.exists &&
          data != null &&
          data['isAdmin'] == true &&
          data['active'] != false;
    } catch (e) {
      if (throwOnError) rethrow;
      return false;
    }
  }

  /// بيرجّع الأدمن لو فيه جلسة Firebase شغالة — بيستخدم علشان الأدمن
  /// يفضل مسجّل دخول بعد قفل التطبيق.
  /// بيرجع null لو مفيش أدمن مسجّل، و false/true حسب نتيجة التحقق.
  Future<bool?> restoreAdminSession() async {
    try {
      // Firebase بيحفظ الجلسة لوحده بعد قفل التطبيق، فمش محتاجين
      // كلمة المرور محفوظة على الجهاز. لو الجلسة مش موجودة يسجّل دخول تاني.
      final user = _auth.currentUser ??
          await _auth
              .authStateChanges()
              .first
              .timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (user == null) return false;
      return await isAdminUid(user.uid, throwOnError: true);
    } on FirebaseAuthException catch (e) {
      // خطأ شبكة: مانقدرش نتأكد، نسيب الجلسة (لو موجودة) زي ما هي.
      if (e.code == 'network-request-failed' && _auth.currentUser != null) {
        return null;
      }
      return false;
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable' && _auth.currentUser != null) return null;
      return false;
    } catch (_) {
      return false;
    }
  }

  /// متابعة لحظية لمستند الخادم. بيرجع null لو المستند اتحذف فعلًا من السيرفر.
  ///
  /// مهم: لو الموبايل مفيهوش نت والمستند مش متخزن على الجهاز، Firestore بيرجع
  /// "مش موجود" من الكاش — ده مش حذف حقيقي، فبنتجاهله علشان مانطلّعش الخادم غلط.
  Stream<UserModel?> monitorUser(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots(includeMetadataChanges: true)
        .where((s) => s.exists || !s.metadata.isFromCache)
        .map((snapshot) {
      if (snapshot.exists) {
        return UserModel.fromMap(uid, snapshot.data()!);
      }
      return null;
    });
  }

  Future<void> deleteUser(String id) async {
    try {
      await _firestore.collection('users').doc(id).delete();
    } catch (e) {
      throw Exception('خطأ أثناء حذف المستخدم: ${e.toString()}');
    }
  }

  Future<UserModel> register(
      String email, String password, String name, String phone) async {
    try {
      // التحقق من صحة المدخلات
      if (name.isEmpty || phone.isEmpty) {
        throw Exception('يجب ملء جميع الحقول.');
      }

      // إنشاء الحساب في Firebase Authentication
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      User? newUser = userCredential.user;

      if (newUser != null) {
        // كلمة المرور مابقتش بتتحفظ على الجهاز (أمان). نمسح أي نسخة قديمة.
        await clearSavedCredentials();
      }

      // إنشاء كائن المستخدم
      final user = UserModel(
        id: userCredential.user!.uid,
        name: name.trim(),
        email: email.toLowerCase(),
        phone: phone.trim(),
        createdAt: DateTime.now(),
        status: 'pending', // 🟡 في انتظار الموافقة
      );

      // حفظ بيانات المستخدم في Firestore
      await _firestore.collection('users').doc(user.id).set(user.toMap());

      // الموبايل ده يستقبل إشعار "تم قبول حسابك" أول ما الأدمن يوافق
      // (حتى لو التطبيق مقفول).
      unawaited(PushService.instance
          .setAudiences('account', [NotificationAudience.servant(user.id)]));

      // إشعار لكل الأدمنز: في خادم جديد مستني الموافقة
      await NotificationRepository().send(
        audience: NotificationAudience.admins,
        type: 'new_servant',
        title: '👤 طلب انضمام: ${user.name}',
        body: 'خادم جديد عمل حساب ومستني موافقتك.\n'
            '📞 ${user.phone}\n'
            'افتح صفحة «الطلبات» علشان تقبله أو ترفضه.',
        id: 'new_servant_${user.id}',
      );

      return user;
    } on FirebaseAuthException catch (e) {
      // التعامل مع أخطاء Firebase
      const errorMessages = {
        'invalid-email': 'البريد الإلكتروني غير صالح.',
        'email-already-in-use': 'هذا البريد الإلكتروني مستخدم بالفعل.',
        'weak-password': 'كلمة المرور ضعيفة جدًا.',
        'operation-not-allowed': 'تم تعطيل التسجيل لهذا التطبيق.',
        'network-request-failed':
            'فشل الاتصال بالشبكة. تحقق من اتصالك بالإنترنت',
      };

      throw errorMessages[e.code] ?? 'فشل التسجيل: ${e.message}';
    } catch (e) {
      throw Exception('حدث خطأ غير متوقع: $e');
    }
  }

  // Future<UserModel> register(
  //     String email, String password, String name, String phone) async {
  //   try {
  //     // التحقق من صحة المدخلات
  //     if (name.isEmpty || phone.isEmpty) {
  //       throw Exception('يجب ملء جميع الحقول.');
  //     }

  //     // إنشاء الحساب في Firebase Authentication
  //     final userCredential = await _auth.createUserWithEmailAndPassword(
  //       email: email,
  //       password: password,
  //     );

  //     User? newUser = userCredential.user;

  //     if (newUser != null) {
  //       await storage.write(key: 'email', value: email);
  //       await storage.write(key: 'password', value: password);
  //       print("✅ تم حفظ بيانات تسجيل الدخول بنجاح.");
  //     }

  //     // إنشاء كائن المستخدم
  //     final user = UserModel(
  //       id: userCredential.user!.uid,
  //       name: name.trim(),
  //       email: email.toLowerCase(),
  //       phone: phone.trim(),
  //       createdAt: DateTime.now(),
  //       status: 'pending', // 🟡 في انتظار الموافقة
  //     );

  //     // حفظ بيانات المستخدم في Firestore
  //     await _firestore.collection('users').doc(user.id).set(user.toMap());

  //     return user;
  //   } on FirebaseAuthException catch (e) {
  //     // التعامل مع أخطاء Firebase
  //     const errorMessages = {
  //       'invalid-email': 'البريد الإلكتروني غير صالح.',
  //       'email-already-in-use': 'هذا البريد الإلكتروني مستخدم بالفعل.',
  //       'weak-password': 'كلمة المرور ضعيفة جدًا.',
  //       'operation-not-allowed': 'تم تعطيل التسجيل لهذا التطبيق.',
  //       'network-request-failed':
  //           'فشل الاتصال بالشبكة. تحقق من اتصالك بالإنترنت',
  //     };

  //     throw errorMessages[e.code] ?? 'فشل التسجيل: ${e.message}';
  //   } catch (e) {
  //     throw Exception('حدث خطأ غير متوقع: $e');
  //   }
  // }

  Future<UserModel> login(String email, String password) async {
    try {
      // تنظيف المدخلات (إزالة المسافات الزائدة)
      email = email.trim();
      password = password.trim();

      // التحقق من صحة المدخلات قبل إرسالها إلى Firebase
      if (email.isEmpty || password.isEmpty) {
        throw 'يرجى إدخال البريد الإلكتروني وكلمة المرور';
      }

      // تسجيل الدخول باستخدام Firebase
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      User? newUser = userCredential.user;

      if (newUser != null) {
        // كلمة المرور مابقتش بتتحفظ على الجهاز (أمان). نمسح أي نسخة قديمة.
        await clearSavedCredentials();
      }

      // الانتقال إلى الصفحة المناسبة بعد تسجيل الدخول

      // التحقق من وجود رقم المستخدم
      final userId = userCredential.user?.uid;
      if (userId == null) {
        throw 'فشل تسجيل الدخول: لم يتم العثور على معرف المستخدم';
      }

      // أدمن؟ (مجموعة admins) — بيدخل بحساب Firebase Auth حقيقي بدل الحساب الثابت.
      // جلسة Firebase بتفضل محفوظة بعد قفل التطبيق، وحذف حسابات المخدومين
      // بيتم في جلسة منفصلة (SecondaryAuth) من غير كلمة مرور الأدمن.
      Map<String, dynamic>? adminData;
      try {
        final adminDoc = await _firestore.collection('admins').doc(userId).get();
        if (adminDoc.exists && adminDoc.data()?['isAdmin'] == true) {
          adminData = adminDoc.data();
        }
      } catch (e) {
        print('تعذر فحص حساب الأدمن: $e');
      }
      if (adminData != null) {
        if (adminData['active'] == false) {
          await _auth.signOut();
          await storage.deleteAll();
          throw 'تم إيقاف حساب الأدمن ده.';
        }
        final now = DateTime.now();
        try {
          await _firestore
              .collection('admins')
              .doc(userId)
              .update({'lastActiveAt': now.toIso8601String()});
        } catch (_) {}
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isAdminLoggedIn', true);
        return UserModel(
          id: userId,
          name: adminData['name']?.toString() ?? 'الأدمن',
          email: email.toLowerCase(),
          phone: adminData['phone']?.toString() ?? '',
          createdAt: now,
          status: 'approved',
          isAdmin: true,
          lastActiveAt: now,
        );
      }

      // التحقق من وجود المستخدم في Firestore
      final userDoc = await _firestore.collection('users').doc(userId).get();

      if (!userDoc.exists || userDoc.data() == null) {
        // تسجيل خروج المستخدم إذا لم يتم العثور على بياناته في Firestore
        await _auth.signOut();
        throw 'المستخدم غير موجود في قاعدة البيانات';
      }

      // إنشاء كائن المستخدم
      final user = UserModel.fromMap(userId, userDoc.data()!);

      // التحقق من حالة الحساب
      if (user.status != 'approved') {
        // تسجيل خروج المستخدم إذا لم تتم الموافقة على حسابه
        await _auth.signOut();
        throw user.status == 'rejected'
            ? 'تم إيقاف حسابك. تواصل مع المسؤول عن التطبيق.'
            : 'حسابك في انتظار الموافقة من المشرف';
      }

      // تسجيل آخر نشاط (للأدمن يعرف مين بيستخدم التطبيق)
      final now = DateTime.now();
      try {
        await _firestore.collection('users').doc(userId).update({
          'lastActiveAt': now.toIso8601String(),
        });
      } catch (e) {
        print('تعذر تحديث lastActiveAt: $e');
      }

      return user.copyWith(lastActiveAt: now);
    } on FirebaseAuthException catch (e) {
      // تعريف رسائل الخطأ
      final Map<String, String> errorMessages = {
        'invalid-credential': 'البريد الالكتروني او كلمه المرور خطأ',
        'invalid-email': 'البريد الإلكتروني غير صالح',
        'user-not-found': 'لم يتم العثور على مستخدم لهذا البريد الإلكتروني',
        'wrong-password': 'كلمة المرور غير صحيحة',
        'user-disabled': 'تم إيقاف حسابك. تواصل مع المسؤول عن التطبيق.',
        'too-many-requests': 'محاولات تسجيل دخول كثيرة جدًا. حاول لاحقًا',
        'account-exists-with-different-credential':
            'هذا البريد الإلكتروني مرتبط بحساب آخر',
        'network-request-failed':
            'فشل الاتصال بالشبكة. تحقق من اتصالك بالإنترنت',
        'email-already-in-use': 'هذا البريد الإلكتروني مستخدم بالفعل',
      };

      // التعامل مع أخطاء reCAPTCHA والأنشطة غير العادية
      if (e.message?.contains('reCAPTCHA') == true ||
          e.message?.contains('unusual activity') == true ||
          e.message?.contains('blocked') == true) {
        throw 'تم حظر محاولات تسجيل الدخول مؤقتًا بسبب نشاط غير عادي. يرجى المحاولة لاحقًا أو استخدام شبكة مختلفة';
      }

      // إرجاع رسالة الخطأ المناسبة من القاموس أو الرسالة الأصلية
      throw errorMessages[e.code] ?? '${e.message}';
    } catch (e) {
      // الرسائل اللي احنا كاتبينها (نصوص) بتطلع زي ما هي
      if (e is String) rethrow;
      throw 'حدث خطأ غير متوقع: ${e.toString()}';
    }
  }

  Future<void> updateUserStatus(String userId, String status) async {
    if (userId.isEmpty) throw Exception('معرّف المستخدم غير صالح.');
    if (status.isEmpty) throw Exception('حالة المستخدم غير صالحة.');

    try {
      await _firestore.collection('users').doc(userId).update({
        'status': status,
      });
      await FirebaseAuth.instance.currentUser?.getIdTokenResult(true);
    } catch (e) {
      throw Exception('فشل تحديث حالة المستخدم: $e');
    }
  }

  Future<void> approveUser(String userId) async =>
      updateUserStatus(userId, 'approved');

  // ✅ رفض المستخدم
  Future<void> rejectUser(String userId) async =>
      updateUserStatus(userId, 'rejected');

  // ✅ جلب جميع المستخدمين في حالة "pending"
  Future<List<UserModel>> fetchPendingUsers() async {
    try {
      final querySnapshot = await _firestore
          .collection('users')
          .where('status', isEqualTo: 'pending')
          .get();

      return querySnapshot.docs
          .map((doc) => UserModel.fromMap(doc.id, doc.data()))
          .toList();
    } catch (e) {
      throw Exception('فشل في جلب المستخدمين في حالة الانتظار: $e');
    }
  }

  Future<void> logout() async {
    try {
      await SavedAccess.clear();
      // إلغاء اشتراكات إشعارات الموبايل (علشان الجهاز مايستلمش إشعارات الحساب ده بعد الخروج)
      unawaited(PushService.instance
          .clearAll()
          .timeout(const Duration(seconds: 10), onTimeout: () {}));
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      // التحقق من نوع المستخدم المسجل حالياً
      bool isKhademLoggedIn = prefs.getBool('isKhademLoggedIn') ?? false;
      bool isMakhdomLoggedIn = prefs.getBool('isMakhdomLoggedIn') ?? false;
      await prefs.remove('isAdminLoggedIn');

      if (isKhademLoggedIn) {
        await prefs.remove('isKhademLoggedIn');
      } else if (isMakhdomLoggedIn) {
        await prefs.remove('isMakhdomLoggedIn');
      }

      // تسجيل الخروج من Firebase إذا كان المستخدم مسجلاً
      final FirebaseAuth auth = FirebaseAuth.instance;
      if (auth.currentUser != null) {
        await auth.signOut();
        await storage.deleteAll();
      }
    } catch (e) {
      print('خطأ أثناء تسجيل الخروج: $e');
    }
  }

  Future<bool> isUserLoggedIn() async {
    try {
      return _auth.currentUser != null;
    } catch (e) {
      throw Exception('خطأ في فحص حالة تسجيل الدخول: $e');
    }
  }

  UserModel? getCurrentUser() {
    final user = _auth.currentUser;
    if (user == null) return null;

    return UserModel(
      id: user.uid,
      name: user.displayName ?? '',
      email: user.email ?? '',
      phone: user.phoneNumber ?? '',
      createdAt: user.metadata.creationTime ?? DateTime.now(),
    );
  }

  Future<Map<String, dynamic>> getCurrentUserFromFirestore(
      String userId) async {
    if (userId.isEmpty) throw Exception('معرّف المستخدم غير صالح.');

    try {
      final doc = await _firestore.collection('users').doc(userId).get();

      if (doc.exists && doc.data() != null) {
        return doc.data()!;
      }

      throw Exception('لم يتم العثور على بيانات المستخدم.');
    } catch (e) {
      throw Exception('فشل في جلب بيانات المستخدم: $e');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      throw Exception('فشل إرسال رابط إعادة تعيين كلمة المرور: $e');
    }
  }

  User? get currentUser => _auth.currentUser;
}
