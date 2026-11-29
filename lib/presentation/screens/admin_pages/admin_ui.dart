import 'package:absence_management/core/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/presentation/screens/update/update_pages.dart';
import 'package:absence_management/presentation/screens/access/churches_page.dart';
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
        icon: Icon(Icons.logout_rounded, color: AppColors.fg(purple)),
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

  /// شريط أعلى صفحات الأدمن:
  /// - فوق: العنوان + جرس الإشعارات + قائمة (المظهر / تسجيل الخروج) بأسماء واضحة.
  /// - تحت العنوان: أدوات الصفحة كزراير مكتوب عليها بتعمل إيه ([actions]).
  ///   استخدم [tool] أو [toolLabel] علشان تعمل الزراير دي.
  static PreferredSizeWidget appBar(BuildContext context, String title,
      {List<Widget> actions = const []}) {
    return AppBar(
      backgroundColor: AppColors.bg(purple),
      foregroundColor: AppColors.fg(Colors.white),
      centerTitle: true,
      automaticallyImplyLeading: false,
      title: Text(title,
          style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
      leading: PopupMenuButton<String>(
        tooltip: 'القائمة',
        icon: Icon(Icons.menu_rounded, color: AppColors.fg(Colors.white)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
        onSelected: (value) {
          if (value == 'appearance') showAppearanceSheet(context);
          if (value == 'release') {
            Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AppReleasePage()));
          }
          if (value == 'churches') {
            Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ChurchesPage()));
          }
          if (value == 'logout') logout(context);
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'churches',
            child: Row(children: [
              Icon(Icons.church_rounded, color: AppColors.fg(purple)),
              SizedBox(width: 10.w),
              const Text('الكنايس والاجتماعات والصلاحيات'),
            ]),
          ),
          PopupMenuItem(
            value: 'release',
            child: Row(children: [
              Icon(Icons.system_update_rounded, color: AppColors.fg(purple)),
              SizedBox(width: 10.w),
              const Text('إصدار التطبيق (التحديثات)'),
            ]),
          ),
          PopupMenuItem(
            value: 'appearance',
            child: Row(children: [
              Icon(Icons.text_fields_rounded, color: AppColors.fg(purple)),
              SizedBox(width: 10.w),
              const Text('المظهر وحجم الخط'),
            ]),
          ),
          PopupMenuItem(
            value: 'logout',
            child: Row(children: [
              Icon(Icons.logout_rounded, color: AppColors.fg(red)),
              SizedBox(width: 10.w),
              Text('تسجيل الخروج', style: TextStyle(color: AppColors.fg(red))),
            ]),
          ),
        ],
      ),
      actions: [
        // جرس إشعارات الأدمن (خادم جديد مستني الموافقة وغيره)
        NotificationBell(
          audiences: [
            NotificationAudience.admins,
            if (FirebaseAuth.instance.currentUser != null)
              NotificationAudience.servant(FirebaseAuth.instance.currentUser!.uid),
          ],
          color: Colors.white,
        ),
      ],
      bottom: actions.isEmpty
          ? null
          : PreferredSize(
              preferredSize: Size.fromHeight(48.h),
              child: Container(
                height: 48.h,
                alignment: AlignmentDirectional.centerStart,
                padding: EdgeInsets.symmetric(horizontal: 10.w),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final a in actions) ...[a, SizedBox(width: 7.w)],
                  ]),
                ),
              ),
            ),
    );
  }

  /// زرار أداة مكتوب عليه بيعمل إيه (للشريط اللي تحت عنوان صفحات الأدمن).
  static Widget tool(IconData icon, String label, VoidCallback? onTap) =>
      Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Material(
          color: AppColors.bg(Colors.white.withOpacity(.16)),
          borderRadius: BorderRadius.circular(20.r),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20.r),
            child: toolLabel(icon, label),
          ),
        ),
      );

  /// شكل زرار الأداة (للاستخدام جوه PopupMenuButton مثلًا).
  static Widget toolLabel(IconData icon, String label) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 17.sp),
          SizedBox(width: 5.w),
          Text(label,
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700)),
        ]),
      );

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
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(color)),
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
      style: TextStyle(color: AppColors.fg(ink)),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(Icons.search_rounded, color: AppColors.fg(purple)),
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
      selectedColor: AppColors.bg(const Color(0xFFEDE7FA)),
      backgroundColor: AppColors.bg(Colors.white),
      labelStyle: TextStyle(
        color: AppColors.fg(selected ? const Color(0xFF6040AD) : Colors.black87),
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12.sp,
      ),
      side: BorderSide(color: AppColors.line(selected ? const Color(0xFFB8A8E0) : const Color(0xFFE8E4EF))),
    );
  }

  static Widget emptyState(IconData icon, String text) => Center(
        child: Padding(
          padding: EdgeInsets.all(30.r),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52.sp, color: AppColors.fg(purple.withOpacity(.4))),
            SizedBox(height: 12.h),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 14.sp, fontWeight: FontWeight.w600)),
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
        gradient: LinearGradient(
          colors: AppColors.grad([purple, purpleDark]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 24.sp),
          SizedBox(width: 9.w),
          Text(title, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 16.sp, fontWeight: FontWeight.w800)),
        ]),
        SizedBox(height: 14.h),
        Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) Container(width: 1, height: 34.h, color: AppColors.bg(Colors.white24)),
              Expanded(
                child: Column(children: [
                  Text(metrics[i].value,
                      style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 19.sp, fontWeight: FontWeight.w900)),
                  Text(metrics[i].label,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.5.sp)),
                ]),
              ),
            ],
          ],
        ),
      ]),
    );
  }
}
