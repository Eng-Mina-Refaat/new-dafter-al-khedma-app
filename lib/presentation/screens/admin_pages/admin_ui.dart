import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/presentation/reusable_widget/notification_bell.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// عناصر مشتركة لصفحات الأدمن.
class AdminUi {
  AdminUi._();

  static const Color purple = Color(0xFF7552C8);
  static const Color purpleDark = Color(0xFF5740A0);
  static const Color ink = Color(0xFF302942);
  static const Color green = Color(0xFF548B2A);
  static const Color red = Color(0xFFC94B55);
  static const Color orange = Color(0xFFD08A1E);
  static const Color background = Color(0xFFF6F5FA);

  static String statusLabel(String status) => switch (status) {
        'approved' => 'مقبول',
        'rejected' => 'مرفوض',
        _ => 'في الانتظار',
      };

  static Color statusColor(String status) => switch (status) {
        'approved' => green,
        'rejected' => red,
        _ => orange,
      };

  static String formatDate(DateTime d) =>
      '${d.day}/${d.month}/${d.year}';

  static Future<void> logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: purple),
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حساب الأدمن؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await context.read<UserCubit>().logoutUser();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  static PreferredSizeWidget appBar(BuildContext context, String title,
      {List<Widget> actions = const []}) {
    return AppBar(
      backgroundColor: purple,
      foregroundColor: Colors.white,
      centerTitle: true,
      automaticallyImplyLeading: false,
      title: Text(title,
          style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: Colors.white)),
      actions: [
        ...actions,
        const AppearanceButton(),
        // جرس إشعارات الأدمن (خادم جديد مستني الموافقة وغيره)
        const NotificationBell(
          audiences: [NotificationAudience.admins],
          color: Colors.white,
        ),
        IconButton(
          tooltip: 'تسجيل الخروج',
          onPressed: () => logout(context),
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    );
  }

  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    Color color = red,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result == true;
  }

  static Widget searchField({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: ink),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded, color: purple),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
                icon: const Icon(Icons.close_rounded),
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      ),
    );
  }

  static Widget filterChip(String label, bool selected, VoidCallback onTap, {int? count}) {
    return ChoiceChip(
      label: Text(count == null ? label : '$label ($count)'),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: const Color(0xFFEDE7FA),
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? const Color(0xFF6040AD) : Colors.black87,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12.sp,
      ),
      side: BorderSide(color: selected ? const Color(0xFFB8A8E0) : const Color(0xFFE8E4EF)),
    );
  }

  static Widget emptyState(IconData icon, String text) => Center(
        child: Padding(
          padding: EdgeInsets.all(30.r),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52.sp, color: purple.withOpacity(.4)),
            SizedBox(height: 12.h),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54, fontSize: 14.sp, fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  static Widget headerCard({
    required IconData icon,
    required String title,
    required List<({String label, String value})> metrics,
  }) {
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [purple, purpleDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: Colors.white, size: 24.sp),
          SizedBox(width: 9.w),
          Text(title, style: TextStyle(color: Colors.white, fontSize: 16.sp, fontWeight: FontWeight.w800)),
        ]),
        SizedBox(height: 14.h),
        Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) Container(width: 1, height: 34.h, color: Colors.white24),
              Expanded(
                child: Column(children: [
                  Text(metrics[i].value,
                      style: TextStyle(color: Colors.white, fontSize: 19.sp, fontWeight: FontWeight.w900)),
                  Text(metrics[i].label,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 10.5.sp)),
                ]),
              ),
            ],
          ],
        ),
      ]),
    );
  }
}
