import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/presentation/reusable_widget/auth_widgets.dart';
import 'package:absence_management/presentation/reusable_widget/notification_bell.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/competitions_for_makhdom_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_home.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/honor_board_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/points_history_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_login_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class MakhdomPageAfterLogin extends StatefulWidget {
  const MakhdomPageAfterLogin({super.key});

  @override
  State<MakhdomPageAfterLogin> createState() => _MakhdomPageAfterLoginState();
}

class _MakhdomPageAfterLoginState extends State<MakhdomPageAfterLogin> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late final StudentRepository _repo;
  StudentModel? _userData;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repo = StudentRepository();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _errorMessage = null;
    try {
      final userId = _auth.currentUser?.uid;
      if (userId != null) {
        _userData = await _repo.getMakhdomData(userId);
        if (_userData == null) {
          _errorMessage = 'لم يتم العثور على بيانات المستخدم';
        } else if (await _repo.isMakhdomBlocked(userId)) {
          // الأدمن أوقف الحساب ده بعد ما كان مسجل دخول.
          await _auth.signOut();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تم إيقاف هذا الحساب. تواصل مع خادم الفصل.')));
          }
          _logoutUser();
          return;
        } else {
          // تحديث "آخر نشاط" من غير ما نعدّه تسجيل دخول جديد.
          await _repo.recordMakhdomLogin(_userData!, countAsLogin: false);
          // الأدمن يعرف المخدوم ده على أنهي نسخة من التطبيق
          AppVersionReporter.report();
        }
      } else {
        _errorMessage = 'المستخدم غير مسجل دخول';
        _logoutUser();
      }
    } catch (e) {
      _errorMessage = 'حدث خطأ أثناء جلب البيانات: ${e.toString()}';
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToMakhdomHome() {
    if (_userData != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MakhdomHome(userData: _userData!),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('بيانات المستخدم غير متوفرة')),
      );
    }
  }

  void _navigateToMakhdomCompetitionsPage() {
    if (_userData != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CompetitionsForMakhdomPage(
            studentModel: _userData!,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد صف مرتبط بهذا المستخدم')),
      );
    }
  }

  void _openWithStudent(Widget Function(StudentModel student) builder) {
    final data = _userData;
    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('بيانات المستخدم غير متوفرة')),
      );
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => builder(data)));
  }

  void _logoutUser() {
    context.read<UserCubit>().logoutUser();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MakhdomLoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.bg(Color(0xFFF6F5FA)),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF7552C8))),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24.r),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, color: AppColors.fg(Colors.red), size: 42),
                SizedBox(height: 12.h),
                Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.black87), fontSize: 15.sp)),
                SizedBox(height: 18.h),
                ElevatedButton.icon(onPressed: _loadUserData, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة المحاولة')),
                TextButton(onPressed: _logoutUser, child: const Text('تسجيل الخروج')),
              ],
            ),
          ),
        ),
      );
    }

    final name = (_userData?.name ?? '').trim();
    final initial = name.isEmpty ? '?' : String.fromCharCode(name.runes.first);

    // مفيش AppBar هنا: الصفحة دي هي الرئيسية للمخدوم فمفيش سهم رجوع.
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      body: RefreshIndicator(
        color: const Color(0xFF7552C8),
        onRefresh: _loadUserData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            _header(name, initial),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 480.w),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18.w, 22.h, 18.w, 28.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 100),
                        child: Text('الخدمات',
                            style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w900,
                                color: AppColors.fg(const Color(0xFF302942)))),
                      ),
                      SizedBox(height: 10.h),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 180),
                        child: _actionCard(
                          title: 'تفاصيل المخدوم',
                          subtitle: 'بياناتك ونقاطك والكروت اللي حصلت عليها',
                          icon: Icons.badge_rounded,
                          color: const Color(0xFF7552C8),
                          onTap: _navigateToMakhdomHome,
                        ),
                      ),
                      SizedBox(height: 12.h),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 260),
                        child: _actionCard(
                          title: 'المسابقات',
                          subtitle: 'المسابقات المتاحة لفصلك وحلّها',
                          icon: Icons.emoji_events_rounded,
                          color: const Color(0xFFDE8B32),
                          onTap: _navigateToMakhdomCompetitionsPage,
                        ),
                      ),
                      SizedBox(height: 12.h),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 300),
                        child: _actionCard(
                          title: 'لوحة الشرف',
                          subtitle: 'أعلى 5 في الفصل الشهر ده وشاراتك',
                          icon: Icons.military_tech_rounded,
                          color: const Color(0xFFD4A017),
                          onTap: () => _openWithStudent(
                              (s) => HonorBoardPage(student: s)),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 340),
                        child: _actionCard(
                          title: 'نقاطي',
                          subtitle: 'نقاطك شهر بشهر وكل الكروت اللي أخدتها',
                          icon: Icons.insights_rounded,
                          color: const Color(0xFF3D7BD9),
                          onTap: () => _openWithStudent(
                              (s) => PointsHistoryPage(student: s)),
                        ),
                      ),
                      SizedBox(height: 22.h),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 340),
                        child: OutlinedButton.icon(
                          onPressed: _logoutUser,
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('تسجيل الخروج'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.fg(const Color(0xFFC94B55)),
                            side: BorderSide(color: AppColors.line(Color(0xFFE9B7BC))),
                            minimumSize: Size.fromHeight(48.h),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15.r)),
                            textStyle: TextStyle(
                                fontSize: 14.sp, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String name, String initial) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.grad([Color(0xFF6A47BD), Color(0xFF9679D5)]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34.r)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7552C8).withOpacity(.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18.w, 8.h, 18.w, 26.h),
          child: Column(children: [
            Row(children: [
              const AppearanceButton(),
              Expanded(
                child: Text('حساب المخدوم',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.fg(Colors.white),
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w800)),
              ),
              // زرار الخروج العلوي اتشال (فيه زرار تسجيل الخروج تحت في الصفحة).
              // مكانه جرس الإشعارات.
              if (_userData != null)
                NotificationBell(
                  audiences: [
                    NotificationAudience.student(_userData!.id),
                    NotificationAudience.classStudents(_userData!.classId),
                  ],
                  color: Colors.white,
                )
              else
                SizedBox(width: 48.r),
            ]),
            SizedBox(height: 8.h),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 800),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                padding: EdgeInsets.all(4.r),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.bg(Colors.white.withOpacity(.25)),
                ),
                child: CircleAvatar(
                  radius: 38.r,
                  backgroundColor: AppColors.bg(Colors.white),
                  child: Text(
                    initial,
                    style: TextStyle(
                        fontSize: 32.sp,
                        fontWeight: FontWeight.w900,
                        color: AppColors.fg(const Color(0xFF7552C8))),
                  ),
                ),
              ),
            ),
            SizedBox(height: 12.h),
            FadeSlideIn(
              delay: const Duration(milliseconds: 120),
              child: Text('أهلاً $name',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppColors.fg(Colors.white),
                      fontSize: 21.sp,
                      fontWeight: FontWeight.w900)),
            ),
            SizedBox(height: 4.h),
            Text('من هنا تتابع بياناتك ونقاطك ومسابقات الفصل',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.fg(Colors.white.withOpacity(.85)), fontSize: 12.sp)),
            SizedBox(height: 16.h),
            FadeSlideIn(
              delay: const Duration(milliseconds: 220),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _headerChip(Icons.stars_rounded, 'النقاط',
                      '${_userData?.points ?? 0}'),
                  SizedBox(width: 10.w),
                  _headerChip(Icons.tag_rounded, 'الكود',
                      (_userData?.code ?? '').isEmpty ? '-' : _userData!.code),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _headerChip(IconData icon, String label, String value) => Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white.withOpacity(.16)),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: AppColors.line(Colors.white.withOpacity(.22))),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 18.sp),
          SizedBox(width: 6.w),
          Text('$label: ',
              style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
          Text(value,
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w900)),
        ]),
      );

  Widget _actionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) =>
      Container(
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.04),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20.r),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
              child: Row(children: [
                Container(
                  width: 52.r,
                  height: 52.r,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: AppColors.grad([color.withOpacity(.95), color.withOpacity(.70)]),
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                  child: Icon(icon, color: AppColors.fg(Colors.white), size: 27.sp),
                ),
                SizedBox(width: 13.w),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: TextStyle(
                                fontSize: 15.5.sp,
                                fontWeight: FontWeight.w900,
                                color: AppColors.fg(const Color(0xFF302942)))),
                        SizedBox(height: 3.h),
                        Text(subtitle,
                            style: TextStyle(
                                fontSize: 11.5.sp, color: AppColors.fg(Colors.black54))),
                      ]),
                ),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 16.sp, color: AppColors.fg(color)),
              ]),
            ),
          ),
        ),
      );
}
