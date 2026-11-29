import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'dart:async';

import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/data/repo/user_repo.dart';
import 'package:absence_management/presentation/screens/update/update_pages.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_home_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_page_after_login.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/presentation/screens/start_page/first_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// أول شاشة بتظهر لما التطبيق يفتح: لوجو + اسم التطبيق + رسالة ترحيب.
///
/// - لو المستخدم مسجّل دخول قبل كده: بتظهر لحظة قصيرة وبعدين يدخل علطول
///   على صفحته (من غير ما صفحة "دخول كخادم / كمخدوم" تبان).
/// - لو مش مسجّل: بتفضل كام ثانية وبعدين تفتح صفحة الدخول.
class LaunchPage extends StatefulWidget {
  const LaunchPage({super.key});

  /// أقل مدة للشاشة لو المستخدم مسجّل دخول.
  static const Duration loggedInDuration = Duration(milliseconds: 600);

  /// مدة الشاشة لو المستخدم مش مسجّل دخول.
  static const Duration guestDuration = Duration(milliseconds: 1500);

  @override
  State<LaunchPage> createState() => _LaunchPageState();
}

class _LaunchPageState extends State<LaunchPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();

  late final Animation<double> _logoScale = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .6, curve: Curves.easeOutBack),
  );
  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .45, curve: Curves.easeOut),
  );
  late final Animation<double> _textFade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.35, 1, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _decide();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour >= 4 && hour < 12) return 'صباح الخير ☀️';
    return 'مساء الخير 🌙';
  }

  /// بيحدد الصفحة اللي هيدخل عليها، مع الحفاظ على أقل مدة للشاشة.
  Future<void> _decide() async {
    final started = DateTime.now();
    Widget target = const FirstPage();
    var loggedIn = false;

    // تنظيف: نسخ قديمة من التطبيق كانت بتحفظ كلمة المرور على الجهاز.
    unawaited(UserRepo().clearSavedCredentials());

    // فحص التحديث بيشتغل في نفس الوقت (أقصى انتظار 2.5 ثانية، ولو مفيش نت بيتعدّى)
    final updateFuture = AppUpdate.check().timeout(
      const Duration(milliseconds: 2500),
      onTimeout: () => const UpdateCheck(UpdateNeed.none, null, 0, ''),
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      final isAdmin = prefs.getBool('isAdminLoggedIn') ?? false;
      final isKhadem = prefs.getBool('isKhademLoggedIn') ?? false;
      final isMakhdom = prefs.getBool('isMakhdomLoggedIn') ?? false;

      if (isAdmin) {
        // true = أدمن متأكد منه، null = مفيش نت (نكمل بالجلسة الموجودة)
        final ok = await UserRepo()
            .restoreAdminSession()
            .timeout(const Duration(seconds: 8), onTimeout: () => null);
        if (ok == false) {
          await prefs.remove('isAdminLoggedIn');
        } else {
          target = const AdminHomePage();
          loggedIn = true;
        }
      } else if (isKhadem) {
        target = const SplashPage();
        loggedIn = true;
      } else if (isMakhdom) {
        target = const MakhdomPageAfterLogin();
        loggedIn = true;
      }
    } catch (_) {
      // أي خطأ غير متوقع: نفتح صفحة الدخول العادية.
      target = const FirstPage();
      loggedIn = false;
    }

    final minimum =
        loggedIn ? LaunchPage.loggedInDuration : LaunchPage.guestDuration;
    final elapsed = DateTime.now().difference(started);
    if (elapsed < minimum) {
      await Future<void>.delayed(minimum - elapsed);
    }
    if (!mounted) return;

    final update = await updateFuture;
    if (!mounted) return;
    final release = update.release;
    if (update.need == UpdateNeed.required && release != null) {
      // نسخة قديمة مابقتش مسموحة: شاشة التحديث بس
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => UpdateRequiredPage(
            release: release, currentVersion: update.currentVersion),
      ));
      return;
    }
    if (update.need == UpdateNeed.optional && release != null) {
      await showOptionalUpdateDialog(context, release);
      if (!mounted) return;
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, __, ___) => target,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppColors.grad([Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF8B5CF0)]),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 3),
              FadeTransition(
                opacity: _logoFade,
                child: ScaleTransition(
                  scale: _logoScale,
                  // اللوجو كامل بنسبته الأصلية (896×578) من غير قص
                  child: Container(
                    width: 250.w,
                    height: 250.w * 578 / 896,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28.r),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(.18),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28.r),
                      child: KeepImageColors(child: Image.asset(
                        'assets/images/logo.jpg',
                        fit: BoxFit.contain,
                      )),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 26.h),
              FadeTransition(
                opacity: _textFade,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .25),
                    end: Offset.zero,
                  ).animate(_textFade),
                  child: Column(
                    children: [
                      Text(
                        'دفتر الخدمة',
                        style: TextStyle(
                          fontSize: 34.sp,
                          color: AppColors.fg(Colors.white),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        _greeting,
                        style: TextStyle(
                          fontSize: 17.sp,
                          color: AppColors.fg(Colors.white),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 32.w),
                        child: Text(
                          'أهلًا بيك في دفتر الخدمة\nتنظيم ومتابعة حضور المخدومين بشكل فعّال',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.sp,
                            height: 1.6,
                            color: AppColors.fg(Colors.white.withOpacity(.9)),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(flex: 3),
              FadeTransition(
                opacity: _textFade,
                child: SizedBox(
                  width: 26.r,
                  height: 26.r,
                  child: const CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                ),
              ),
              SizedBox(height: 30.h),
            ],
          ),
        ),
      ),
    );
  }
}
