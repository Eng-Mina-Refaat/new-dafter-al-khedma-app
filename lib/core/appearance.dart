import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات المظهر: الوضع الليلي وحجم الخط (محفوظة على الجهاز).
class AppearanceSettings extends ChangeNotifier {
  AppearanceSettings._();
  static final AppearanceSettings instance = AppearanceSettings._();

  static const String _darkKey = 'appearance_dark_mode';
  static const String _scaleKey = 'appearance_text_scale';

  /// أحجام الخط المتاحة.
  static const List<({double value, String label})> textScales = [
    (value: 1.0, label: 'عادي'),
    (value: 1.15, label: 'كبير'),
    (value: 1.3, label: 'كبير جدًا'),
  ];

  bool _darkMode = false;
  double _textScale = 1.0;

  bool get darkMode => _darkMode;
  double get textScale => _textScale;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _darkMode = prefs.getBool(_darkKey) ?? false;
      _textScale = prefs.getDouble(_scaleKey) ?? 1.0;
    } catch (_) {}
  }

  Future<void> setDarkMode(bool value) async {
    if (_darkMode == value) return;
    _darkMode = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_darkKey, value);
    } catch (_) {}
  }

  Future<void> setTextScale(double value) async {
    if (_textScale == value) return;
    _textScale = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_scaleKey, value);
    } catch (_) {}
  }
}

/// فلتر "الوضع الليلي": بيقلب الفاتح لغامق والغامق لفاتح مع الحفاظ على
/// الألوان نفسها (البنفسجي يفضل بنفسجي، والأخضر أخضر).
/// بيتطبق على التطبيق كله مرة واحدة، فكل الشاشات بتتغير من غير تعديل كل شاشة.
/// الأبيض بيبقى رمادي غامق مريح للعين (مش أسود خالص).
const ColorFilter nightModeFilter = ColorFilter.matrix(<double>[
  0.517, -1.287, -0.130, 0, 251,
  -0.383, -0.387, -0.130, 0, 251,
  -0.383, -1.287, 0.770, 0, 251,
  0, 0, 0, 1, 0,
]);

/// عكس الفلتر للصور (اللوجو والصور) علشان تفضل بألوانها الطبيعية في الوضع الليلي.
const ColorFilter _imageRestoreFilter = ColorFilter.matrix(<double>[
  0.574, -1.430, -0.144, 0, 255,
  -0.426, -0.430, -0.144, 0, 255,
  -0.426, -1.430, 0.856, 0, 255,
  0, 0, 0, 1, 0,
]);

/// غلاف للصور: في الوضع الليلي بيرجّع ألوان الصورة الأصلية.
class KeepImageColors extends StatelessWidget {
  final Widget child;
  const KeepImageColors({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppearanceSettings.instance,
      builder: (_, __) => AppearanceSettings.instance.darkMode
          ? ColorFiltered(colorFilter: _imageRestoreFilter, child: child)
          : child,
    );
  }
}

/// بيطبّق المظهر (حجم الخط + الوضع الليلي) على التطبيق كله.
/// بيتنادى من builder بتاع MaterialApp.
Widget applyAppearance(BuildContext context, Widget child) {
  final settings = AppearanceSettings.instance;
  final media = MediaQuery.of(context);
  final systemScale = media.textScaler.scale(10) / 10;
  final scaled = MediaQuery(
    data: media.copyWith(
      textScaler:
          TextScaler.linear((systemScale * settings.textScale).clamp(.8, 1.7)),
    ),
    child: child,
  );
  if (!settings.darkMode) return scaled;
  return ColorFiltered(colorFilter: nightModeFilter, child: scaled);
}

/// زرار "المظهر" (الوضع الليلي وحجم الخط) — بيتحط في أعلى الصفحات.
class AppearanceButton extends StatelessWidget {
  final Color color;
  const AppearanceButton({super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'المظهر وحجم الخط',
      onPressed: () => showAppearanceSheet(context),
      icon: Icon(Icons.text_fields_rounded, color: color),
    );
  }
}

Future<void> showAppearanceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => ListenableBuilder(
      listenable: AppearanceSettings.instance,
      builder: (context, _) {
        final s = AppearanceSettings.instance;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'المظهر',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF302942)),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F5FA),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: SwitchListTile(
                    value: s.darkMode,
                    onChanged: s.setDarkMode,
                    activeColor: const Color(0xFF7552C8),
                    secondary: Icon(
                      s.darkMode
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: const Color(0xFF7552C8),
                    ),
                    title: const Text('الوضع الليلي',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('ألوان غامقة مريحة للعين بالليل'),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('حجم الخط',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF302942))),
                const SizedBox(height: 8),
                SegmentedButton<double>(
                  expandedInsets: EdgeInsets.zero,
                  segments: [
                    for (final option in AppearanceSettings.textScales)
                      ButtonSegment(
                        value: option.value,
                        label: Text(option.label),
                      ),
                  ],
                  selected: {s.textScale},
                  onSelectionChanged: (v) => s.setTextScale(v.first),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1ECFA),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'مثال: كده هيبان الكلام في التطبيق.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Color(0xFF302942)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
