import 'package:absence_management/core/app_colors.dart';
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
    _rebuildEverything();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_darkKey, value);
    } catch (_) {}
  }

  /// الصفحات بتاخد ألوانها من AppColors وقت البناء، فلما الوضع يتغير
  /// بنعيد بناء كل الشاشات المفتوحة (من غير ما نفقد مكانك في التطبيق).
  void _rebuildEverything() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    });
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

/// كان فيه فلتر بيقلب ألوان الصور في الوضع الليلي القديم. دلوقتي الوضع الليلي
/// بقى ألوان حقيقية (AppColors)، فالصور بتفضل زي ما هي.
class KeepImageColors extends StatelessWidget {
  final Widget child;
  const KeepImageColors({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

/// بيطبّق حجم الخط على التطبيق كله (الوضع الليلي بقى عن طريق الثيم و AppColors).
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
  return scaled;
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
      icon: Icon(Icons.text_fields_rounded, color: AppColors.fg(color)),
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
                Text(
                  'المظهر',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(Color(0xFF302942))),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.bg(const Color(0xFFF6F5FA)),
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
                      color: AppColors.fg(const Color(0xFF7552C8)),
                    ),
                    title: const Text('الوضع الليلي',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('ألوان غامقة مريحة للعين بالليل'),
                  ),
                ),
                const SizedBox(height: 16),
                Text('حجم الخط',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.fg(Color(0xFF302942)))),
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
                    color: AppColors.bg(const Color(0xFFF1ECFA)),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'مثال: كده هيبان الكلام في التطبيق.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: AppColors.fg(Color(0xFF302942))),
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
