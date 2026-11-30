import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

const Color _purple = Color(0xFF7552C8);
const Color _ink = Color(0xFF302942);

Future<bool> _openDownload(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

const String _installHint =
    '• بعد التحميل افتح الملف ودوس «تثبيت».\n'
    '• لو الموبايل قال «مصادر غير معروفة»: دوس «الإعدادات» وفعّل «السماح من المصدر ده»، وارجع دوس تثبيت.\n'
    '• بياناتك مش هتتمسح — التحديث بيتسطّب فوق النسخة القديمة.';

/// شاشة "لازم تحدّث": بتقفل التطبيق لحد ما المستخدم ينزّل النسخة الجديدة.
class UpdateRequiredPage extends StatelessWidget {
  final AppRelease release;
  final String currentVersion;

  const UpdateRequiredPage(
      {super.key, required this.release, required this.currentVersion});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF8B5CF0)],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(22.w, 30.h, 22.w, 24.h),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24.r),
                    child: KeepImageColors(
                      child: Image.asset('assets/images/logo.jpg',
                          width: 200.w, fit: BoxFit.contain),
                    ),
                  ),
                  SizedBox(height: 22.h),
                  Icon(Icons.system_update_rounded,
                      color: Colors.white, size: 46.sp),
                  SizedBox(height: 10.h),
                  Text('لازم تحدّث التطبيق',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 24.sp,
                          fontWeight: FontWeight.w900)),
                  SizedBox(height: 8.h),
                  Text(
                    'النسخة اللي عندك (${currentVersion.isEmpty ? 'قديمة' : currentVersion}) مابقتش شغالة.\n'
                    'نزّل النسخة الجديدة ${release.latestVersion} علشان تكمّل.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white.withOpacity(.92),
                        fontSize: 14.sp,
                        height: 1.6),
                  ),
                  if (release.notes.trim().isNotEmpty) ...[
                    SizedBox(height: 16.h),
                    _card('الجديد في النسخة دي', release.notes),
                  ],
                  SizedBox(height: 16.h),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF82AD2E),
                      minimumSize: Size.fromHeight(52.h),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16.r)),
                    ),
                    onPressed: release.apkUrl.isEmpty
                        ? null
                        : () async {
                            final ok = await _openDownload(release.apkUrl);
                            if (!ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('تعذر فتح رابط التحميل')));
                            }
                          },
                    icon: const Icon(Icons.download_rounded),
                    label: Text('تحميل التحديث',
                        style: TextStyle(
                            fontSize: 16.sp, fontWeight: FontWeight.w800)),
                  ),
                  SizedBox(height: 14.h),
                  _card('إزاي أسطّبه؟', _installHint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String title, String body) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18.r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 14.sp, color: _ink)),
            SizedBox(height: 6.h),
            Text(body,
                style: TextStyle(
                    fontSize: 12.5.sp, height: 1.6, color: Colors.black87)),
          ],
        ),
      );
}

/// رسالة "فيه تحديث جديد" (ممكن يأجّلها).
Future<void> showOptionalUpdateDialog(
    BuildContext context, AppRelease release) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.system_update_rounded, color: _purple, size: 36),
      title: Text('فيه تحديث جديد ${release.latestVersion}',
          textAlign: TextAlign.center),
      content: Text(
        release.notes.trim().isEmpty
            ? 'نزّل النسخة الجديدة علشان توصلك آخر المميزات والإصلاحات.'
            : release.notes,
        textAlign: TextAlign.center,
      ),
      actions: [
        TextButton(
          onPressed: () {
            AppUpdate.dismiss(release.latestBuild);
            Navigator.pop(ctx);
          },
          child: const Text('بعدين'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _purple),
          onPressed: () {
            Navigator.pop(ctx);
            _openDownload(release.apkUrl);
          },
          icon: const Icon(Icons.download_rounded),
          label: const Text('حدّث دلوقتي'),
        ),
      ],
    ),
  );
}

/// صفحة الأدمن: «إصدار التطبيق» — رقم أحدث نسخة، أقل نسخة مسموحة، ورابط الـ APK.
class AppReleasePage extends StatefulWidget {
  /// جوه تبويبات الأدمن (بالقائمة والجرس بدل زرار الرجوع).
  final bool embedded;
  const AppReleasePage({super.key, this.embedded = false});

  @override
  State<AppReleasePage> createState() => _AppReleasePageState();
}

