import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/screens/page3/class_page.dart';
import 'package:absence_management/presentation/screens/page5/spacific_classes_page.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:absence_management/presentation/screens/page2/home_page.dart';
import 'package:absence_management/presentation/screens/page2/preregistered_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'dart:math';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  // true أثناء ما التطبيق بيتأكد من الكود المحفوظ ويفتح الفصل
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    context.read<UserCubit>().monitorUserStatus();
    // الأدمن يعرف الخادم ده على أنهي نسخة من التطبيق
    AppVersionReporter.report();
    _restoreSavedAccess();
  }

  void _stopRestoring() {
    if (mounted) setState(() => _restoring = false);
  }

  /// لو الخادم دخل فصل قبل كده، افتحه علطول من غير ما يكتب الكود تاني.
  Future<void> _restoreSavedAccess() async {
    try {
      final saved = await SavedAccess.load();
      if (saved == null) {
        _stopRestoring();
        return;
      }

      final repo = ClassRepository();
      Widget? target;
      if (saved.type == SavedAccessType.adminCode) {
        final classes = await repo.fetchClassesByAdminCode(saved.code);
        if (classes.isNotEmpty) {
          target = SpacificClassesPage(adminCode: saved.code);
        }
      } else {
        final classId = await repo.getClassIdByCode(saved.code);
        if (classId != null) {
          target = ClassPage(classId: classId);
        }
      }

      if (!mounted) return;
      final page = target;
      if (page == null) {
        // الكود اتغير أو الفصل اتمسح
        await SavedAccess.clear();
        _stopRestoring();
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => page),
      );
    } catch (_) {
      // مفيش إنترنت مثلًا: نفضل في الشاشة الرئيسية ونحتفظ بالكود المحفوظ
      _stopRestoring();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: AppColors.grad([Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF7552C8)]),
          ),
        ),
        child: BlocListener<UserCubit, UserState>(
          listener: (context, state) {
            if (state is UserLoggedOut) {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
            }
          },
          child: _restoring
              ? const Center(child: CircularProgressIndicator(color: Colors.white))
              : SafeArea(
                  child: Column(
                    children: [
                      // زرار تسجيل الخروج ثابت في أعلى الصفحة
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                        child: Row(
                          children: [
                            const AppearanceButton(),
                            const Spacer(),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                backgroundColor: AppColors.bg(Colors.white.withOpacity(.16)),
                                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                              ),
                              onPressed: () => context.read<UserCubit>().logoutUser(),
                              icon: Icon(Icons.logout_rounded, color: AppColors.fg(Colors.white)),
                              label: Text('تسجيل الخروج', style: TextStyle(color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 18.h),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight - 36.h),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('دفتر الخدمة', style: TextStyle(fontSize: 30.sp, color: AppColors.fg(Colors.white), fontWeight: FontWeight.w800)),
                            SizedBox(height: 8.h),
                            Text(
                              'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 15.sp, color: AppColors.fg(Colors.white.withOpacity(.9)), fontWeight: FontWeight.w500),
                            ),
                            SizedBox(height: 26.h),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(24.r),
                              child: KeepImageColors(child: Image.asset(
                                'assets/images/back.jpg',
                                width: min(constraints.maxWidth, 310.w).toDouble(),
                                height: 205.h,
                                fit: BoxFit.cover,
                              )),
                            ),
                            SizedBox(height: 30.h),
                            _mainAction(
                              context,
                              title: 'تسجيل فصل جديد',
                              subtitle: 'إنشاء فصل وإضافة بياناته لأول مرة',
                              icon: Icons.add_home_work_rounded,
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HomePage())),
                            ),
                            SizedBox(height: 14.h),
                            _mainAction(
                              context,
                              title: 'فصل مسجل مسبقًا',
                              subtitle: 'الدخول إلى فصل أو متابعة جميع الفصول',
                              icon: Icons.meeting_room_rounded,
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PreregisteredPage())),
                            ),
                            SizedBox(height: 18.h),
                          ],
                        ),
                      ),
                    ),
                  ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _mainAction(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AppColors.bg(const Color(0xFF82AD2E)),
        borderRadius: BorderRadius.circular(18.r),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 15.h),
            child: Row(
              children: [
                Container(
                  width: 46.r,
                  height: 46.r,
                  decoration: BoxDecoration(color: AppColors.bg(Colors.white.withOpacity(.18)), borderRadius: BorderRadius.circular(14.r)),
                  child: Icon(icon, color: AppColors.fg(Colors.white), size: 25.sp),
                ),
                SizedBox(width: 13.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 16.sp, fontWeight: FontWeight.w800)),
                      SizedBox(height: 4.h),
                      Text(subtitle, style: TextStyle(color: AppColors.fg(Colors.white.withOpacity(.88)), fontSize: 11.sp)),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded, color: AppColors.fg(Colors.white), size: 17.sp),
              ],
            ),
          ),
        ),
      ),
    );
  }

}
