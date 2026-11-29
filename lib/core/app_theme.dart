import 'package:flutter/material.dart';

/// ثيم موحد للتطبيق كله (ألوان + خط + شكل الأزرار والحقول).
/// الشاشات القديمة اللي بتحدد ألوانها بنفسها هتفضل زي ما هي،
/// وأي عنصر مش محدد شكله هياخد الشكل الجديد تلقائيًا.
class AppTheme {
  AppTheme._();

  static const Color primary = Color(0xFF7552C8); // بنفسجي هادئ وأوضح للتباين
  static const Color primaryDark = Color(0xFF6040AD);
  static const Color accent = Color(0xFF82AD2E); // الأخضر
  static const Color ink = Color(0xFF2D2640);
  static const String fontFamily = 'Tajawal';

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(primary: primaryDark, secondary: accent);

    final roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF6F5FA),
      dividerTheme: const DividerThemeData(color: Color(0xFFECEAF2), thickness: 1),
      appBarTheme: const AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          elevation: 0,
          shape: roundedShape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryDark,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        shape: roundedShape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border(const Color(0xFFE3D8FB)),
        enabledBorder: border(const Color(0xFFE3D8FB)),
        focusedBorder: border(primaryDark, 2),
        errorBorder: border(Colors.red.shade400),
        focusedErrorBorder: border(Colors.red.shade400, 2),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 15,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: primaryDark),
    );
  }

  /// الثيم الليلي: خلفيات غامقة مريحة، والبنفسجي والأخضر زي ما هم.
  /// الألوان المكتوبة جوه الصفحات بتتظبط عن طريق AppColors.
  static ThemeData get dark {
    const background = Color(0xFF15131B);
    const card = Color(0xFF211E2A);
    const field = Color(0xFF282433);
    const line = Color(0xFF34303F);
    const text = Color(0xFFECE8F6);
    const lightPurple = Color(0xFFB9A3F0);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: lightPurple,
      secondary: accent,
      surface: card,
      onSurface: text,
      // خلفية الرسائل (Dialogs) والقوايم في Material 3
      surfaceContainerHigh: card,
      surfaceContainerHighest: field,
      surfaceContainer: card,
      surfaceContainerLow: card,
    );

    final roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: card,
      cardColor: card,
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: card,
        modalBackgroundColor: card,
      ),
      popupMenuTheme: const PopupMenuThemeData(color: card),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF3B2C6B),
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          elevation: 0,
          shape: roundedShape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: lightPurple,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        shape: roundedShape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border(line),
        enabledBorder: border(line),
        focusedBorder: border(lightPurple, 2),
        errorBorder: border(Colors.red.shade300),
        focusedErrorBorder: border(Colors.red.shade300, 2),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF2E2840),
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 15,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: lightPurple),
    );
  }
}
