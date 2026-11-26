import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/competitions_for_makhdom_page.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_home.dart';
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
          _repo.recordMakhdomLogin(_userData!, countAsLogin: false);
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
      return const Scaffold(
        backgroundColor: Color(0xFFF6F5FA),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF7552C8))),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF6F5FA),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24.r),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.red, size: 42),
                SizedBox(height: 12.h),
                Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15.sp)),
                SizedBox(height: 18.h),
                ElevatedButton.icon(onPressed: _loadUserData, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة المحاولة')),
                TextButton(onPressed: _logoutUser, child: const Text('تسجيل الخروج')),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF7552C8),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text('حساب المخدوم'),
        actions: [
          IconButton(tooltip: 'تسجيل الخروج', onPressed: _logoutUser, icon: const Icon(Icons.logout_rounded)),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.all(20.r),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 40.h),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 480.w),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(22.r),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFF7552C8), Color(0xFF9679D5)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                          borderRadius: BorderRadius.circular(24.r),
                        ),
                        child: Column(children: [
                          CircleAvatar(radius: 35.r, backgroundColor: Colors.white.withOpacity(.18), child: const Icon(Icons.person_rounded, color: Colors.white, size: 38)),
                          SizedBox(height: 12.h),
                          Text('أهلاً ${_userData?.name ?? ''}', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 21.sp, fontWeight: FontWeight.w800)),
                          SizedBox(height: 6.h),
                          Text('من هنا تقدر تتابع بياناتك ونقاطك ومسابقات الفصل.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12.sp, height: 1.5)),
                        ]),
                      ),
                      SizedBox(height: 22.h),
                      _actionCard(
                        title: 'تفاصيل المخدوم',
                        subtitle: 'عرض بياناتك ونقاطك والكروت اللي حصلت عليها',
                        icon: Icons.badge_outlined,
                        onTap: _navigateToMakhdomHome,
                      ),
                      SizedBox(height: 12.h),
                      _actionCard(
                        title: 'المسابقات',
                        subtitle: 'عرض المسابقات المتاحة للفصل',
                        icon: Icons.emoji_events_outlined,
                        onTap: _navigateToMakhdomCompetitionsPage,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) => Card(
    color: Colors.white,
    elevation: 1,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17.r)),
    child: ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 9.h),
      leading: Container(
        width: 46.r,
        height: 46.r,
        decoration: BoxDecoration(color: const Color(0xFFEDE7FA), borderRadius: BorderRadius.circular(14.r)),
        child: Icon(icon, color: const Color(0xFF7552C8), size: 24.sp),
      ),
      title: Text(title, style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: const Color(0xFF302942))),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 11.sp, color: Colors.black54)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFF7552C8)),
    ),
  );

}
