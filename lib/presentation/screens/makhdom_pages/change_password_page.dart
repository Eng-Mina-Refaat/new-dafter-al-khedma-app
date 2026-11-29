// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ChangePasswordPageState createState() => ChangePasswordPageState();
}

class ChangePasswordPageState extends State<ChangePasswordPage> {
  final TextEditingController _oldPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> _changePassword() async {
    User? user = _auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('لا يوجد مستخدم مسجل الدخول!')),
      );
      return;
    }

    String oldPassword = _oldPasswordController.text.trim();
    String newPassword = _newPasswordController.text.trim();

    if (oldPassword.isEmpty || newPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('يرجى إدخال جميع الحقول')),
      );
      return;
    }

    try {
      // 1️⃣ إعادة المصادقة
      AuthCredential credential = EmailAuthProvider.credential(
        email: user.email!,
        password: oldPassword,
      );
      await user.reauthenticateWithCredential(credential);

      // 2️⃣ تغيير كلمة المرور بعد إعادة المصادقة
      await user.updatePassword(newPassword);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تغيير كلمة المرور بنجاح!')),
      );

      // 3️⃣ الانتقال إلى الصفحة الرئيسية بعد التغيير
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
          centerTitle: true,
          backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
          title: Text(
            'تغيير كلمة المرور',
            style: TextStyle(
                fontSize: 20.sp,
                color: AppColors.fg(Colors.white),
                fontWeight: FontWeight.bold),
          )),
      body: Card(
        margin: EdgeInsets.all(15.r),
        elevation: 5,
        color: AppColors.bg(Color(0xFF82ad2e)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 50.r, right: 15.0.r, left: 15.0.r),
              child: TextField(
                controller: _oldPasswordController,
                decoration: InputDecoration(
                    labelText: 'كلمة المرور الحالية',
                    fillColor: AppColors.bg(Colors.white),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: AppColors.line(Color(0xFF82ad2e)), width: 2),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.line(Colors.red), width: 2),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.line(Colors.red), width: 2),
                    ),
                    errorStyle: TextStyle(
                      color: AppColors.fg(Colors
                          .white), // لون نص الخطأ أبيض ليظهر على الخلفية الأرجوانية
                      fontWeight: FontWeight.bold,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    filled: true),
                obscureText: true,
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: 30.r, right: 15.0.r, left: 15.0.r),
              child: TextField(
                controller: _newPasswordController,
                decoration: InputDecoration(
                    labelText: 'كلمة المرور الجديدة',
                    fillColor: AppColors.bg(Colors.white),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: AppColors.line(Color(0xFF82ad2e)), width: 2),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.line(Colors.red), width: 2),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.line(Colors.red), width: 2),
                    ),
                    errorStyle: TextStyle(
                      color: AppColors.fg(Colors
                          .white), // لون نص الخطأ أبيض ليظهر على الخلفية الأرجوانية
                      fontWeight: FontWeight.bold,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    filled: true),
                obscureText: true,
              ),
            ),
            SizedBox(height: 30.h),
            SizedBox(
              width: 150.w,
              child: ElevatedButton(
                onPressed: _changePassword,
                child: Text('تغيير'),
              ),
            ),
            SizedBox(height: 30.h),
          ],
        ),
      ),
    );
  }
}
