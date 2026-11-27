import 'package:absence_management/data/repo/user_repo.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_home_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_login_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_page_after_login.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirstPage extends StatefulWidget {
  const FirstPage({super.key});

  @override
  State<FirstPage> createState() => _FirstPageState();
}

class _FirstPageState extends State<FirstPage> {
  static const String isKhademLoggedInKey = 'isKhademLoggedIn';
  static const String isMakhdomLoggedInKey = 'isMakhdomLoggedIn';
  static const String isAdminLoggedInKey = 'isAdminLoggedIn';
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _initializePreferences();
  }

  // تحميل SharedPreferences والتحقق من تسجيل الدخول
  Future<void> _initializePreferences() async {
    _prefs = await SharedPreferences.getInstance();
    checkLoginStatus();
  }

  // التحقق من حالة تسجيل الدخول
  void checkLoginStatus() {
    if (_prefs == null) return;

    bool isKhademLoggedIn = _prefs!.getBool(isKhademLoggedInKey) ?? false;
    bool isMakhdomLoggedIn = _prefs!.getBool(isMakhdomLoggedInKey) ?? false;
    bool isAdminLoggedIn = _prefs!.getBool(isAdminLoggedInKey) ?? false;

    if (isAdminLoggedIn) {
      _restoreAdmin();
    } else if (isKhademLoggedIn) {
      _navigateToPage(const SplashPage());
    } else if (isMakhdomLoggedIn) {
      _navigateToPage(const MakhdomPageAfterLogin());
    }
  }

  /// الأدمن يفضل مسجّل دخول بعد قفل التطبيق وفتحه تاني.
  Future<void> _restoreAdmin() async {
    final isAdmin = await UserRepo().restoreAdminSession();
    if (!mounted) return;
    if (isAdmin == false) {
      // الجلسة انتهت أو الحساب اتعطّل: نرجع لشاشة الدخول العادية.
      await _prefs?.remove(isAdminLoggedInKey);
      return;
    }
    // true = أدمن متأكد منه، null = مفيش نت (نكمل بالجلسة الموجودة)
    _navigateToPage(const AdminHomePage());
  }

  // دالة للتنقل بين الصفحات بدون العودة للخلف
  void _navigateToPage(Widget page) {
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => page),
      );
    }
  }

  // فتح شاشة الدخول مع إمكانية الرجوع للخلف
  void _openLogin(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF8B5CF0)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 20.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // الصورة
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24.r),
                    child: Image.asset(
                      'assets/images/back.jpg',
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  SizedBox(height: 28.h),
                  // عنوان التطبيق
                  Text(
                    'دفتر الخدمة',
                    style: TextStyle(
                      fontSize: 34.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16.sp,
                      color: Colors.white.withOpacity(0.92),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: 36.h),
                  _buildLoginButton(
                    title: 'دخول كخادم',
                    icon: Icons.admin_panel_settings_rounded,
                    filled: true,
                    page: const LoginPage(),
                  ),
                  SizedBox(height: 14.h),
                  _buildLoginButton(
                    title: 'دخول كمخدوم',
                    icon: Icons.person_rounded,
                    filled: false,
                    page: const MakhdomLoginPage(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // زر الدخول
  Widget _buildLoginButton({
    required String title,
    required IconData icon,
    required bool filled,
    required Widget page,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16.r),
    );
    final textStyle = TextStyle(
      fontSize: 18.sp,
      fontWeight: FontWeight.bold,
    );
    final padding = EdgeInsets.symmetric(vertical: 14.h);

    return SizedBox(
      width: double.infinity,
      child: filled
          ? ElevatedButton.icon(
              onPressed: () => _openLogin(page),
              icon: Icon(icon, size: 24.sp),
              label: Text(title),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF82ad2e),
                foregroundColor: Colors.white,
                padding: padding,
                shape: shape,
                textStyle: textStyle,
              ),
            )
          : OutlinedButton.icon(
              onPressed: () => _openLogin(page),
              icon: Icon(icon, size: 24.sp),
              label: Text(title),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white, width: 2),
                padding: padding,
                shape: shape,
                textStyle: textStyle,
              ),
            ),
    );
  }
}
