import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/presentation/screens/admin_pages/all_classes_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/user_approval_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/users_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/makhdoms_activity_page.dart';
import 'package:absence_management/presentation/screens/admin_pages/audit_log_page.dart';
import 'package:flutter/material.dart';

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
        0 => const UserApprovalScreen(),
        1 => const AllClassesPage(),
        2 => const UsersPage(),
        3 => const MakhdomsActivityPage(),
        _ => const AuditLogPage(),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      body: KeyedSubtree(key: ValueKey(_selectedIndex), child: _page(_selectedIndex)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        backgroundColor: AppColors.bg(Colors.white),
        indicatorColor: const Color(0xFFEDE7FA),
        elevation: 3,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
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
            label: 'المستخدمين',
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
        ],
      ),
    );
  }
}
