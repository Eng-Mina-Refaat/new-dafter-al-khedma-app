import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/presentation/reusable_widget/auth_widgets.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isPasswordVisible = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submitForm() {
    if (_formKey.currentState!.validate()) {
      context.read<UserCubit>().register(
            _emailController.text,
            _passwordController.text,
            _nameController.text,
            _phoneController.text,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(AuthColors.purple),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text(
          'تسجيل مستخدم جديد',
          style: TextStyle(color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: BlocListener<UserCubit, UserState>(
        listener: (context, state) {
          if (state is UserLoading) {
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => const Center(child: CircularProgressIndicator()),
            );
          } else if (state is UserError) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                  content: Text(state.errorMessage),
                  backgroundColor: AppColors.bg(Colors.red)),
            );
          } else if (state is UserSuccess) {
            Navigator.pop(context); // إغلاق مؤشر التحميل

            // إنشاء رسالة Snackbar لنقلها إلى صفحة تسجيل الدخول
            final RegisterSuccessMessage successMessage =
                RegisterSuccessMessage(
              message:
                  'تم تسجيل البيانات بنجاح. حسابك قيد المراجعة وفي انتظار موافقة المسؤول',
              backgroundColor: AppColors.bg(Colors.green),
            );

            // الانتقال إلى صفحة تسجيل الدخول مع إرسال بيانات Snackbar
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(
                builder: (context) => LoginPage(
                  registerSuccessMessage: successMessage,
                ),
              ),
              (route) => false,
            );
          }
        },
        child: AuthBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 24.h),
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

  Widget _buildContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          beginOffset: const Offset(0, -.15),
          child: _buildRegistrationHeader(),
        ),
        SizedBox(height: 20.h),
        FadeSlideIn(
          delay: const Duration(milliseconds: 150),
          child: AuthCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FadeSlideIn(
                  delay: const Duration(milliseconds: 220),
                  child: AuthField(
                    keyboardType: TextInputType.name,
                    controller: _nameController,
                    hint: 'الاسم',
                    validator: _validateName,
                    icon: Icons.person_rounded,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                SizedBox(height: 14.h),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 290),
                  child: AuthField(
                    keyboardType: TextInputType.phone,
                    controller: _phoneController,
                    hint: 'رقم الهاتف',
                    maxLength: 11,
                    validator: _validatePhoneNumber,
                    icon: Icons.phone_rounded,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                SizedBox(height: 14.h),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 360),
                  child: AuthField(
                    keyboardType: TextInputType.emailAddress,
                    controller: _emailController,
                    hint: 'البريد الإلكتروني',
                    validator: _validateEmail,
                    icon: Icons.email_rounded,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                SizedBox(height: 14.h),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 430),
                  child: _buildPasswordField(),
                ),
                SizedBox(height: 8.h),
                Text(
                  'كلمة المرور 8 أحرف على الأقل وتحتوي على حروف وأرقام.',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45)),
                ),
                SizedBox(height: 20.h),
                AuthButton(
                  label: 'تسجيل',
                  icon: Icons.check_circle_outline_rounded,
                  onPressed: _submitForm,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 14.h),
        FadeSlideIn(
          delay: const Duration(milliseconds: 520),
          child: Center(
            child: TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: Text(
                'عندي حساب بالفعل؟ تسجيل الدخول',
                style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontWeight: FontWeight.w800,
                  fontSize: 13.sp,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return AuthField(
      keyboardType: TextInputType.text,
      controller: _passwordController,
      hint: 'كلمة المرور',
      validator: _validatePassword,
      obscureText: !_isPasswordVisible,
      icon: Icons.lock_rounded,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submitForm(),
      suffixIcon: IconButton(
        icon: Icon(
          _isPasswordVisible
              ? Icons.visibility_rounded
              : Icons.visibility_off_rounded,
          color: AppColors.fg(Colors.grey),
        ),
        onPressed: () =>
            setState(() => _isPasswordVisible = !_isPasswordVisible),
      ),
    );
  }

  Widget _buildRegistrationHeader() {
    return Column(
      children: [
        SizedBox(height: kToolbarHeight * .6),
        const PopInBadge(icon: Icons.person_add_alt_1_rounded, size: 38),
        SizedBox(height: 14.h),
        Text(
          'أنشئ حساب جديد',
          style: TextStyle(
            fontSize: 24.sp,
            fontWeight: FontWeight.w900,
            color: AppColors.fg(Colors.white),
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 6.h),
        Text(
          'أدخل بياناتك وهيراجعها المسؤول قبل تفعيل الحساب',
          style: TextStyle(
            fontSize: 13.sp,
            color: AppColors.fg(Colors.white.withOpacity(.9)),
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  String? _validateName(String? value) {
    if (value == null || value.isEmpty) {
      return 'الاسم مطلوب';
    } else if (value.length < 3) {
      return 'يجب أن يحتوي الاسم على 3 أحرف على الأقل';
    }
    return null;
  }

  String? _validatePhoneNumber(String? value) {
    value = value?.trim();
    final RegExp phoneRegex = RegExp(r'^(?:\+20|0)?1[0125][0-9]{8}$');
    if (value == null || value.isEmpty) {
      return 'رقم الهاتف مطلوب';
    } else if (value.length > 11) {
      return 'الرقم الدي ادخلته اكبر من 11 رقم';
    } else if (value.length < 11) {
      return 'الرقم الدي ادخلته اقل من 11 رقم';
    } else if (!phoneRegex.hasMatch(value)) {
      return 'رقم الهاتف غير صحيح، تأكد من إدخال رقم مصري صحيح';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final RegExp emailRegex =
        RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    if (value == null || value.isEmpty) {
      return 'البريد الإلكتروني مطلوب';
    } else if (!emailRegex.hasMatch(value)) {
      return 'البريد الإلكتروني غير صحيح';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'كلمة المرور مطلوبة';
    } else if (value.length < 8) {
      return 'يجب أن تكون كلمة المرور 8 أحرف على الأقل';
    } else if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'[0-9]').hasMatch(value)) {
      return 'يجب أن تحتوي كلمة المرور على أرقام وحروف';
    }
    return null;
  }
}

// إنشاء فئة لنقل معلومات Snackbar
class RegisterSuccessMessage {
  final String message;
  final Color backgroundColor;

  RegisterSuccessMessage({
    required this.message,
    required this.backgroundColor,
  });
}
