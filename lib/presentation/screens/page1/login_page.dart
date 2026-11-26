// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_home_page.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/presentation/screens/page1/register_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class LoginPage extends StatefulWidget {
  final RegisterSuccessMessage? registerSuccessMessage;
  const LoginPage({super.key, this.registerSuccessMessage});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _navigationInitialized = false;

  // استخراج الألوان كمتغيرات ثابتة على مستوى التطبيق
  static const Color primaryColor = Color.fromARGB(255, 169, 127, 251);
  static const Color buttonColor = Color(0xFF82ad2e);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    context.read<UserCubit>().resetFirebaseSession();
    // تأجيل فحص حالة تسجيل الدخول حتى يتم بناء الواجهة
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showRegisterSuccessMessage();
      if (mounted && !_navigationInitialized) {
        _navigationInitialized = true;
        _checkLoginStatus();
      }
    });
  }

  void _showRegisterSuccessMessage() {
    if (widget.registerSuccessMessage != null) {
      // تأخير قليل لضمان بناء الشاشة بالكامل
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          showDialog(
            context: context,
            builder: (BuildContext context) {
              return AlertDialog(
                title: const Text('تسجيل الدخول بنجاح'),
                content: Text(widget.registerSuccessMessage!.message),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('تم'),
                  ),
                ],
              );
            },
          );
        }
      });
    }
  }

  Future<void> _checkLoginStatus() async {
    if (!mounted) return;
    // التحقق من حالة تسجيل الدخول
    final isLoggedIn = await context.read<UserCubit>().checkUserLoggedIn();

    if (isLoggedIn) {
      final user = context.read<UserCubit>().user; // احصل على المستخدم من Cubit
      if (user == null) return;

      if (user.status == 'approved') {
        _navigateToHomePage();
      } else if (user.status == 'pending') {
        // _showPendingApprovalDialog();
        context.read<UserCubit>().logoutUser();
      }
    }
  }

  String? _validateEmail(String? value) {
    final RegExp emailRegex =
        RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    if (value == null || value.isEmpty) return 'البريد الإلكتروني مطلوب';
    if (!emailRegex.hasMatch(value)) return 'البريد الإلكتروني غير صحيح';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'كلمة المرور مطلوبة';
    if (value.length < 8) return 'يجب أن تكون كلمة المرور 8 أحرف على الأقل';
    if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'[0-9]').hasMatch(value)) {
      return 'يجب أن تحتوي كلمة المرور على أرقام وحروف';
    }
    return null;
  }

