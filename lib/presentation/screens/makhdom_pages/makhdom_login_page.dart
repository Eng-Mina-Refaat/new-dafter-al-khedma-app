// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/app_version_reporter.dart';
import 'dart:async';

import 'package:absence_management/data/repo/student_repo.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_page_after_login.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class MakhdomLoginPage extends StatefulWidget {
  const MakhdomLoginPage({super.key});

  @override
  State<MakhdomLoginPage> createState() => _MakhdomLoginPageState();
}

class _MakhdomLoginPageState extends State<MakhdomLoginPage>
    with TickerProviderStateMixin {
  final StudentRepository _repo = StudentRepository();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  bool _isPasswordVisible = false;
  bool _isLoading = false;

  /// بعد نجاح الدخول: اسم المخدوم لعرض شاشة الترحيب المتحركة.
  String? _welcomeName;

  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();
  late final AnimationController _welcome = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));

  static const Color _purple = Color(0xFF7552C8);
  static const Color _green = Color(0xFF82AD2E);
  static const Color _ink = Color(0xFF302942);

  @override
  void dispose() {
    _enter.dispose();
    _welcome.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isLoading = true);
    try {
      final userId = await _repo.loginMokhdoum(
        _codeController.text.trim(),
        _passwordController.text,
      );
      if (userId == null) {
        throw Exception('كود المخدوم أو كلمة المرور غير صحيحة');
      }
      // الأدمن ممكن يكون أوقف الحساب ده.
      if (await _repo.isMakhdomBlocked(userId)) {
        await FirebaseAuth.instance.signOut();
        throw Exception('تم إيقاف هذا الحساب. تواصل مع خادم الفصل.');
      }
      final userData = await _repo.getMakhdomData(userId);
      if (userData == null) {
        throw Exception('لم يتم العثور على بيانات هذا المخدوم');
      }
      unawaited(_repo.recordMakhdomLogin(userData));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isMakhdomLoggedIn', true);
      if (!mounted) return;

      // أنيميشن الترحيب قبل الدخول.
      setState(() => _welcomeName = userData.name);
      await _welcome.forward();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (_, __, ___) => const MakhdomPageAfterLogin(),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _welcomeName = null);
        _welcome.reset();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String? _validateCode(String? value) {
    if (value == null || value.trim().isEmpty) return 'اكتب كود المخدوم';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'اكتب كلمة المرور';
    return null;
  }

  /// ظهور متدرج لعنصر: بيبدأ عند begin وينتهي عند end من مدة الأنيميشن.
  Widget _reveal(Widget child, double begin, double end) {
    final curve = CurvedAnimation(
        parent: _enter, curve: Interval(begin, end, curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position:
            Tween<Offset>(begin: const Offset(0, .18), end: Offset.zero)
                .animate(curve),
        child: child,
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color color, [double width = 1.3]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: BorderSide(color: AppColors.line(color), width: width),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.fg(Colors.black38), fontSize: 13.sp),
      filled: true,
      fillColor: AppColors.bg(const Color(0xFFF4F1FB)),
      prefixIcon: Icon(icon, color: AppColors.fg(_purple), size: 22.sp),
      suffixIcon: suffix,
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 15.h),
      enabledBorder: border(const Color(0xFFD9D0EE)),
      border: border(const Color(0xFFD9D0EE)),
      focusedBorder: border(_purple, 2),
      errorBorder: border(Colors.red.shade400),
      focusedErrorBorder: border(Colors.red.shade400, 2),
      errorStyle:
          TextStyle(color: AppColors.fg(Colors.red.shade600), fontWeight: FontWeight.bold),
    );
  }

  Widget _label(String text) => Padding(
        padding: EdgeInsets.only(bottom: 6.h, right: 2.w),
        child: Text(text,
            style: TextStyle(
                fontSize: 13.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: AppColors.grad([Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF7552C8)]),
              ),
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.all(18.r),
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight - 36.h),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 460.w),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _buildCard(),
                          SizedBox(height: 10.h),
                          const AppVersionLabel(),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_welcomeName != null) _buildWelcomeOverlay(),
        ],
      ),
    );
  }

  Widget _buildCard() {
    final logoAnim = CurvedAnimation(
        parent: _enter, curve: const Interval(0, .55, curve: Curves.easeOutBack));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: logoAnim,
          child: Container(
            width: 92.r,
            height: 92.r,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.bg(Colors.white),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(.18),
                    blurRadius: 18,
                    offset: const Offset(0, 8)),
              ],
            ),
            child: Icon(Icons.menu_book_rounded, color: AppColors.fg(_purple), size: 46.sp),
          ),
        ),
        SizedBox(height: 14.h),
        _reveal(
          Column(children: [
            Text('دفتر الخدمة',
                style: TextStyle(
                    fontSize: 26.sp,
                    color: AppColors.fg(Colors.white),
                    fontWeight: FontWeight.w900)),
            SizedBox(height: 4.h),
            Text('أهلاً بيك يا مخدوم، سجّل دخولك',
                style: TextStyle(
                    fontSize: 13.sp,
                    color: AppColors.fg(Colors.white.withOpacity(.9)),
                    fontWeight: FontWeight.w600)),
          ]),
          .15,
          .6,
        ),
        SizedBox(height: 20.h),
        _reveal(
          Card(
            color: AppColors.bg(Colors.white),
            elevation: 8,
            shadowColor: Colors.black38,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26.r)),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20.w, 22.h, 20.w, 20.h),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('كود المخدوم'),
                    TextFormField(
                      controller: _codeController,
                      validator: _validateCode,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                      style: TextStyle(
                          color: AppColors.fg(Colors.black),
                          fontWeight: FontWeight.bold,
                          fontSize: 15.sp),
                      decoration: _fieldDecoration(
                          hint: 'اكتب كود المخدوم',
                          icon: Icons.badge_rounded),
                    ),
                    SizedBox(height: 16.h),
                    _label('كلمة المرور'),
                    TextFormField(
                      controller: _passwordController,
                      focusNode: _passwordFocus,
                      validator: _validatePassword,
                      obscureText: !_isPasswordVisible,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _login(),
                      style: TextStyle(
                          color: AppColors.fg(Colors.black),
                          fontWeight: FontWeight.bold,
                          fontSize: 15.sp),
                      decoration: _fieldDecoration(
                        hint: 'اكتب كلمة المرور',
                        icon: Icons.lock_rounded,
                        suffix: IconButton(
                          icon: Icon(
                            _isPasswordVisible
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                            color: AppColors.fg(Colors.grey),
                          ),
                          onPressed: () => setState(
                              () => _isPasswordVisible = !_isPasswordVisible),
                        ),
                      ),
                    ),
                    SizedBox(height: 22.h),
                    SizedBox(
                      height: 52.h,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.bg(_green),
                          foregroundColor: AppColors.fg(Colors.white),
                          disabledBackgroundColor:
                              _green.withOpacity(.7),
                          disabledForegroundColor: Colors.white,
                          elevation: 3,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15.r)),
                          textStyle: TextStyle(
                              fontSize: 17.sp, fontWeight: FontWeight.bold),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: _isLoading
                              ? SizedBox(
                                  key: const ValueKey('loading'),
                                  width: 24.r,
                                  height: 24.r,
                                  child: const CircularProgressIndicator(
                                      strokeWidth: 2.6, color: Colors.white),
                                )
                              : const Row(
                                  key: ValueKey('label'),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.login_rounded),
                                    SizedBox(width: 8),
                                    Text('تسجيل الدخول'),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          .3,
          .9,
        ),
        SizedBox(height: 20.h),
        _reveal(_buildFooter(context), .55, 1),
      ],
    );
  }

  /// شاشة ترحيب بعد نجاح الدخول: علامة صح بتكبر واسم المخدوم.
  Widget _buildWelcomeOverlay() {
    final fade = CurvedAnimation(
        parent: _welcome, curve: const Interval(0, .3, curve: Curves.easeOut));
    final check = CurvedAnimation(
        parent: _welcome,
        curve: const Interval(.1, .65, curve: Curves.elasticOut));
    final text = CurvedAnimation(
        parent: _welcome,
        curve: const Interval(.45, 1, curve: Curves.easeOutCubic));
    return Positioned.fill(
      child: FadeTransition(
        opacity: fade,
        child: Container(
          color: AppColors.bg(_purple),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: check,
                  child: Container(
                    width: 110.r,
                    height: 110.r,
                    decoration: BoxDecoration(
                        color: AppColors.bg(Colors.white), shape: BoxShape.circle),
                    child: Icon(Icons.check_rounded, color: AppColors.fg(_green), size: 70.sp),
                  ),
                ),
                SizedBox(height: 22.h),
                FadeTransition(
                  opacity: text,
                  child: SlideTransition(
                    position: Tween<Offset>(
                            begin: const Offset(0, .3), end: Offset.zero)
                        .animate(text),
                    child: Column(children: [
                      Text('أهلاً بيك',
                          style: TextStyle(
                              color: AppColors.fg(Colors.white70),
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w600)),
                      SizedBox(height: 4.h),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24.w),
                        child: Text(_welcomeName ?? '',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppColors.fg(Colors.white),
                                fontSize: 24.sp,
                                fontWeight: FontWeight.w900)),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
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
        size: 26.sp,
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
  final TextInputType keyboardType;
  final bool obscureText;
  final String? Function(String?) validator;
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
      validator: validator,
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: AppColors.fg(Colors.black),
        fontWeight: FontWeight.bold,
      ),
      decoration: InputDecoration(
        fillColor: AppColors.bg(Colors.white),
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
          borderSide: BorderSide(color: AppColors.line(Color(0xFF82ad2e)), width: 2),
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
          color: AppColors.fg(Colors.red),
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
          backgroundColor: AppColors.bg(const Color(0xFF82ad2e)),
          foregroundColor: AppColors.fg(Colors.white),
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

// import 'package:absence_management/data/repo/student_repo.dart';
// import 'package:absence_management/presentation/screens/makhdom_pages/makhdom_page_after_login.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';
// import 'package:shared_preferences/shared_preferences.dart';
// import 'package:url_launcher/url_launcher.dart';

// class MakhdomLoginPage extends StatefulWidget {
//   const MakhdomLoginPage({super.key});

//   @override
//   State<MakhdomLoginPage> createState() => _MakhdomLoginPageState();
// }

// class _MakhdomLoginPageState extends State<MakhdomLoginPage> {
//   final StudentRepository _repo = StudentRepository();
//   final TextEditingController _emailController = TextEditingController();
//   final TextEditingController _passwordController = TextEditingController();
//   final _formKey = GlobalKey<FormState>();
//   bool _isPasswordVisible = false;
//   bool _isLoading = false;
//   String? _errorMessage;

//   // Colors and Styles
//   static const Color primaryColor = Color.fromARGB(255, 169, 127, 251);
//   static const Color buttonColor = Color(0xFF82ad2e);
//   static const Color whiteColor = Colors.white;
//   static const Color errorColor = Colors.red;

//   @override
//   void dispose() {
//     _emailController.dispose();
//     _passwordController.dispose();
//     super.dispose();
//   }

//   Future<void> _login() async {
//     if (!(_formKey.currentState?.validate() ?? false)) return;

//     setState(() {
//       _isLoading = true;
//       _errorMessage = null;
//     });

//     try {
//       final userId = await _repo.loginMokhdoum(
//         _emailController.text.trim(),
//         _passwordController.text.trim(),
//       );

//       if (userId == null) {
//         throw Exception('كود المخدوم أو كلمة المرور غير صحيحة');
//       }

//       final userData = await _repo.getMakhdomData(userId);
//       if (userData == null) {
//         throw Exception('لا توجد بيانات لهذا المستخدم');
//       }

//       final prefs = await SharedPreferences.getInstance();
//       await prefs.setBool('isMakhdomLoggedIn', true);

//       if (!mounted) return;
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(builder: (_) => MakhdomPageAfterLogin()),
//       );
//     } catch (e) {
//       setState(() => _errorMessage = e.toString());
//     } finally {
//       if (mounted) setState(() => _isLoading = false);
//     }
//   }

//   String? _validateEmail(String? value) {
//     if (value == null || value.isEmpty) {
//       return 'كود المخدوم مطلوب';
//     }
//     return null;
//   }

//   String? _validatePassword(String? value) {
//     if (value == null || value.isEmpty) {
//       return 'كلمة المرور مطلوبة';
//     }
//     if (value.length < 6) {
//       return 'يجب أن تكون كلمة المرور 6 أحرف على الأقل';
//     }
//     return null;
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: primaryColor,
//       body: SafeArea(
//         child: SingleChildScrollView(
//           padding: EdgeInsets.symmetric(horizontal: 24.w),
//           child: Form(
//             key: _formKey,
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.center,
//               children: [
//                 SizedBox(height: 40.h),
//                 _buildAppLogo(),
//                 SizedBox(height: 30.h),
//                 _buildAppDescription(),
//                 SizedBox(height: 40.h),
//                 _buildLoginForm(),
//                 SizedBox(height: 30.h),
//                 if (_errorMessage != null) _buildErrorWidget(),
//                 _buildLoginButton(),
//                 SizedBox(height: 20.h),
//                 _buildFooter(),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _buildAppLogo() {
//     return Column(
//       children: [
//         Text(
//           'دفتر الخدمة',
//           style: TextStyle(
//             fontSize: 28.sp,
//             color: whiteColor,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//         SizedBox(height: 20.h),
//         Container(
//           width: 280.w,
//           height: 180.h,
//           decoration: BoxDecoration(
//             borderRadius: BorderRadius.circular(16.r),
//             boxShadow: [
//               BoxShadow(
//                 color: Colors.black.withOpacity(0.1),
//                 blurRadius: 10,
//                 offset: const Offset(0, 4),
//               ),
//             ],
//           ),
//           child: ClipRRect(
//             borderRadius: BorderRadius.circular(16.r),
//             child: Image.asset(
//               'assets/images/back.jpg',
//               fit: BoxFit.cover,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildAppDescription() {
//     return Text(
//       'تنظيم ومتابعة حضور المخدومين بشكل فعّال',
//       style: TextStyle(
//         fontSize: 18.sp,
//         color: whiteColor,
//         fontWeight: FontWeight.w600,
//       ),
//       textAlign: TextAlign.center,
//     );
//   }

//   Widget _buildLoginForm() {
//     return Column(
//       children: [
//         CustomTextField(
//           controller: _emailController,
//           hintText: 'أدخل كود المخدوم',
//           validator: _validateEmail,
//           prefixIcon: Icon(Icons.person, size: 20.sp),
//         ),
//         SizedBox(height: 20.h),
//         CustomTextField(
//           controller: _passwordController,
//           hintText: 'أدخل كلمة المرور',
//           validator: _validatePassword,
//           obscureText: !_isPasswordVisible,
//           prefixIcon: Icon(Icons.lock, size: 20.sp),
//           suffixIcon: IconButton(
//             icon: Icon(
//               _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
//               size: 20.sp,
//             ),
//             onPressed: () =>
//                 setState(() => _isPasswordVisible = !_isPasswordVisible),
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildErrorWidget() {
//     return Padding(
//       padding: EdgeInsets.only(bottom: 20.h),
//       child: Text(
//         _errorMessage!,
//         style: TextStyle(
//           color: errorColor,
//           fontSize: 14.sp,
//           fontWeight: FontWeight.bold,
//         ),
//         textAlign: TextAlign.center,
//       ),
//     );
//   }

//   Widget _buildLoginButton() {
//     return _isLoading
//         ? CircularProgressIndicator(color: whiteColor)
//         : CustomButton(
//             label: 'تسجيل الدخول',
//             onPressed: _login,
//             width: 200.w,
//             height: 50.h,
//           );
//   }

//   Widget _buildFooter() {
//     return Column(
//       children: [
//         Text(
//           "صنع بواسطة مينا رفعت سمير",
//           style: TextStyle(
//             fontSize: 14.sp,
//             color: whiteColor,
//             fontWeight: FontWeight.w500,
//           ),
//         ),
//         SizedBox(height: 16.h),
//         Row(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             _buildSocialIcon(
//               icon: Icons.facebook,
//               url: 'https://www.facebook.com/share/16AvWKic2k/',
//               tooltip: 'فيسبوك',
//             ),
//             SizedBox(width: 24.w),
//             _buildSocialIcon(
//               icon: Icons.email,
//               url: 'mailto:minarefaat759@gmail.com',
//               tooltip: 'البريد الإلكتروني',
//             ),
//             SizedBox(width: 24.w),
//             _buildSocialIcon(
//               icon: Icons.phone,
//               url: 'tel:+201147533763',
//               tooltip: 'اتصال هاتفي',
//             ),
//           ],
//         ),
//         SizedBox(height: 30.h),
//       ],
//     );
//   }

//   Widget _buildSocialIcon({
//     required IconData icon,
//     required String url,
//     required String tooltip,
//   }) {
//     return Tooltip(
//       message: tooltip,
//       child: IconButton(
//         icon: Icon(icon, size: 28.sp),
//         color: whiteColor,
//         onPressed: () => _launchURL(url),
//       ),
//     );
//   }

//   Future<void> _launchURL(String url) async {
//     try {
//       final uri = Uri.parse(url);
//       if (await canLaunchUrl(uri)) {
//         await launchUrl(uri, mode: LaunchMode.externalApplication);
//       }
//     } catch (e) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text('تعذر فتح الرابط: $url')),
//         );
//       }
//     }
//   }
// }

// class CustomTextField extends StatelessWidget {
//   final TextEditingController controller;
//   final String hintText;
//   final String? Function(String?) validator;
//   final bool obscureText;
//   final Widget? prefixIcon;
//   final Widget? suffixIcon;
//   final TextInputType? keyboardType;

//   const CustomTextField({
//     super.key,
//     required this.controller,
//     required this.hintText,
//     required this.validator,
//     this.obscureText = false,
//     this.prefixIcon,
//     this.suffixIcon,
//     this.keyboardType,
//   });

//   @override
//   Widget build(BuildContext context) {
//     return TextFormField(
//       controller: controller,
//       obscureText: obscureText,
//       validator: validator,
//       keyboardType: keyboardType,
//       textDirection: TextDirection.rtl,
//       style: TextStyle(
//         fontSize: 16.sp,
//         fontWeight: FontWeight.w500,
//       ),
//       decoration: InputDecoration(
//         filled: true,
//         fillColor: Colors.white,
//         hintText: hintText,
//         prefixIcon: prefixIcon,
//         suffixIcon: suffixIcon,
//         border: _inputBorder(),
//         enabledBorder: _inputBorder(),
//         focusedBorder: _inputBorder(color: _MakhdomLoginPageState.buttonColor),
//         errorBorder: _inputBorder(color: Colors.red),
//         focusedErrorBorder: _inputBorder(color: Colors.red),
//         contentPadding: EdgeInsets.symmetric(
//           horizontal: 16.w,
//           vertical: 14.h,
//         ),
//         errorStyle: TextStyle(
//           color: Colors.white,
//           fontSize: 12.sp,
//         ),
//       ),
//     );
//   }

//   OutlineInputBorder _inputBorder({Color? color}) {
//     return OutlineInputBorder(
//       borderRadius: BorderRadius.circular(12.r),
//       borderSide: BorderSide(
//         color: color ?? Colors.transparent,
//         width: 1.5,
//       ),
//     );
//   }
// }

// class CustomButton extends StatelessWidget {
//   final String label;
//   final VoidCallback? onPressed;
//   final double width;
//   final double height;

//   const CustomButton({
//     super.key,
//     required this.label,
//     required this.onPressed,
//     required this.width,
//     required this.height,
//   });

//   @override
//   Widget build(BuildContext context) {
//     return SizedBox(
//       width: width,
//       height: height,
//       child: ElevatedButton(
//         onPressed: onPressed,
//         style: ElevatedButton.styleFrom(
//           backgroundColor: _MakhdomLoginPageState.buttonColor,
//           foregroundColor: Colors.white,
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12.r),
//           ),
//           elevation: 3,
//           shadowColor: Colors.black,
//           textStyle: TextStyle(
//             fontSize: 18.sp,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//         child: Text(label),
//       ),
//     );
//   }
// }
