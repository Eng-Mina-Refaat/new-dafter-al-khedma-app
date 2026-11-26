// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:absence_management/core/saved_access.dart';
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
      backgroundColor: const Color(0xFF7552C8),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('تسجيل مسبق', style: TextStyle(fontSize: 20.sp, color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF7552C8)],
          ),
        ),
        child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.all(20.r),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 40.h),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 460.w),
                  child: Card(
                    elevation: 6,
                    shadowColor: Colors.black26,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24.r)),
                    child: Padding(
                      padding: EdgeInsets.all(22.r),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 155.h,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1ECFA),
                              borderRadius: BorderRadius.circular(18.r),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18.r),
                              child: Image.asset('assets/images/back.jpg', fit: BoxFit.cover),
                            ),
                          ),
                          SizedBox(height: 22.h),
                          Text(
                            'مرحبًا بعودتك',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 23.sp, fontWeight: FontWeight.w800, color: const Color(0xFF302942)),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            'اكتب كود الفصل أو كود أمين الخدمة للدخول إلى البيانات المسجلة مسبقًا.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13.sp, height: 1.6, color: Colors.black54),
                          ),
                          SizedBox(height: 22.h),
                          TextField(
                            controller: classCodeController,
                            obscureText: _isHidden,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            onSubmitted: (_) => showStudents(),
                            decoration: InputDecoration(
                              labelText: 'كود الفصل / كود أمين الخدمة',
                              helperText: 'الكود الذي تم استخدامه عند إنشاء الفصل أو حساب الأمين.',
                              helperMaxLines: 2,
                              filled: true,
                              fillColor: const Color(0xFFF8F7FB),
                              prefixIcon: const Icon(Icons.key_rounded),
                              suffixIcon: IconButton(
                                onPressed: _toggleVisibility,
                                icon: Icon(_isHidden ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                              ),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(15.r)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15.r), borderSide: const BorderSide(color: Color(0xFFE8E3F0))),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15.r), borderSide: const BorderSide(color: Color(0xFF7552C8), width: 1.5)),
                            ),
                          ),
                          SizedBox(height: 22.h),
                          SizedBox(
                            height: 50.h,
                            child: ElevatedButton.icon(
                              onPressed: isLoading ? null : showStudents,
                              icon: isLoading
                                  ? SizedBox(width: 18.r, height: 18.r, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.login_rounded),
                              label: Text(isLoading ? 'جارٍ التحقق...' : 'دخول', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF82AD2E),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15.r)),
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
          ),
        ),
      ),
      ),
    );
  }

}
