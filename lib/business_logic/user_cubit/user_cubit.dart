import 'dart:async';

import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/data/models/user_model.dart';
import 'package:absence_management/data/repo/user_repo.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UserCubit extends Cubit<UserState> {
  final UserRepo _userRepo;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  StreamSubscription<UserModel?>? _statusSubscription;
  String? _monitoredUid;
  bool _handlingStatus = false;

  StreamSubscription<User?>? _authSubscription;

  UserCubit(
    this._userRepo,
  ) : super(UserInitial()) {
    _watchForcedSignOut();
  }

  /// لو Firebase قفل جلسة الخادم لوحده (الأدمن أوقف الحساب أو حذفه من السيرفر)
  /// والتطبيق لسه فاكره مسجّل دخول: نطلّعه برسالة.
  /// تسجيل الخروج العادي بيمسح علامة الدخول قبل signOut، فمش بيدخل هنا.
  void _watchForcedSignOut() {
    _authSubscription = _auth.authStateChanges().listen((user) async {
      if (user != null || _handlingStatus) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('isKhademLoggedIn') != true) return;
      } catch (_) {
        return;
      }
      _handlingStatus = true;
      await _stopMonitoring();
      await _userRepo.logout();
      emit(UserSessionEnded());
    });
  }

  // ✅ جلب جميع المستخدمين
  Future<void> fetchUsers() async {
    try {
      emit(UserLoading());
      final users = await _userRepo.fetchUsers();
      emit(UserLoaded(users));
    } catch (e) {
      emit(UserError('خطأ أثناء جلب المستخدمين: ${e.toString()}'));
    }
  }

  // ✅ حذف مستخدم
  Future<void> deleteUser(String id) async {
    try {
      emit(UserLoading());
      await _userRepo.deleteUser(id);
      emit(UserSuccess('تم حذف المستخدم بنجاح'));
      await fetchUsers(); // تحديث القائمة بعد الحذف
    } catch (e) {
      emit(UserError('خطأ أثناء حذف المستخدم: ${e.toString()}'));
    }
  }

  // ✅ تسجيل مستخدم جديد
  Future<void> register(
      String email, String password, String name, String phone) async {
    try {
      emit(UserLoading());
      await _userRepo.register(email, password, name, phone);
      emit(UserSuccess('تم التسجيل بنجاح! في انتظار موافقة المدير.'));
    } catch (e) {
      emit(UserError('فشل التسجيل: $e'));
    }
  }

  // ✅ تسجيل الدخول
  Future<void> login(String email, String password) async {
    try {
      emit(UserLoading());
      final user = await _userRepo.login(
        email,
        password,
      );
      emit(UserLoggedIn(user));
    } catch (e) {
      emit(UserLoginFailed('فشل تسجيل الدخول: $e'));
    }
  }

  Future<void> resetFirebaseSession() async {
    await _auth.signOut();
    // انتظر قليلاً للتأكد من تطبيق التغييرات
    await Future.delayed(Duration(seconds: 1));
    emit(UserInitial());
  }

  Future<void> updateUserStatus(String userId, String status) async {
    try {
      await _userRepo.updateUserStatus(userId, status);
      emit(UserSuccess(status == 'approved'
          ? 'تمت الموافقة على المستخدم.'
          : 'تم رفض المستخدم.'));
      await loadPendingUsers(); // تحديث المستخدمين المعلقين
    } catch (e) {
      emit(UserError('فشل تحديث حالة المستخدم: $e'));
    }
  }

  Future<void> approveUser(String userId) async =>
      updateUserStatus(userId, 'approved');

  Future<void> rejectUser(String userId) async =>
      updateUserStatus(userId, 'rejected');

  // ✅ تحميل المستخدمين في حالة "pending"
  Future<void> loadPendingUsers() async {
    try {
      emit(UserLoading());
      final users = await _userRepo.fetchPendingUsers();
      emit(UserLoaded(users));
    } catch (e) {
      emit(UserError('فشل تحميل المستخدمين: $e'));
    }
  }

  // ✅ تسجيل الخروج
  Future<void> logoutUser() async {
    try {
      await _stopMonitoring();
      await _userRepo.logout();
      emit(UserLoggedOut());
    } catch (e) {
      emit(UserError('خطأ أثناء تسجيل الخروج: ${e.toString()}'));
    }
  }

  // ✅ جلب المستخدم الحالي
  void loadCurrentUser() {
    final user = _userRepo.getCurrentUser();
    if (user != null) {
      emit(UserLoggedIn(user));
    } else {
      emit(UserInitial());
    }
  }

  // ✅ جلب معلومات مستخدم واحد
  Future<void> loadUser(String userId) async {
    try {
      emit(UserLoading());
      final userData = await _userRepo.getCurrentUserFromFirestore(userId);
      if (userData.isNotEmpty) {
        final user = UserModel.fromMap(userId, userData);
        emit(UserLoaded([user]));
      } else {
        emit(UserError('لم يتم العثور على المستخدم.'));
      }
    } catch (e) {
      emit(UserError('حدث خطأ أثناء تحميل المستخدم: $e'));
    }
  }

  // ✅ التحقق من حالة تسجيل الدخول
  Future<bool> checkUserLoggedIn() async {
    try {
      final isLoggedIn = await _userRepo.isUserLoggedIn();
      if (isLoggedIn) {
        loadCurrentUser(); // تحميل معلومات المستخدم إذا كان مسجلاً
        return true; // ✅ إرجاع true إذا كان المستخدم مسجلاً
      } else {
        emit(UserLoggedOut()); // إذا لم يكن مسجلاً
        return false; // ✅ إرجاع false إذا لم يكن مسجلاً
      }
    } catch (e) {
      emit(UserError('خطأ أثناء التحقق من تسجيل الدخول: $e'));
      return false; // ✅ إرجاع false في حالة حدوث خطأ
    }
  }

