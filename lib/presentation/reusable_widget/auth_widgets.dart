import 'package:absence_management/core/app_colors.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// ويدجتس مشتركة لصفحات الدخول والتسجيل (ألوان + أنيميشن موحدة).
class AuthColors {
  AuthColors._();

  static const Color purple = Color(0xFF7552C8);
  static const Color purpleLight = Color(0xFFB892FF);
  static const Color purpleMid = Color(0xFFA97FFB);
  static const Color green = Color(0xFF82AD2E);
  static const Color greenDark = Color(0xFF6A9322);
  static const Color ink = Color(0xFF302942);
  static const Color fieldFill = Color(0xFFF7F5FC);
  static const Color fieldBorder = Color(0xFFE6E0F3);
}

/// خلفية متدرجة فيها دوائر ناعمة بتتحرك ببطء.
class AuthBackground extends StatefulWidget {
  final Widget child;
  const AuthBackground({super.key, required this.child});

  @override
  State<AuthBackground> createState() => _AuthBackgroundState();
}

class _AuthBackgroundState extends State<AuthBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _bubble(double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.bg(Colors.white.withOpacity(opacity)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: AppColors.grad([
            AuthColors.purpleLight,
            AuthColors.purpleMid,
            AuthColors.purple,
          ]),
        ),
      ),
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (_, __) {
              final t = _controller.value * 2 * math.pi;
              return Stack(children: [
                Align(
                  alignment: Alignment(-1.0 + 0.10 * math.sin(t), -0.85 + 0.06 * math.cos(t)),
                  child: _bubble(170.r, .08),
                ),
                Align(
                  alignment: Alignment(1.1 + 0.08 * math.cos(t), -0.15 + 0.08 * math.sin(t)),
                  child: _bubble(120.r, .07),
                ),
                Align(
                  alignment: Alignment(-0.7 + 0.10 * math.cos(t), 1.05 + 0.05 * math.sin(t)),
                  child: _bubble(200.r, .07),
                ),
              ]);
            },
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// يظهر العنصر بتلاشي + حركة خفيفة لفوق، مع تأخير اختياري (للظهور المتتابع).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Offset beginOffset;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.beginOffset = const Offset(0, .12),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: widget.beginOffset, end: Offset.zero)
            .animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// أيقونة دائرية بتظهر بحركة "نطّة" لطيفة.
class PopInBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  const PopInBadge({super.key, required this.icon, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.elasticOut,
      builder: (_, value, child) => Transform.scale(scale: value, child: child),
      child: Container(
        padding: EdgeInsets.all(15.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Icon(icon, size: size.sp, color: AppColors.fg(AuthColors.purple)),
      ),
    );
  }
}

/// كارت أبيض بحواف دائرية وظل ناعم.
class AuthCard extends StatelessWidget {
  final Widget child;
  const AuthCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(26.r),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3B1F7A).withOpacity(.20),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// حقل إدخال موحد (أيقونة + حواف + تلوين عند التركيز).
class AuthField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final String? Function(String?)? validator;
  final TextInputType keyboardType;
  final bool obscureText;
  final Widget? suffixIcon;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final TextAlign textAlign;
  final TextDirection textDirection;

  const AuthField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.validator,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.suffixIcon,
    this.maxLength,
    this.textInputAction,
    this.onSubmitted,
    this.textAlign = TextAlign.start,
    this.textDirection = TextDirection.rtl,
  });

  OutlineInputBorder _border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(15.r),
        borderSide: BorderSide(color: AppColors.line(color), width: width),
      );

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscureText,
      maxLength: maxLength,
      textInputAction: textInputAction,
      onFieldSubmitted: onSubmitted,
      textAlign: textAlign,
      textDirection: textDirection,
      style: TextStyle(
        color: AppColors.fg(AuthColors.ink),
        fontWeight: FontWeight.w700,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: AppColors.fg(Colors.black38),
          fontWeight: FontWeight.w500,
          fontSize: 13.sp,
        ),
        counterText: '',
        filled: true,
        fillColor: AppColors.bg(AuthColors.fieldFill),
        prefixIcon: Icon(icon, color: AppColors.fg(AuthColors.purple), size: 22.sp),
        suffixIcon: suffixIcon,
        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 15.h),
        border: _border(AuthColors.fieldBorder),
        enabledBorder: _border(AuthColors.fieldBorder),
        focusedBorder: _border(AuthColors.purple, 1.8),
        errorBorder: _border(Colors.red.shade400, 1.4),
        focusedErrorBorder: _border(Colors.red.shade400, 1.8),
        errorStyle: TextStyle(
          color: AppColors.fg(Colors.red.shade600),
          fontWeight: FontWeight.w700,
          fontSize: 11.sp,
        ),
      ),
    );
  }
}

/// زرار رئيسي (أخضر متدرج) أو ثانوي (شفاف بإطار أبيض) مع حركة ضغط وحالة تحميل.
class AuthButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  /// true = زرار ثانوي للاستخدام فوق الخلفية البنفسجية.
  final bool outlined;

  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.outlined = false,
  });

  @override
  State<AuthButton> createState() => _AuthButtonState();
}

class _AuthButtonState extends State<AuthButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;
    final radius = BorderRadius.circular(16.r);

    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: widget.loading
          ? SizedBox(
              key: const ValueKey('loading'),
              width: 22.r,
              height: 22.r,
              child: const CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: AppColors.fg(Colors.white), size: 20.sp),
                  SizedBox(width: 8.w),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    color: AppColors.fg(Colors.white),
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
    );

    return AnimatedScale(
      scale: _pressed && enabled ? .97 : 1,
      duration: const Duration(milliseconds: 110),
      child: AnimatedOpacity(
        opacity: widget.onPressed == null ? .6 : 1,
        duration: const Duration(milliseconds: 200),
        child: Container(
          height: 52.h,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: widget.outlined
                ? null
                : LinearGradient(
                    colors: AppColors.grad([AuthColors.green, AuthColors.greenDark]),
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
            color: AppColors.bg(widget.outlined ? Colors.white.withOpacity(.12) : null),
            border: widget.outlined
                ? Border.all(color: AppColors.line(Colors.white.withOpacity(.85)), width: 1.4)
                : null,
            boxShadow: widget.outlined
                ? null
                : [
                    BoxShadow(
                      color: AuthColors.green.withOpacity(.38),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? widget.onPressed : null,
              onHighlightChanged: (v) => setState(() => _pressed = v),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}