class _AppReleasePageState extends State<AppReleasePage> {
  final _version = TextEditingController();
  final _latest = TextEditingController();
  final _min = TextEditingController();
  final _url = TextEditingController();
  final _notes = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String _myVersion = '';
  int _myBuild = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = await AppUpdate.currentVersion();
    AppRelease? release;
    try {
      release = await AppUpdate.load();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _myVersion = mine.version;
      _myBuild = mine.build;
      _version.text = release?.latestVersion ?? mine.version;
      _latest.text = '${release?.latestBuild ?? mine.build}';
      _min.text = '${release?.minBuild ?? 0}';
      _url.text = release?.apkUrl ?? '';
      _notes.text = release?.notes ?? '';
      _loading = false;
    });
  }

  Future<void> _save() async {
    final latest = int.tryParse(_latest.text.trim());
    final min = int.tryParse(_min.text.trim());
    final url = _url.text.trim();
    String? error;
    if (latest == null || min == null) {
      error = 'رقم النسخة لازم يكون رقم صحيح (زي 4)';
    } else if (min > latest) {
      error = 'أقل نسخة مسموحة مينفعش تبقى أكبر من أحدث نسخة';
    } else if (latest > 0 && !(url.startsWith('http://') || url.startsWith('https://'))) {
      error = 'حط رابط التحميل (بيبدأ بـ https://)';
    }
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final minB = min!;
    final latestB = latest!;
    if (minB > _myBuild) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تأكيد'),
          content: Text(
              'أقل نسخة مسموحة ($minB) أكبر من النسخة اللي على موبايلك ($_myBuild).\n'
              'يعني الموبايل ده كمان هيتقفل لحد ما يحدّث. متأكد؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('أيوه احفظ')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _saving = true);
    try {
      await AppUpdate.save(AppRelease(
        minBuild: minB,
        latestBuild: latestB,
        latestVersion: _version.text.trim(),
        apkUrl: url,
        notes: _notes.text.trim(),
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اتحفظ ✓ — هيوصل لكل الموبايلات أول ما يفتحوا التطبيق')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر الحفظ (اتأكد من قواعد Firestore لـ app_config): $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _dec(String label, String hint, IconData icon) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: _purple),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: widget.embedded
          ? AdminUi.appBar(context, 'إصدار التطبيق')
          : AppBar(
              backgroundColor: _purple,
              foregroundColor: Colors.white,
              centerTitle: true,
              title: const Text('إصدار التطبيق'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : ListView(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 30.h),
              children: [
                Container(
                  padding: EdgeInsets.all(14.r),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1ECFA),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                  child: Text(
                    'النسخة اللي على موبايلك: $_myVersion (رقم $_myBuild)\n\n'
                    'رقم النسخة = الرقم اللي بعد + في pubspec.yaml\n'
                    'مثال: version: 1.3.0+4 → الاسم 1.3.0 والرقم 4',
                    style: TextStyle(fontSize: 12.5.sp, height: 1.6, color: _ink),
                  ),
                ),
                SizedBox(height: 14.h),
                TextField(
                  controller: _version,
                  decoration: _dec('اسم أحدث نسخة', 'مثال: 1.3.0', Icons.label_rounded),
                ),
                SizedBox(height: 10.h),
                TextField(
                  controller: _latest,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _dec('رقم أحدث نسخة', 'مثال: 4 — اللي أقل منه يشوف «فيه تحديث»',
                      Icons.new_releases_rounded),
                ),
                SizedBox(height: 10.h),
                TextField(
                  controller: _min,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _dec('أقل نسخة مسموحة', 'اللي أقل منه يتقفل لحد ما يحدّث (0 = محدش)',
                      Icons.block_rounded),
                ),
                SizedBox(height: 10.h),
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: _dec('رابط تحميل الـ APK', 'رابط Google Drive', Icons.link_rounded),
                ),
                SizedBox(height: 10.h),
                TextField(
                  controller: _notes,
                  minLines: 3,
                  maxLines: 6,
                  decoration: _dec('إيه الجديد؟', 'سطرين بالمميزات أو الإصلاحات', Icons.notes_rounded),
                ),
                SizedBox(height: 16.h),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _purple,
                    minimumSize: Size.fromHeight(50.h),
                  ),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? SizedBox(
                          width: 18.r,
                          height: 18.r,
                          child: const CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save_rounded),
                  label: const Text('حفظ'),
                ),
                SizedBox(height: 10.h),
                OutlinedButton.icon(
                  onPressed: () => _openDownload(_url.text.trim()),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('جرّب رابط التحميل'),
                ),
              ],
            ),
    );
  }
}
