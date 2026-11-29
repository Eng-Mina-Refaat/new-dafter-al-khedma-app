import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بيانات آخر نسخة من التطبيق (مستند واحد في Firestore: app_config/android).
/// الأدمن بيغيّرها من صفحة «إصدار التطبيق».
class AppRelease {
  /// أقل رقم نسخة مسموح يشتغل (أقدم منه = لازم يحدّث).
  final int minBuild;

  /// رقم أحدث نسخة (أقدم منه = يظهر "فيه تحديث جديد" ويقدر يأجّل).
  final int latestBuild;

  /// اسم النسخة اللي بيظهر للناس (مثال: 1.3.0).
  final String latestVersion;

  /// رابط تحميل الـ APK (مثلًا رابط Google Drive).
  final String apkUrl;

  /// إيه الجديد.
  final String notes;

  const AppRelease({
    required this.minBuild,
    required this.latestBuild,
    required this.latestVersion,
    required this.apkUrl,
    required this.notes,
  });

  factory AppRelease.fromMap(Map<String, dynamic> m) => AppRelease(
        minBuild: (m['minBuild'] as num?)?.toInt() ?? 0,
        latestBuild: (m['latestBuild'] as num?)?.toInt() ?? 0,
        latestVersion: m['latestVersion']?.toString() ?? '',
        apkUrl: m['apkUrl']?.toString() ?? '',
        notes: m['notes']?.toString() ?? '',
      );

  Map<String, dynamic> toMap() => {
        'minBuild': minBuild,
        'latestBuild': latestBuild,
        'latestVersion': latestVersion,
        'apkUrl': apkUrl,
        'notes': notes,
        'updatedAt': DateTime.now().toIso8601String(),
      };
}

enum UpdateNeed { none, optional, required }

class UpdateCheck {
  final UpdateNeed need;
  final AppRelease? release;
  final int currentBuild;
  final String currentVersion;

  const UpdateCheck(this.need, this.release, this.currentBuild, this.currentVersion);
}

/// فحص التحديث: بيقارن رقم نسخة الموبايل (الرقم اللي بعد + في pubspec.yaml)
/// بالأرقام اللي الأدمن حطها. لو مفيش نت أو حصل أي خطأ: مابيمنعش حد يدخل.
class AppUpdate {
  AppUpdate._();

  static const String _dismissedKey = 'update_dismissed_build';

  static DocumentReference<Map<String, dynamic>> get doc =>
      FirebaseFirestore.instance.collection('app_config').doc('android');

  static Future<({int build, String version})> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return (
        build: int.tryParse(info.buildNumber) ?? 0,
        version: info.version,
      );
    } catch (_) {
      return (build: 0, version: '');
    }
  }

  static Future<AppRelease?> load({bool fromServer = true}) async {
    final snap = await doc
        .get(GetOptions(source: fromServer ? Source.server : Source.serverAndCache))
        .timeout(const Duration(seconds: 5));
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return AppRelease.fromMap(data);
  }

  static Future<UpdateCheck> check() async {
    final current = await currentVersion();
    try {
      final release = await load();
      if (release == null || current.build == 0) {
        return UpdateCheck(UpdateNeed.none, release, current.build, current.version);
      }
      if (current.build < release.minBuild) {
        return UpdateCheck(UpdateNeed.required, release, current.build, current.version);
      }
      if (current.build < release.latestBuild && release.apkUrl.isNotEmpty) {
        // "بعدين" بتتساب لحد ما تنزل نسخة أحدث تاني
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getInt(_dismissedKey) == release.latestBuild) {
          return UpdateCheck(UpdateNeed.none, release, current.build, current.version);
        }
        return UpdateCheck(UpdateNeed.optional, release, current.build, current.version);
      }
      return UpdateCheck(UpdateNeed.none, release, current.build, current.version);
    } catch (_) {
      return UpdateCheck(UpdateNeed.none, null, current.build, current.version);
    }
  }

  static Future<void> dismiss(int latestBuild) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_dismissedKey, latestBuild);
    } catch (_) {}
  }

  static Future<void> save(AppRelease release) => doc.set(release.toMap());
}
