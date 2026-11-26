import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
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

  static const Color primaryColor = Color.fromARGB(255, 169, 127, 251);
  static const Color buttonColor = Color(0xFF82ad2e);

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
      backgroundColor: primaryColor,
      appBar: AppBar(
        backgroundColor: primaryColor,
        elevation: 0,
        title: const Text(
          'تسجيل مستخدم جديد',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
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
                  backgroundColor: Colors.red),
            );
          } else if (state is UserSuccess) {
            Navigator.pop(context); // إغلاق مؤشر التحميل

            // إنشاء رسالة Snackbar لنقلها إلى صفحة تسجيل الدخول
            final RegisterSuccessMessage successMessage =
                RegisterSuccessMessage(
              message:
                  'تم تسجيل البيانات بنجاح. حسابك قيد المراجعة وفي انتظار موافقة المسؤول',
              backgroundColor: Colors.green,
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
        child: SafeArea(
          child: Form(key: _formKey, child: _buildContent()),
        ),
      ),
    );
  }

  Widget _buildContent() {
    return Padding(
      padding: EdgeInsets.all(18.0.r),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            _buildRegistrationHeader(),
            const SizedBox(height: 30),
            _buildTextField(
              keyboardType: TextInputType.name,
              controller: _nameController,
              hintText: 'أدخل اسمك',
              validator: _validateName,
              prefixIcon: const Icon(Icons.person),
            ),
            SizedBox(height: 20.h),
            _buildTextField(
              keyboardType: TextInputType.phone,
              controller: _phoneController,
              hintText: 'أدخل رقم الهاتف',
              maxLines: 11,
              validator: _validatePhoneNumber,
              prefixIcon: const Icon(Icons.phone),
            ),
            SizedBox(height: 10.h),
            _buildTextField(
              keyboardType: TextInputType.emailAddress,
              controller: _emailController,
              hintText: 'أدخل البريد الإلكتروني',
              validator: _validateEmail,
              prefixIcon: const Icon(Icons.email),
            ),
            SizedBox(height: 20.h),
            _buildPasswordField(),
            SizedBox(height: 32.h),
            _buildRegisterButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordField() {
    return _buildTextField(
      keyboardType: TextInputType.text,
      controller: _passwordController,
      hintText: 'أدخل كلمة المرور',
      validator: _validatePassword,
      obscureText: !_isPasswordVisible,
      prefixIcon: const Icon(Icons.lock),
      suffixIcon: IconButton(
        icon: Icon(
          _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
          color: Colors.grey,
        ),
        onPressed: () =>
            setState(() => _isPasswordVisible = !_isPasswordVisible),
      ),
    );
  }

  Widget _buildRegistrationHeader() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(13.r),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color.fromARGB(147, 0, 0, 0),
                blurRadius: 10,
                spreadRadius: 1.r,
              ),
            ],
          ),
          child: Icon(
            Icons.person_add,
            size: 46.sp,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'أنشئ حساب جديد',
          style: TextStyle(
            fontSize: 22.sp,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'يرجى إدخال بياناتك لإنشاء حساب جديد',
          style: TextStyle(
            fontSize: 14.sp,
            color: Colors.white,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
    required Widget prefixIcon,
    bool obscureText = false,
    int? maxLines,
    Widget? suffixIcon,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      maxLength: maxLines,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textDirection: TextDirection.rtl,
      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        fillColor: Colors.white,
        filled: true,
        hintText: hintText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildRegisterButton() {
    return ElevatedButton(
      onPressed: _submitForm,
      style: ElevatedButton.styleFrom(
        backgroundColor: buttonColor,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        padding: EdgeInsets.symmetric(vertical: 13.r),
      ),
      child: const Text('تسجيل'),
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