// ✅ إعادة تعيين كلمة المرور
  Future<void> resetPassword(String email) async {
    try {
      emit(UserLoading());
      await _userRepo.resetPassword(email);
      emit(UserSuccess(
          'تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك الإلكتروني.'));
    } catch (e) {
      emit(UserError('فشل إعادة تعيين كلمة المرور: $e'));
    }
  }

  UserModel? get user => _userRepo.getCurrentUser();

  Timer? _retryTimer;

  /// متابعة حساب الخادم: لو الأدمن أوقفه أو حذفه، بيطلع من التطبيق برسالة.
  /// آمنة لو اتنادت أكتر من مرة (متابعة واحدة بس لنفس المستخدم).
  /// بتشتغل للخادم بس — مش للأدمن ولا للمخدوم (ملهمش مستند في users).
  Future<void> monitorUserStatus() async {
    final user = _userRepo.currentUser;
    if (user == null) return;
    if (_monitoredUid == user.uid && _statusSubscription != null) return;
    final email = user.email ?? '';
    if (email.toLowerCase().endsWith('@makhdom.com')) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('isKhademLoggedIn') != true) return;
    } catch (_) {
      return;
    }
    // ممكن تكون اتنادت تاني وإحنا مستنيين
    if (_monitoredUid == user.uid && _statusSubscription != null) return;

    _retryTimer?.cancel();
    await _statusSubscription?.cancel();
    _monitoredUid = user.uid;
    _handlingStatus = false;

    _statusSubscription =
        _userRepo.monitorUser(user.uid).listen((userData) async {
      if (_handlingStatus) return;

      // الأدمن أوقف/رفض الحساب: نطلّعه لصفحة الدخول برسالة
      if (userData != null &&
          !userData.isDeleted &&
          userData.status == 'rejected') {
        _handlingStatus = true;
        await _stopMonitoring();
        await _userRepo.logout();
        emit(UserSuspended());
        return;
      }

      // الأدمن حذف الحساب (المستند اتمسح من السيرفر أو isDeleted == true)
      if (userData == null || userData.isDeleted) {
        _handlingStatus = true;
        await _stopMonitoring();
        // حذف حساب الدخول (Authentication). الـ Cloud Function بتحذفه من السيرفر
        // كمان، فلو الحذف هنا فشل (مثلًا محتاج تسجيل دخول حديث) مفيش مشكلة —
        // المهم إن الخادم يطلع من التطبيق في الحالتين.
        try {
          await _userRepo
              .deleteUserAccount()
              .timeout(const Duration(seconds: 8));
        } catch (e) {
          print('تعذر حذف حساب الدخول من الجهاز (هيتحذف من السيرفر): $e');
        }
        await _userRepo.logout();
        emit(UserDeleted());
      }
    }, onError: (Object e) {
      // خطأ مؤقت (نت/صلاحيات): بدل ما المتابعة تقف خالص، نحاول تاني بعد شوية.
      print('monitorUserStatus error: $e');
      _statusSubscription = null;
      _monitoredUid = null;
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 20), monitorUserStatus);
    });
  }

  Future<void> _stopMonitoring() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    await _statusSubscription?.cancel();
    _statusSubscription = null;
    _monitoredUid = null;
  }

  @override
  Future<void> close() async {
    _retryTimer?.cancel();
    await _authSubscription?.cancel();
    await _statusSubscription?.cancel();
    return super.close();
  }
}
