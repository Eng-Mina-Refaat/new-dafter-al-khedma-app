import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/presentation/screens/admin_pages/all_classes_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/user_approval_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/users_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/makhdoms_activity_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/audit_log_page.dart';
import 'package:absence_management/presentation/screens/access/churches_page.dart';
import 'package:absence_management/presentation/screens/update/update_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// الصفحة الرئيسية للأدمن: طلبات التسجيل، كل الفصول، المستخدمين.
class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  int _selectedIndex = 0;

  // كل تبويب بيتعمل من جديد لما تفتحه علشان يجيب أحدث بيانات
  Widget _page(int index) => switch (index) {
        0 => const ChurchesPage(embedded: true),
        1 => const UserApprovalScreen(),
        2 => const AllClassesPage(),
        3 => const UsersPage(),
        4 => const MakhdomsActivityPage(),
        5 => const AuditLogPage(),
        _ => const AppReleasePage(embedded: true),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      body: KeyedSubtree(key: ValueKey(_selectedIndex), child: _page(_selectedIndex)),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700),
          ),
        ),
        child: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        backgroundColor: AppColors.bg(Colors.white),
        indicatorColor: const Color(0xFFEDE7FA),
        elevation: 3,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.church_outlined),
            selectedIcon: Icon(Icons.church_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'الكنايس',
          ),
          NavigationDestination(
            icon: Icon(Icons.how_to_reg_outlined),
            selectedIcon: Icon(Icons.how_to_reg_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'الطلبات',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'الفصول',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_alt_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'الخدام',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'المخدومين',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'السجل',
          ),
          NavigationDestination(
            icon: Icon(Icons.system_update_outlined),
            selectedIcon: Icon(Icons.system_update_rounded, color: AppColors.fg(Color(0xFF6040AD))),
            label: 'التحديث',
          ),
        ],
      ),
      ),
    );
  }
}