// تعديل دالة _submitForm() كالتالي
  void _submitForm() async {
    if (_formKey.currentState?.validate() ?? false) {
      setState(() => _isLoading = true);

      try {
        if (_isAdminUser()) {
          _loginAsAdmin();
          return;
        }

        // انتظار اكتمال عملية تسجيل الدخول
        await context.read<UserCubit>().login(
              _emailController.text,
              _passwordController.text,
            );

        // لا تنتقل إلى الصفحة الرئيسية هنا - اترك ذلك لمستمع BlocListener
      } catch (e) {
        setState(() => _isLoading = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('حدث خطأ غير متوقع: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } else {
      // إظهار رسالة للمستخدم بأن البيانات غير صحيحة
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى التحقق من البيانات المدخلة'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  bool _isAdminUser() {
    return _emailController.text == 'minarefaat.engineer10@gmail.com' &&
        _passwordController.text == 'Minarefaat123456@';
  }

  void _loginAsAdmin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AdminHomePage()),
    );
  }

  void _navigateToHomePage() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isKhademLoggedIn', true);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const SplashPage()),
    );
  }

  void _navigateToRegisterPage() {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const RegisterPage()),
    );
  }

  void resetUserPassword(BuildContext context, String email) {
    context.read<UserCubit>().resetPassword(email).then((_) {
      final state = context.read<UserCubit>().state;
      if (state is UserSuccess) {
        _showMessageDialog(context, 'تم بنجاح', state.message);
      } else if (state is UserError) {
        _showMessageDialog(context, 'خطأ', state.errorMessage);
      }
    });
  }

  void _showMessageDialog(BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('موافق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: primaryColor,
      body: BlocListener<UserCubit, UserState>(
        listener: _handleUserState,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: 690.h),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14.0.r),
                  child: _buildContent(690.h),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _handleUserState(BuildContext context, UserState userState) {
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (userState is UserLoggedIn) {
      if (userState.user.status == 'approved') {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تسجيل الدخول بنجاح!')));
        _navigateToHomePage();
      } else if (userState.user.status == 'pending') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('في انتظار موافقة المسؤول.'),
            duration: Duration(seconds: 3),
          ),
        );
        context.read<UserCubit>().logoutUser();
      }
    } else if (userState is UserLoginFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userState.error),
          backgroundColor: Colors.red, // لزيادة وضوح الخطأ
        ),
      );
    }
  }

  Widget _buildContent(double size) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(height: 20.h),
        Text(
          'دفتر الخدمة',
          style: TextStyle(
            fontSize: 24.sp,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 20.h),
        _buildHeaderImage(200.h),
        SizedBox(height: 20.h),
        Text(
          'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
          style: TextStyle(
            fontSize: 17.sp,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 25.h),
        CustomTextField(
          controller: _emailController,
          hintText: 'أدخل البريد الإلكتروني',
          validator: _validateEmail,
          keyboardType: TextInputType.emailAddress,
        ),
        SizedBox(height: 20.h),
        _buildPasswordField(),
        Row(
          children: [
            TextButton(
                onPressed: () {
                  final email = _emailController.text.trim();
                  if (email.isNotEmpty) {
                    resetUserPassword(context, email);
                  } else {
                    _showMessageDialog(
                        context, 'تحذير', 'يرجى إدخال البريد الإلكتروني');
                  }
                },
                child: Text(
                  'نسيت كلمة المرور؟',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontSize: 15.sp),
                )),
          ],
        ),
        SizedBox(height: 20.h),
        _isLoading
            ? const CircularProgressIndicator(color: buttonColor)
            : CustomButton(
                label: 'تسجيل الدخول',
                onPressed: _submitForm,
                width: 160.w,
              ),
        SizedBox(height: 20.h),
        CustomButton(
          label: 'تسجيل مستخدم جديد',
          onPressed: _isLoading ? null : _navigateToRegisterPage,
          width: 200.w,
        ),
        SizedBox(height: 30.h),
        _buildFooter(context),
      ],
    );
  }

  Widget _buildPasswordField() {
    return CustomTextField(
      controller: _passwordController,
      hintText: 'أدخل كلمة المرور',
      validator: _validatePassword,
      keyboardType: TextInputType.visiblePassword,
      obscureText: !_isPasswordVisible,
      suffixIcon: IconButton(
        icon: Icon(
          _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
          color: Colors.grey,
        ),
        onPressed: () {
          if (mounted) {
            setState(() {
              _isPasswordVisible = !_isPasswordVisible;
            });
          }
        },
      ),
    );
  }

  Widget _buildHeaderImage(double size) {
    return Container(
      width: 280.w,
      height: 200.h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          'assets/images/back.jpg',
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Column(
      children: [
        Text(
          "صنع بواسطة مينا رفعت سمير",
          style: TextStyle(
            fontSize: 13.sp,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildSocialIcon(
              context: context,
              icon: Icons.facebook,
              url: 'https://www.facebook.com/share/16AvWKic2k/',
              urlType: 'web',
            ),
            const SizedBox(width: 16),
            _buildSocialIcon(
              context: context,
              icon: Icons.email,
              url: 'minarefaat759@gmail.com',
              urlType: 'email',
            ),
            const SizedBox(width: 16),
            _buildSocialIcon(
              context: context,
              icon: Icons.phone,
              url: '+201147533763',
              urlType: 'phone',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSocialIcon({
    required BuildContext context,
    required IconData icon,
    required String url,
    required String urlType,
  }) {
    return GestureDetector(
      onTap: () => _launchURL(context, url, urlType),
      child: Icon(
        icon,
        color: Colors.white,
        size: 25.sp,
      ),
    );
  }

  Future<void> _launchURL(
      BuildContext context, String url, String urlType) async {
    if (!mounted) return;

    Uri? uri;

    switch (urlType) {
      case 'web':
        uri = Uri.parse(url);
        break;
      case 'email':
        uri = Uri.parse('mailto:$url');
        break;
      case 'phone':
        uri = Uri.parse('tel:$url');
        break;
    }

    try {
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر فتح الرابط')),
          );
        }
      }
    } catch (e) {
      debugPrint('URL launch error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: ${e.toString()}')),
        );
      }
    }
  }
}

// ملف custom_text_fields.dart
class CustomTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final String? Function(String?) validator;
  final TextInputType keyboardType;
  final bool obscureText;
  final Widget? suffixIcon;

  const CustomTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.validator,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscureText,
      textDirection: TextDirection.rtl,
      style: const TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.bold,
      ),
      decoration: InputDecoration(
        fillColor: Colors.white,
        filled: true,
        hintText: hintText,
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
          borderSide: const BorderSide(color: Color(0xFF82ad2e), width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 2),
        ),
        errorStyle: const TextStyle(
          color: Colors.white, // لون نص الخطأ أبيض ليظهر على الخلفية الأرجوانية
          fontWeight: FontWeight.bold,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        suffixIcon: suffixIcon,
      ),
    );
  }
}

// ملف custom_buttons.dart
class CustomButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final double width;

  const CustomButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.width,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF82ad2e),
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          padding: const EdgeInsets.symmetric(vertical: 12),
          elevation: 3,
          disabledBackgroundColor: const Color.fromARGB(202, 131, 173, 46),
        ),
        child: Text(label),
      ),
    );
  }
}
