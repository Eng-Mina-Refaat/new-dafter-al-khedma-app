import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/page5/global_student_search_page.dart';
import 'package:absence_management/presentation/screens/page5/meeting_dashboard_page.dart';
import 'package:absence_management/presentation/reusable_widget/manage_cards_dialog.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:absence_management/presentation/screens/admin_pages/class_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// كل الفصول في التطبيق (للأدمن) مجمعة حسب الكنيسة.
class AllClassesPage extends StatefulWidget {
  const AllClassesPage({super.key});

  @override
  State<AllClassesPage> createState() => _AllClassesPageState();
}

class _AllClassesPageState extends State<AllClassesPage> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  final Map<String, Future<int>> _counts = {};

  @override
  void initState() {
    super.initState();
    context.read<ClassCubit>().fetchClasses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<int> _count(String classId) =>
      _counts.putIfAbsent(classId, () => StudentRepository().countStudents(classId));

  void _openGlobalStudentSearch() {
    final state = context.read<ClassCubit>().state;
    if (state is! ClassLoaded) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GlobalStudentSearchPage(classes: state.classes),
    ));
  }

  Future<void> _refresh() async {
    _counts.clear();
    await context.read<ClassCubit>().fetchClasses();
  }

  Future<void> _delete(ClassModel classModel) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'حذف فصل',
      message:
          'هل أنت متأكد من حذف فصل ${classModel.shortName} (${classModel.churchName})؟\n'
          'هيتم حذف كل المخدومين من Firestore ومن Authentication. لا يمكن التراجع.',
      action: 'حذف',
    );
    if (!ok || !mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final result = await context.read<ClassCubit>().deleteClass(classModel.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      final failed = result['authFailed'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failed > 0
                ? 'تم حذف الفصل و${result['firestoreDeleted']} مخدوم (تعذر حذف $failed حساب Auth)'
                : 'تم حذف الفصل و${result['firestoreDeleted']} مخدوم بالكامل',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل الحذف: $e')),
      );
    }
  }

  Future<void> _editCode(ClassModel classModel, {required bool admin}) async {
    final controller = TextEditingController(text: admin ? classModel.adminCode : classModel.classCode);
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(admin ? 'تعديل كود أمين الاجتماع' : 'تعديل كود الفصل'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (admin)
            const Text('الكود هيتغير لكل الفصول اللي ليها نفس كود الأمين.',
                style: TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            autofocus: true,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AdminUi.ink, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(hintText: 'الكود الجديد'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    final cubit = context.read<ClassCubit>();
    if (!admin && code != classModel.classCode && await cubit.isCodeExists(code)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('الكود ده مستخدم لفصل تاني')));
      return;
    }
    if (admin) {
      await cubit.updateAdminCode(classModel, code);
    } else {
      await cubit.updateClassCode(classModel, code);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الكود')));
    await _refresh();
  }

  Future<void> _manageCards(ClassModel classModel) async {
    final result = await showManageCardsDialog(context, classModel);
    if (result == null || !mounted) return;
    try {
      await ClassRepository().updateCards(classModel.id, result.options, result.cardPoints);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حفظ الكروت والنقاط')));
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر حفظ الكروت: $e')));
    }
  }

  void _open(ClassModel classModel) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClassDetailsPage(classId: classModel.id, className: classModel.className),
      ),
    ).then((_) {
      if (!mounted) return;
      _counts.remove(classModel.id);
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminUi.background,
      appBar: AdminUi.appBar(context, 'كل الفصول', actions: [
        // لوحة المتابعة لكل الفصول: الحضور والفصول اللي ماسجلتش والافتقاد
        IconButton(
          tooltip: 'لوحة المتابعة',
          icon: const Icon(Icons.dashboard_rounded),
          onPressed: () {
            final state = context.read<ClassCubit>().state;
            if (state is! ClassLoaded || state.classes.isEmpty) return;
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => MeetingDashboardPage(classes: state.classes),
            ));
          },
        ),
        IconButton(tooltip: 'تحديث', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: BlocBuilder<ClassCubit, ClassState>(
        builder: (context, state) {
          if (state is ClassLoading) {
            return const Center(child: CircularProgressIndicator(color: AdminUi.purple));
          }
          if (state is ClassError) {
            return AdminUi.emptyState(Icons.error_outline_rounded, state.message);
          }
          if (state is! ClassLoaded) {
            return AdminUi.emptyState(Icons.school_outlined, 'لا توجد بيانات');
          }
          final all = state.classes;
          final query = _search.trim().toLowerCase();
          final visible = all.where((c) {
            if (query.isEmpty) return true;
            return [c.churchName, c.className, c.shortName, c.classCode, c.adminCode]
                .any((v) => v.toLowerCase().contains(query));
          }).toList();

          // تجميع حسب الكنيسة
          final byChurch = <String, List<ClassModel>>{};
          for (final c in visible) {
            byChurch.putIfAbsent(c.churchName.isEmpty ? 'بدون اسم كنيسة' : c.churchName, () => []).add(c);
          }
          final churches = byChurch.keys.toList()..sort();
          for (final list in byChurch.values) {
            list.sort((a, b) {
              final byName = a.className.compareTo(b.className);
              return byName != 0 ? byName : a.shortName.compareTo(b.shortName);
            });
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 24.h),
              children: [
                AdminUi.headerCard(
                  icon: Icons.school_rounded,
                  title: 'الفصول المسجلة',
                  metrics: [
                    (label: 'فصل', value: '${all.length}'),
                    (label: 'كنيسة', value: '${all.map((c) => c.churchName).toSet().length}'),
                    (label: 'أمين اجتماع', value: '${all.map((c) => c.adminCode).where((c) => c.isNotEmpty).toSet().length}'),
                  ],
                ),
                SizedBox(height: 12.h),
                _globalSearchButton(),
                SizedBox(height: 12.h),
                AdminUi.searchField(
                  controller: _searchController,
                  hint: 'ابحث بالكنيسة أو الفصل أو الكود',
                  onChanged: (v) => setState(() => _search = v),
                ),
                SizedBox(height: 12.h),
                if (visible.isEmpty)
                  AdminUi.emptyState(Icons.search_off_rounded, 'لا توجد فصول مطابقة')
                else
                  for (final church in churches) ...[
                    Padding(
                      padding: EdgeInsets.only(bottom: 8.h, top: 4.h),
                      child: Row(children: [
                        Icon(Icons.church_rounded, color: AdminUi.purple, size: 18.sp),
                        SizedBox(width: 6.w),
                        Expanded(
                          child: Text(church,
                              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AdminUi.ink)),
                        ),
                        Text('${byChurch[church]!.length} فصل',
                            style: TextStyle(fontSize: 11.sp, color: Colors.black45)),
                      ]),
                    ),
                    ...byChurch[church]!.map(_classCard),
                    SizedBox(height: 6.h),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// زرار البحث العالمي عن مخدوم: واضح ومعمول كبطاقة كاملة بدل قائمة مخفية.
  Widget _globalSearchButton() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7552C8), Color(0xFF9B7BE0)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18.r),
        boxShadow: [
          BoxShadow(
            color: AdminUi.purple.withOpacity(.28),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18.r),
          onTap: _openGlobalStudentSearch,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
            child: Row(children: [
              Container(
                width: 44.r,
                height: 44.r,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.18),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Icon(Icons.travel_explore_rounded, color: Colors.white, size: 25.sp),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('بحث عالمي عن مخدوم',
                      style: TextStyle(color: Colors.white, fontSize: 15.sp, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2.h),
                  Text('بالاسم أو الكود أو رقم الهاتف في كل الفصول',
                      style: TextStyle(color: Colors.white.withOpacity(.82), fontSize: 11.sp)),
                ]),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: Colors.white.withOpacity(.9), size: 16.sp),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _classCard(ClassModel c) {
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: const Color(0xFFECE8F4)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17.r),
        onTap: () => _open(c),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12.w, 11.h, 4.w, 11.h),
          child: Row(children: [
            Container(
              width: 44.r,
              height: 44.r,
              decoration: BoxDecoration(
                color: AdminUi.purple.withOpacity(.10),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Icon(Icons.groups_rounded, color: AdminUi.purple, size: 23.sp),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${c.className} - ${c.shortName}',
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AdminUi.ink)),
                SizedBox(height: 5.h),
                Wrap(spacing: 5.w, runSpacing: 5.h, children: [
                  FutureBuilder<int>(
                    future: _count(c.id),
                    builder: (context, snapshot) => _pill(
                      Icons.person_rounded,
                      snapshot.hasData ? '${snapshot.data} مخدوم' : '...',
                      AdminUi.green,
                    ),
                  ),
                  _pill(Icons.key_rounded, 'فصل: ${c.classCode}', AdminUi.purple),
                  if (c.adminCode.isNotEmpty) _pill(Icons.admin_panel_settings_rounded, 'أمين: ${c.adminCode}', const Color(0xFF3D7BD9)),
                  _pill(Icons.event_rounded, c.meetingDay, const Color(0xFF536477)),
                ]),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'خيارات',
              icon: const Icon(Icons.more_vert_rounded, color: Colors.black45),
              onSelected: (value) {
                switch (value) {
                  case 'open':
                    _open(c);
                  case 'cards':
                    _manageCards(c);
                  case 'class':
                    _editCode(c, admin: false);
                  case 'admin':
                    _editCode(c, admin: true);
                  case 'delete':
                    _delete(c);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: ListTile(leading: Icon(Icons.groups_rounded), title: Text('المخدومين'), contentPadding: EdgeInsets.zero)),
                PopupMenuItem(value: 'cards', child: ListTile(leading: Icon(Icons.style_rounded), title: Text('الكروت والنقاط'), contentPadding: EdgeInsets.zero)),
                PopupMenuItem(value: 'class', child: ListTile(leading: Icon(Icons.vpn_key_rounded), title: Text('تعديل كود الفصل'), contentPadding: EdgeInsets.zero)),
                PopupMenuItem(value: 'admin', child: ListTile(leading: Icon(Icons.admin_panel_settings_rounded), title: Text('تعديل كود الأمين'), contentPadding: EdgeInsets.zero)),
                PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline_rounded, color: Colors.red), title: Text('حذف الفصل'), contentPadding: EdgeInsets.zero)),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
        decoration: BoxDecoration(color: color.withOpacity(.09), borderRadius: BorderRadius.circular(8.r)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12.sp, color: color),
          SizedBox(width: 3.w),
          Text(label, style: TextStyle(fontSize: 10.5.sp, color: color, fontWeight: FontWeight.w700)),
        ]),
      );
}
