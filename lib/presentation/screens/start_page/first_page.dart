import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_login_page.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class FirstPage extends StatefulWidget {
  const FirstPage({super.key});

  @override
  State<FirstPage> createState() => _FirstPageState();
}

class _FirstPageState extends State<FirstPage> {
  // فحص "مسجّل دخول قبل كده؟" بقى في LaunchPage (شاشة البداية)،
  // فالصفحة دي بتظهر بس للي مش مسجّل دخول.

  // فتح شاشة الدخول مع إمكانية الرجوع للخلف
  void _openLogin(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppColors.grad([Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF8B5CF0)]),
          ),
        ),
        child: SafeArea(
          child: Stack(children: [
          // رقم نسخة التطبيق تحت
          const Positioned(
            left: 0,
            right: 0,
            bottom: 4,
            child: IgnorePointer(child: AppVersionLabel()),
          ),
          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 20.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // الصورة
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24.r),
                    child: KeepImageColors(child: Image.asset(
                      'assets/images/back.jpg',
                      width: double.infinity,
                      fit: BoxFit.cover,
                    )),
                  ),
                  SizedBox(height: 28.h),
                  // عنوان التطبيق
                  Text(
                    'دفتر الخدمة',
                    style: TextStyle(
                      fontSize: 34.sp,
                      color: AppColors.fg(Colors.white),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16.sp,
                      color: AppColors.fg(Colors.white.withOpacity(0.92)),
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
          // زرار المظهر (الوضع الليلي وحجم الخط)
          const PositionedDirectional(
            top: 4,
            start: 4,
            child: AppearanceButton(),
          ),
          ]),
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
                backgroundColor: AppColors.bg(const Color(0xFF82ad2e)),
                foregroundColor: AppColors.fg(Colors.white),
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
                foregroundColor: AppColors.fg(Colors.white),
                side: BorderSide(color: AppColors.line(Colors.white), width: 2),
                padding: padding,
                shape: shape,
                textStyle: textStyle,
              ),
            ),
    );
  }
}
