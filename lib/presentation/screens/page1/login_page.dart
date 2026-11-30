// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/presentation/reusable_widget/auth_widgets.dart';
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
        // انتظار اكتمال عملية تسجيل الدخول (الأدمن بيدخل بنفس الطريقة بحساب Firebase حقيقي)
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
              backgroundColor: AppColors.bg(Colors.red),
            ),
          );
        }
      }
    } else {
      // إظهار رسالة للمستخدم بأن البيانات غير صحيحة
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('يرجى التحقق من البيانات المدخلة'),
          backgroundColor: AppColors.bg(Colors.red),
        ),
      );
    }
  }

  void _loginAsAdmin() {
    if (!mounted) return;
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
      backgroundColor: AppColors.bg(AuthColors.purple),
      body: BlocListener<UserCubit, UserState>(
        listener: _handleUserState,
        child: AuthBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 20.h),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 440.w),
                  child: Form(key: _formKey, child: _buildContent()),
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
      if (userState.user.isAdmin) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تسجيل الدخول كأدمن')));
        _loginAsAdmin();
        return;
      }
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
          backgroundColor: AppColors.bg(Colors.red), // لزيادة وضوح الخطأ
        ),
      );
    }
  }

  Widget _buildContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          beginOffset: const Offset(0, -.15),
          child: Column(children: [
            const PopInBadge(icon: Icons.menu_book_rounded, size: 38),
            SizedBox(height: 14.h),
            Text(
              'دفتر الخدمة',
              style: TextStyle(
                fontSize: 27.sp,
                color: AppColors.fg(Colors.white),
                fontWeight: FontWeight.w900,
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.sp,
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
                _buildHeaderImage(),
                SizedBox(height: 18.h),
                Text(
                  'تسجيل دخول الخادم',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(AuthColors.ink),
                  ),
                ),
                SizedBox(height: 16.h),
                AuthField(
                  controller: _emailController,
                  hint: 'البريد الإلكتروني',
                  icon: Icons.email_rounded,
                  validator: _validateEmail,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                ),
                SizedBox(height: 14.h),
                _buildPasswordField(),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _isLoading ? null : _onForgotPassword,
                    child: Text(
                      'نسيت كلمة المرور؟',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(AuthColors.purple),
                        fontSize: 13.sp,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 4.h),
                AuthButton(
                  label: 'تسجيل الدخول',
                  icon: Icons.login_rounded,
                  loading: _isLoading,
                  onPressed: _submitForm,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 16.h),
        FadeSlideIn(
          delay: const Duration(milliseconds: 300),
          child: AuthButton(
            label: 'تسجيل مستخدم جديد',
            icon: Icons.person_add_alt_1_rounded,
            outlined: true,
            onPressed: _isLoading ? null : _navigateToRegisterPage,
          ),
        ),
        SizedBox(height: 26.h),
        FadeSlideIn(
          delay: const Duration(milliseconds: 420),
          child: _buildFooter(context),
        ),
        SizedBox(height: 10.h),
        const AppVersionLabel(),
      ],
    );
  }

  void _onForgotPassword() {
    final email = _emailController.text.trim();
    if (email.isNotEmpty) {
      resetUserPassword(context, email);
    } else {
      _showMessageDialog(context, 'تحذير', 'يرجى إدخال البريد الإلكتروني');
    }
  }

  Widget _buildPasswordField() {
    return AuthField(
      controller: _passwordController,
      hint: 'كلمة المرور',
      icon: Icons.lock_rounded,
      validator: _validatePassword,
      keyboardType: TextInputType.visiblePassword,
      obscureText: !_isPasswordVisible,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) {
        if (!_isLoading) _submitForm();
      },
      suffixIcon: IconButton(
        icon: Icon(
          _isPasswordVisible
              ? Icons.visibility_rounded
              : Icons.visibility_off_rounded,
          color: AppColors.fg(Colors.grey),
        ),
        onPressed: () {
          if (mounted) {
            setState(() => _isPasswordVisible = !_isPasswordVisible);
          }
        },
      ),
    );
  }

  Widget _buildHeaderImage() {
    return Container(
      height: 130.h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18.r),
        color: AppColors.bg(const Color(0xFFF1ECFA)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.r),
        child: KeepImageColors(child: Image.asset(
          'assets/images/back.jpg',
          fit: BoxFit.cover,
          width: double.infinity,
        )),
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
            color: AppColors.fg(Colors.white),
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
        color: AppColors.fg(Colors.white),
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
