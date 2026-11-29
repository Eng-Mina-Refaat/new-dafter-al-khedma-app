import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// ألوان صفحات الصلاحيات.
class AccessUi {
  AccessUi._();

  static const Color purple = Color(0xFF7552C8);
  static const Color ink = Color(0xFF302942);
  static const Color green = Color(0xFF548B2A);
  static const Color red = Color(0xFFC94B55);
  static const Color orange = Color(0xFFD08A1E);
  static const Color blue = Color(0xFF3D7BD9);
  static const Color background = Color(0xFFF6F5FA);

  static void snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String ok = 'تأكيد',
    Color color = purple,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(color)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return result == true;
  }

  static Future<void> info(BuildContext context, String title, String message) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      );

  static Widget card({required Widget child, EdgeInsetsGeometry? margin}) => Container(
        margin: margin ?? EdgeInsets.only(bottom: 12.h),
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        ),
        child: child,
      );

  static Widget sourceChip(String source) {
    final label = AccessSource.label(source);
    if (label.isEmpty) return const SizedBox.shrink();
    final color = switch (source) {
      AccessSource.legacy => orange,
      AccessSource.creator => blue,
      AccessSource.request => green,
      _ => purple,
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.bg(color.withOpacity(.12)),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: AppColors.fg(color))),
    );
  }

  /// سطر خادم: الاسم + التليفون + مصدر الصلاحية + زرار شيل.
  static Widget servantRow({
    required String name,
    required String phone,
    required String source,
    VoidCallback? onRemove,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Row(children: [
        CircleAvatar(
          radius: 15.r,
          backgroundColor: AppColors.bg(purple.withOpacity(.12)),
          child: Icon(Icons.person_rounded, size: 17.sp, color: AppColors.fg(purple)),
        ),
        SizedBox(width: 9.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name.isEmpty ? 'خادم' : name,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.fg(ink))),
            Row(children: [
              if (phone.isNotEmpty)
                Text(phone, style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              if (phone.isNotEmpty) SizedBox(width: 6.w),
              sourceChip(source),
            ]),
          ]),
        ),
        if (onRemove != null)
          IconButton(
            tooltip: 'شيل الصلاحية',
            onPressed: onRemove,
            icon: Icon(Icons.person_remove_alt_1_rounded, color: AppColors.fg(red), size: 20.sp),
          ),
      ]),
    );
  }
}

/// بحث عن خادم برقم التليفون أو الإيميل علشان نضيفه.
Future<ServantLookup?> showServantPicker(BuildContext context, {required String title}) {
  return showDialog<ServantLookup>(
    context: context,
    builder: (_) => _ServantPickerDialog(title: title),
  );
}

class _ServantPickerDialog extends StatefulWidget {
  final String title;
  const _ServantPickerDialog({required this.title});

  @override
  State<_ServantPickerDialog> createState() => _ServantPickerDialogState();
}

class _ServantPickerDialogState extends State<_ServantPickerDialog> {
  final TextEditingController _controller = TextEditingController();
  List<ServantLookup>? _results;
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_controller.text.trim().isEmpty) return;
    setState(() => _loading = true);
    final r = await AccessRepository().findServants(_controller.text);
    if (!mounted) return;
    setState(() {
      _results = r;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340.w,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'رقم التليفون أو الإيميل',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.arrow_forward_rounded)),
            ),
          ),
          SizedBox(height: 6.h),
          Text('لازم يكون عامل حساب في التطبيق والأدمن وافق عليه.',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
          SizedBox(height: 10.h),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (!_loading && results != null && results.isEmpty)
            Text('مفيش خادم متوافق عليه بالرقم أو الإيميل ده.',
                style: TextStyle(color: AppColors.fg(AccessUi.red), fontSize: 12.sp)),
          if (!_loading && results != null)
            for (final s in results)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_rounded),
                title: Text(s.name.isEmpty ? s.email : s.name),
                subtitle: Text([s.phone, s.email].where((e) => e.isNotEmpty).join(' • ')),
                trailing: FilledButton(
                  onPressed: () => Navigator.pop(context, s),
                  child: const Text('اختار'),
                ),
              ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء'))],
    );
  }
}

/// اختيار اجتماع من قايمة.
Future<ChurchMeeting?> showMeetingPicker(
  BuildContext context, {
  required String title,
  required List<ChurchMeeting> meetings,
}) {
  return showDialog<ChurchMeeting>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 340.w,
        height: 380.h,
        child: meetings.isEmpty
            ? const Center(child: Text('مفيش اجتماعات متسجلة'))
            : ListView(children: [
                for (final m in meetings)
                  ListTile(
                    leading: const Icon(Icons.account_tree_rounded),
                    title: Text('اجتماع ${m.name}'),
                    subtitle: Text('${m.churchName} • الكود ${m.adminCode}'),
                    onTap: () => Navigator.pop(ctx, m),
                  ),
              ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))],
    ),
  );
}
