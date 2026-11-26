import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/user_model.dart';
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

  Future<void> deleteUserAccount() async {
    await currentUser?.delete();
  }

  Stream<UserModel?> monitorUser(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((snapshot) {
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
        // ✅ حفظ بيانات تسجيل الدخول في flutter_secure_storage
        await storage.write(key: 'email', value: email);
        await storage.write(key: 'password', value: password);
        print("✅ تم حفظ بيانات تسجيل الدخول بنجاح.");

        // ✅ التحقق من نجاح الحفظ
        String? savedEmail = await storage.read(key: 'email');
        String? savedPassword = await storage.read(key: 'password');

        if (savedEmail != null && savedPassword != null) {
          print("✅ تأكيد: تم تخزين البريد الإلكتروني: $savedEmail");
          print("✅ تأكيد: تم تخزين كلمة المرور: $savedPassword");
        } else {
          print("❌ فشل في استرجاع بيانات التسجيل!");
        }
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
        await storage.write(key: 'email', value: email);
        await storage.write(key: 'password', value: password);

        // ✅ تحقق من نجاح الحفظ فورًا بعد التسجيل
        String? testEmail = await storage.read(key: 'email');
        String? testPassword = await storage.read(key: 'password');

        if (testEmail == null || testPassword == null) {
          print("❌ فشل في حفظ بيانات تسجيل الدخول في Secure Storage");
        } else {
          print("✅ تم حفظ البريد: $testEmail");
          print("✅ تم حفظ كلمة المرور: $testPassword");
        }
      }

      // الانتقال إلى الصفحة المناسبة بعد تسجيل الدخول

      // التحقق من وجود رقم المستخدم
      final userId = userCredential.user?.uid;
      if (userId == null) {
        throw 'فشل تسجيل الدخول: لم يتم العثور على معرف المستخدم';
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
        'user-disabled': 'تم تعطيل هذا الحساب',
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
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      // التحقق من نوع المستخدم المسجل حالياً
      bool isKhademLoggedIn = prefs.getBool('isKhademLoggedIn') ?? false;
      bool isMakhdomLoggedIn = prefs.getBool('isMakhdomLoggedIn') ?? false;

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
