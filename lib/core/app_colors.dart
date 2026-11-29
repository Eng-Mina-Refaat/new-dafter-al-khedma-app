import 'package:absence_management/core/appearance.dart';
import 'package:flutter/material.dart';

/// ألوان الوضع الليلي.
///
/// كل الصفحات بتمرّر ألوانها من هنا:
/// - [bg]: الخلفيات (الأبيض والألوان الفاتحة بتبقى غامقة، والألوان القوية زي
///   البنفسجي والأخضر بتفضل زي ما هي).
/// - [fg]: الكلام والأيقونات (الغامق بيبقى فاتح علشان يتقري على الخلفية الغامقة،
///   والأبيض بيفضل أبيض).
/// - [line]: الحدود والفواصل.
/// في الوضع العادي كل الدوال بترجّع اللون زي ما هو بالظبط.
class AppColors {
  AppColors._();

  static bool get dark => AppearanceSettings.instance.darkMode;

  // ألوان الوضع الليلي الأساسية
  static const Color nightBackground = Color(0xFF16131F);
  static const Color nightCard = Color(0xFF221E2D);
  static const Color nightField = Color(0xFF2A2536);
  static const Color nightLine = Color(0xFF3A3448);
  static const Color nightText = Color(0xFFEDE9F7);

  static final Map<int, Color> _bgCache = {};
  static final Map<int, Color> _fgCache = {};
  static final Map<int, Color> _lineCache = {};

  static double _lum(Color c) => c.computeLuminance();

  /// خلفية: الفاتح → غامق (بنفس لونه لو ملوّن)، والباقي زي ما هو.
  static Color? bg(Color? c) {
    if (c == null || !dark) return c;
    if (c.a < .9) return c; // طبقة شفافة فوق لون (زي الأبيض الشفاف على البنفسجي)
    return _bgCache.putIfAbsent(c.toARGB32(), () {
      if (_lum(c) < .62) return _calm(c); // لون قوي (زرار/هيدر): نفس اللون بس أهدى
      final hsl = HSLColor.fromColor(c);
      if (hsl.saturation < .12 || hsl.lightness > .985) {
        // أبيض/رمادي فاتح: الأبيض الصافي = كارت، والرمادي الفاتح = خلفية الصفحة
        return hsl.lightness > .985 ? nightCard : nightBackground;
      }
      // لون فاتح ملوّن (شيبس، خلفيات حالة): نسخة غامقة من نفس اللون
      return hsl
          .withSaturation((hsl.saturation * .45).clamp(.12, .38))
          .withLightness(.21)
          .toColor()
          .withValues(alpha: c.a);
    });
  }

  /// كلام وأيقونات: الغامق → فاتح بنفس لونه، والفاتح زي ما هو.
  static Color? fg(Color? c) {
    if (c == null || !dark) return c;
    return _fgCache.putIfAbsent(c.toARGB32(), () {
      if (_lum(c) > .42) return c; // فاتح أصلًا (أبيض، أصفر...)
      final hsl = HSLColor.fromColor(c);
      if (hsl.saturation < .12) {
        // أسود/رمادي غامق (Colors.black54 مثلًا) → أبيض بنفس الشفافية
        return nightText.withValues(alpha: c.a);
      }
      return hsl
          .withLightness((1 - hsl.lightness).clamp(.72, .86))
          .withSaturation(hsl.saturation.clamp(0, .75))
          .toColor()
          .withValues(alpha: c.a);
    });
  }

  /// حدود وفواصل: الفاتح → خط غامق هادي.
  static Color line(Color c) {
    if (!dark) return c;
    if (c.a < .5) return c;
    return _lineCache.putIfAbsent(c.toARGB32(), () {
      if (_lum(c) < .55) return c;
      final hsl = HSLColor.fromColor(c);
      if (hsl.saturation < .12) return nightLine;
      return hsl
          .withSaturation((hsl.saturation * .4).clamp(.1, .3))
          .withLightness(.27)
          .toColor();
    });
  }

  /// الألوان القوية (البنفسجي، الأخضر، الأحمر...) في الليلي: نفس اللون بس أغمق
  /// شوية علشان ماتزغللش العين على الخلفية الغامقة.
  static final Map<int, Color> _calmCache = {};
  static Color _calm(Color c) => _calmCache.putIfAbsent(c.toARGB32(), () {
        final hsl = HSLColor.fromColor(c);
        if (hsl.lightness < .3) return c; // غامق أصلًا
        return hsl
            .withLightness(hsl.lightness * .8)
            .withSaturation(hsl.saturation * .92)
            .toColor()
            .withValues(alpha: c.a);
      });

  /// ألوان التدرج (هيدرات الصفحات): نفس الألوان بس أهدى في الليلي.
  static List<Color> grad(List<Color> colors) {
    if (!dark) return colors;
    return [for (final c in colors) bg(c) ?? c];
  }

  /// زي [line] بس بيقبل null (للفواصل Divider).
  static Color? lineN(Color? c) => c == null ? null : line(c);
}
