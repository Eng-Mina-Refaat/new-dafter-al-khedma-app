import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/app_update.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بيسجّل رقم نسخة التطبيق اللي على موبايل كل خادم/مخدوم،
/// علشان الأدمن يعرف مين حدّث ومين لأ. بيكتب مرة واحدة في اليوم بالكتير.
class AppVersionReporter {
  AppVersionReporter._();

  static Future<void> report() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final prefs = await SharedPreferences.getInstance();
      final isKhadem = prefs.getBool('isKhademLoggedIn') ?? false;
      final isMakhdom = prefs.getBool('isMakhdomLoggedIn') ?? false;
      if (!isKhadem && !isMakhdom) return;

      final v = await AppUpdate.currentVersion();
      if (v.build == 0) return;
      // مرة في اليوم بالكتير (لو الأدمن مسح التسجيل بيرجع يتسجل تاني)
      final key = 'reported_app_build_${user.uid}';
      final now = DateTime.now();
      final stamp = '${v.build}_${now.year}-${now.month}-${now.day}';
      if (prefs.getString(key) == stamp) return;

      final data = {
        'appBuild': v.build,
        'appVersion': v.version,
        'appVersionAt': DateTime.now().toIso8601String(),
      };
      final db = FirebaseFirestore.instance;
      if (isKhadem) {
        await db.collection('users').doc(user.uid).update(data);
      } else {
        await db
            .collection('makhdom_activity')
            .doc(user.uid)
            .set(data, SetOptions(merge: true));
      }
      await prefs.setString(key, stamp);
    } catch (e) {
      debugPrint('AppVersionReporter: $e');
    }
  }
}

/// شارة صغيرة بنسخة التطبيق (للأدمن): أخضر = محدّث، برتقاني = قديم.
class AppVersionChip extends StatelessWidget {
  final int appBuild;
  final String version;
  final int latestBuild;

  const AppVersionChip({
    super.key,
    required this.appBuild,
    required this.version,
    required this.latestBuild,
  });

  @override
  Widget build(BuildContext context) {
    final upToDate = latestBuild > 0 && appBuild >= latestBuild;
    final unknown = appBuild == 0;
    final color = unknown
        ? const Color(0xFF9E9E9E)
        : upToDate
            ? const Color(0xFF548B2A)
            : const Color(0xFFD9822B);
    final label = unknown
        ? 'نسخة قديمة'
        : upToDate
            ? 'محدّث ${version.isEmpty ? '' : version}'
            : 'نسخة ${version.isEmpty ? '$appBuild' : version} — محتاج يحدّث';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bg(color.withValues(alpha: .12)),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
          unknown
              ? Icons.help_outline_rounded
              : upToDate
                  ? Icons.verified_rounded
                  : Icons.system_update_rounded,
          size: 13,
          color: AppColors.fg(color),
        ),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.fg(color))),
      ]),
    );
  }
}

/// سطر صغير بنسخة التطبيق (مثال: "الإصدار 1.4.0 • رقم 5") — بيظهر في صفحات الدخول
/// علشان أي حد يعرف هو على أنهي نسخة.
class AppVersionLabel extends StatelessWidget {
  final Color color;
  const AppVersionLabel({super.key, this.color = Colors.white70});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({int build, String version})>(
      future: AppUpdate.currentVersion(),
      builder: (context, snap) {
        final v = snap.data;
        if (v == null || (v.build == 0 && v.version.isEmpty)) return const SizedBox.shrink();
        final text = v.version.isEmpty
            ? 'رقم النسخة ${v.build}'
            : 'الإصدار ${v.version} • رقم ${v.build}';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            text,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.fg(color)),
          ),
        );
      },
    );
  }
}
