// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/presentation/reusable_widget/auth_widgets.dart';
import 'package:absence_management/presentation/screens/page5/spacific_classes_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class PreregisteredPage extends StatefulWidget {
  const PreregisteredPage({super.key});

  @override
  State<PreregisteredPage> createState() => _PreregisteredPageState();
}

class _PreregisteredPageState extends State<PreregisteredPage> {
  final TextEditingController classCodeController = TextEditingController();
  ClassRepository? repository;
  bool isLoading = false;

  @override
  void initState() {
    repository = ClassRepository();
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    classCodeController.clear();
    classCodeController.dispose();
  }

  void showStudents() async {
    if (isLoading) return;
    setState(() => isLoading = true);
    final classCode = classCodeController.text.trim();

    if (classCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('من فضلك ادخل كود الفصل.')),
      );
      setState(() => isLoading = false);
      return;
    }

    try {
      final classes = await repository?.fetchClassesByAdminCode(classCode);

      if (classes != null && classes.isNotEmpty) {
        // إذا كان الكود خاص بأحد الأدمن
        await SavedAccess.save(SavedAccessType.adminCode, classCode);
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => SpacificClassesPage(adminCode: classCode),
          ),
          (route) => false,
        );
      } else {
        // إذا كان كود عادي (لفصل)
        context
            .read<ClassCubit>()
            .checkClassCodeAndNavigate(context, classCode);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ أثناء التحقق: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  bool _isHidden = true;

  void _toggleVisibility() {
    setState(() {
      _isHidden = !_isHidden;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: AppColors.bg(AuthColors.purple),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.fg(Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('تسجيل مسبق',
            style: TextStyle(
                fontSize: 20.sp,
                color: AppColors.fg(Colors.white),
                fontWeight: FontWeight.bold)),
      ),
      body: AuthBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 24.h),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 440.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FadeSlideIn(
                      beginOffset: const Offset(0, -.15),
                      child: Column(children: [
                        const PopInBadge(icon: Icons.vpn_key_rounded, size: 36),
                        SizedBox(height: 14.h),
                        Text(
                          'مرحبًا بعودتك',
                          style: TextStyle(
                            fontSize: 25.sp,
                            fontWeight: FontWeight.w900,
                            color: AppColors.fg(Colors.white),
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          'اكتب كود الفصل أو كود أمين الخدمة للدخول للبيانات المسجلة مسبقًا',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.sp,
                            height: 1.6,
                            color: AppColors.fg(Colors.white.withOpacity(.9)),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ]),
                    ),
                    SizedBox(height: 20.h),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 150),
                      child: AuthCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: 130.h,
                              decoration: BoxDecoration(
                                color: AppColors.bg(const Color(0xFFF1ECFA)),
                                borderRadius: BorderRadius.circular(18.r),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18.r),
                                child: KeepImageColors(child: Image.asset('assets/images/back.jpg',
                                    fit: BoxFit.cover)),
                              ),
                            ),
                            SizedBox(height: 18.h),
                            AuthField(
                              controller: classCodeController,
                              hint: 'كود الفصل / كود أمين الخدمة',
                              icon: Icons.key_rounded,
                              obscureText: _isHidden,
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.ltr,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => showStudents(),
                              suffixIcon: IconButton(
                                onPressed: _toggleVisibility,
                                icon: Icon(
                                  _isHidden
                                      ? Icons.visibility_off_rounded
                                      : Icons.visibility_rounded,
                                  color: AppColors.fg(Colors.grey),
                                ),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Row(children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 14.sp, color: AppColors.fg(Colors.black38)),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: Text(
                                  'الكود اللي اتستخدم وقت إنشاء الفصل أو حساب الأمين.',
                                  style: TextStyle(
                                      fontSize: 11.sp, color: AppColors.fg(Colors.black45)),
                                ),
                              ),
                            ]),
                            SizedBox(height: 18.h),
                            AuthButton(
                              label: isLoading ? 'جارٍ التحقق...' : 'دخول',
                              icon: Icons.login_rounded,
                              loading: isLoading,
                              onPressed: showStudents,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
