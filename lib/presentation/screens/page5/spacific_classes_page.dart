// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/access_watcher.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/presentation/reusable_widget/notification_bell.dart';
import 'package:absence_management/presentation/screens/access/access_management_page.dart';
import 'package:absence_management/presentation/screens/access/access_requests_page.dart';
import 'package:absence_management/presentation/screens/page2/home_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/screens/admin_pages/class_details_page.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/reusable_widget/manage_cards_dialog.dart';
import 'package:absence_management/presentation/screens/page0/splash_page.dart';
import 'package:absence_management/presentation/screens/page5/registration_tracking_page.dart';
import 'package:absence_management/presentation/screens/page5/meeting_dashboard_page.dart';
import 'package:absence_management/presentation/screens/page5/meeting_stats_page.dart';
import 'package:absence_management/presentation/screens/page5/meeting_reports_page.dart';
import 'package:absence_management/presentation/screens/page5/global_student_search_page.dart';
import 'package:absence_management/data/services/meeting_export_service.dart';
import 'package:absence_management/presentation/screens/admin_pages/audit_log_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// صفحة "جميع الفصول" لأمين الاجتماع (الدخول بكود أمين الاجتماع).
class SpacificClassesPage extends StatefulWidget {
  final String adminCode;
  const SpacificClassesPage({
    super.key,
    required this.adminCode,
  });

  @override
  State<SpacificClassesPage> createState() => _SpacificClassesPageState();
}

class _SpacificClassesPageState extends State<SpacificClassesPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _purpleDark = Color(0xFF5740A0);
  static const Color _green = Color(0xFF82AD2E);
  static const Color _ink = Color(0xFF302942);
  static const Color _red = Color(0xFFC94B55);

  Set<String> expandedItems = {};
  final Map<String, Future<List<StudentModel>>> _studentsByClass = {};

  Future<List<StudentModel>> _loadClassStudents(String classId) =>
      _studentsByClass.putIfAbsent(
          classId, () => StudentRepository().getStudents(classId));

  /// الأدمن بس اللي يقدر يغيّر كود الاجتماع (الصلاحيات مربوطة بيه).
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    context.read<ClassCubit>().fetchClassesByAdminCode(widget.adminCode);
    AccessRepository().isCurrentUserAdmin().then((v) {
      if (mounted && v) setState(() => _isAdmin = true);
    });
    // أمين الاجتماع: لو الأدمن شاله أو مسح الاجتماع وهو جواه، يطلع برسالة
    AccessWatcher.forMeeting(widget.adminCode, _onAccessLost).then((w) {
      if (mounted) {
        _accessWatcher = w;
      } else {
        w?.dispose();
      }
    });
  }

  AccessWatcher? _accessWatcher;

  @override
  void dispose() {
    _accessWatcher?.dispose();
    super.dispose();
  }

  Future<void> _onAccessLost() async {
    if (!mounted) return;
    await SavedAccess.clear();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline_rounded),
        title: const Text('مابقاش ليك صلاحية'),
        content: const Text('صلاحيتك كأمين للاجتماع ده اتشالت أو الاجتماع اتمسح.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashPage(autoOpen: false)),
      (route) => false,
    );
  }

  /// بيانات الاجتماع (من سجل الكنايس، ولو لسه مش متجهز من أول فصل).
  Future<ChurchMeeting?> _meeting(List<ClassModel> classes) =>
      AccessRepository().resolveMeeting(widget.adminCode,
          sample: classes.isEmpty ? null : classes.first);

  Future<void> _openAccess(List<ClassModel> classes) async {
    final m = await _meeting(classes);
    if (!mounted) return;
    if (m == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('الاجتماع ده لسه مش متسجل — الأدمن يعمل «تجهيز البيانات القديمة» الأول')));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AccessManagementPage(meeting: m, isAdmin: _isAdmin),
    ));
  }

  void _openRequests() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AccessRequestsPage(adminCodes: [widget.adminCode], isAdmin: _isAdmin),
    ));
  }

  Future<void> _addClass(List<ClassModel> classes) async {
    final m = await _meeting(classes);
    if (!mounted) return;
    if (m == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('الاجتماع ده لسه مش متسجل — الأدمن يعمل «تجهيز البيانات القديمة» الأول')));
      return;
    }
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => HomePage(meeting: m)),
    );
    if (added == true && mounted) await _refresh();
  }

  Future<void> _refresh() async {
    _studentsByClass.clear();
    await context.read<ClassCubit>().fetchClassesByAdminCode(widget.adminCode);
  }

  void _toggleExpanded(String classId) {
    setState(() {
      if (expandedItems.contains(classId)) {
        expandedItems.remove(classId);
      } else {
        expandedItems.add(classId);
      }
    });
  }

  Future<void> deleteClass(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          icon: Icon(Icons.delete_forever_rounded, color: AppColors.fg(_red)),
          title: const Text('حذف فصل'),
          content: Text(
            'هل انت متأكد من حذف الفصل؟\n'
            'هيتم حذف كل المخدومين من قاعدة البيانات ومن حسابات الدخول. لا يمكن التراجع.',
            style: TextStyle(color: AppColors.fg(_red), fontWeight: FontWeight.bold),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('لا', style: TextStyle(color: AppColors.fg(Colors.black87))),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.bg(_red)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('نعم، احذف'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final result = await context.read<ClassCubit>().deleteClass(id);
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      final authMsg = (result['authFailed'] ?? 0) > 0
          ? ' (تعذر حذف ${result['authFailed']} حساب دخول — ممكن يكونوا غيّروا الباسورد)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حذف الفصل و${result['firestoreDeleted'] ?? 0} مخدوم$authMsg',
          ),
        ),
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل حذف الفصل: $e')),
      );
    }
  }

  void _codeDialog({
    required String title,
    required String message,
    required String hint,
    required String successMessage,
    required void Function(String code) onSave,
    String initial = '',
  }) {
    final TextEditingController codeController = TextEditingController(text: initial);
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message,
                  style: TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black54))),
              const SizedBox(height: 16),
              TextField(
                controller: codeController,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black87), fontWeight: FontWeight.bold),
                decoration: InputDecoration(hintText: hint),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final code = codeController.text.trim();
                if (code.isEmpty) return;
                onSave(code);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(successMessage)),
                );
                Navigator.of(dialogContext).pop();
                Future.delayed(const Duration(milliseconds: 800), () {
                  if (mounted) _refresh();
                });
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );
  }

  void updateClassCode(ClassModel classModel) => _codeDialog(
        title: 'تعديل كود الفصل',
        message: classModel.classCode.trim().isEmpty
            ? 'الفصل ده مالوش كود. اكتب كود جديد'
            : 'الكود الحالي: ${classModel.classCode.trim()}\nعدّله لو عايز تغيّره',
        initial: classModel.classCode.trim(),
        hint: 'أدخل كود الفصل الجديد',
        successMessage: 'تم تحديث كود الفصل بنجاح',
        onSave: (code) =>
            context.read<ClassCubit>().updateClassCode(classModel, code),
      );

  void updateAdminCode(ClassModel classModel) => _codeDialog(
        title: 'تعديل كود الأمين',
        message: 'الرجاء إدخال كود أمين الاجتماع الجديد',
        hint: 'أدخل كود الأمين الجديد',
        successMessage: 'تم تحديث كود امين الاجتماع بنجاح',
        onSave: (code) async {
          // كود الاجتماع اتغير لكل فصوله: نفتح الصفحة بالكود الجديد
          await context.read<ClassCubit>().updateAdminCode(classModel, code);
          if (!mounted) return;
          Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) => SpacificClassesPage(adminCode: code),
          ));
        },
      );

  /// إدارة كروت الفصل: تعديل النقاط، حذف كروت، وإضافة كروت جديدة.
  Future<void> _manageCards(ClassModel classModel) async {
    final result = await showManageCardsDialog(context, classModel);
    if (result == null || !mounted) return;
    try {
      await ClassRepository()
          .updateCards(classModel.id, result.options, result.cardPoints);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الكروت والنقاط بنجاح')),
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ الكروت: $e')),
      );
    }
  }

  Future<void> _resetClassPoints(ClassModel classModel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.restart_alt_rounded, color: AppColors.fg(Colors.orange.shade800)),
        title: Text('تصفير نقاط ${classModel.shortName}'),
        content: const Text(
            'هيتم مسح كل الكروت والنقاط وأسباب التحذير المسجلة لكل مخدومين الفصل. '
            'الخطوة دي مش ممكن التراجع عنها، فيفضل تعمل تصدير Excel من صفحة الفصل الأول.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(Colors.orange.shade800)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تصفير الكل'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final count = await StudentRepository().resetClassPoints(classModel.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تصفير نقاط $count مخدوم')),
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصفير النقاط: $e')),
      );
    }
  }


  void _openDashboard(List<ClassModel> classes) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MeetingDashboardPage(classes: classes),
    ));
  }

  void _openTracking(List<ClassModel> classes) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RegistrationTrackingPage(classes: classes),
    ));
  }

  void _openMeetingStats(List<ClassModel> classes) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MeetingStatsPage(classes: classes),
    ));
  }

  void _openReports(List<ClassModel> classes) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MeetingReportsPage(classes: classes),
    ));
  }


  void _openGlobalSearch(List<ClassModel> classes) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GlobalStudentSearchPage(classes: classes),
    ));
  }

  Future<void> _exportMeeting(List<ClassModel> classes) async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري تجهيز ملف الاجتماع بالكامل...')),
      );
      // التصدير لازم يبقى بأحدث بيانات، فنتجاهل الكاش.
      final data = await StudentRepository()
          .getStudentsForClasses(classes, forceRefresh: true);
      await MeetingExportService().exportMeeting(
        classes: classes,
        studentsByClass: data,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل تصدير الاجتماع: $e')),
      );
    }
  }

  void _openAuditLog() {
    final state = context.read<ClassCubit>().state;
    final ids = state is ClassLoaded ? state.classes.map((c) => c.id).toList() : <String>[];
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AuditLogPage(
        adminCode: widget.adminCode,
        classIds: ids,
        title: 'سجل عمليات الاجتماع',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        centerTitle: true,
        actions: [
          // طلبات الانضمام بتوصل لأمين الاجتماع هنا
          if (FirebaseAuth.instance.currentUser != null)
            NotificationBell(
              audiences: [NotificationAudience.servant(FirebaseAuth.instance.currentUser!.uid)],
              pushGroup: 'account',
              color: Colors.white,
            ),
          Padding(
            padding: EdgeInsetsDirectional.only(end: 6.w),
            child: TextButton.icon(
              onPressed: () async {
                await SavedAccess.clear();
                if (!context.mounted) return;
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const SplashPage(autoOpen: false)),
                  (route) => false,
                );
              },
              style: TextButton.styleFrom(
                foregroundColor: AppColors.fg(Colors.white),
                backgroundColor: AppColors.bg(Colors.white.withOpacity(.14)),
                padding: EdgeInsets.symmetric(horizontal: 10.w),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r)),
              ),
              icon: const Icon(Icons.logout_rounded, size: 19),
              label: Text('خروج',
                  style: TextStyle(
                      fontSize: 13.sp, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
        title: Text(
          'جميع الفصول',
          style: TextStyle(
              fontSize: 21.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.fg(Colors.white)),
        ),
      ),
      body: BlocBuilder<ClassCubit, ClassState>(
        builder: (context, state) {
          if (state is ClassLoading) {
            return const Center(child: CircularProgressIndicator());
          } else if (state is ClassLoaded) {
            final classes = List<ClassModel>.from(state.classes)
              ..sort((a, b) {
                final byName = a.className.compareTo(b.className);
                return byName != 0 ? byName : a.shortName.compareTo(b.shortName);
              });
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 28.h),
                children: [
                  _buildHeader(classes),
                  SizedBox(height: 12.h),
                  _buildToolsPanel(classes),
                  SizedBox(height: 14.h),
                  if (classes.isEmpty)
                    _emptyState()
                  else
                    ...classes.map(_buildClassCard),
                ],
              ),
            );
          } else if (state is ClassError) {
            return Center(child: Text(state.message));
          } else {
            return const Center(child: Text('لا توجد بيانات'));
          }
        },
      ),
    );
  }

  Widget _buildHeader(List<ClassModel> classes) {
    final churches = classes.map((c) => c.churchName).where((c) => c.isNotEmpty).toSet();
    return Container(
      padding: EdgeInsets.all(18.r),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.grad([_purple, _purpleDark]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
        boxShadow: [
          BoxShadow(color: _purple.withOpacity(.18), blurRadius: 16, offset: const Offset(0, 7)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: EdgeInsets.all(10.r),
              decoration: BoxDecoration(
                  color: AppColors.bg(Colors.white.withOpacity(.15)),
                  borderRadius: BorderRadius.circular(14.r)),
              child: Icon(Icons.account_tree_rounded, color: AppColors.fg(Colors.white), size: 24.sp),
            ),
            SizedBox(width: 11.w),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('متابعة فصول الاجتماع',
                    style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 17.sp, fontWeight: FontWeight.w800)),
                SizedBox(height: 3.h),
                Text(churches.isEmpty ? 'كود الأمين: ${widget.adminCode}' : churches.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp)),
              ]),
            ),
          ]),
          SizedBox(height: 14.h),
          Text('عدد الفصول: ${classes.length}',
              style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 13.sp, fontWeight: FontWeight.w700)),
          SizedBox(height: 4.h),
          Text('اضغط على الفصل علشان تفتحه، وتحت كل فصل زراير الكروت والأكواد والتصفير والحذف.',
              style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp, height: 1.5)),
        ],
      ),
    );
  }

  /// لوحة أدوات الاجتماع: كل أداة بأيقونة واسم ووصف قصير.
  Widget _buildToolsPanel(List<ClassModel> classes) {
    final disabled = classes.isEmpty;
    final tools = <({String label, String hint, IconData icon, Color color, VoidCallback? onTap})>[
      (
        label: 'المتابعة',
        hint: 'الحضور والافتقاد في نظرة',
        icon: Icons.dashboard_rounded,
        color: const Color(0xFF6A47BD),
        onTap: disabled ? null : () => _openDashboard(classes),
      ),
      (
        label: 'مين سجّل',
        hint: 'مين سجّل آخر اجتماع',
        icon: Icons.fact_check_rounded,
        color: _purple,
        onTap: disabled ? null : () => _openTracking(classes),
      ),
      (
        label: 'الإحصائيات',
        hint: 'ترتيب الفصول والنقاط',
        icon: Icons.bar_chart_rounded,
        color: const Color(0xFF3D7BD9),
        onTap: disabled ? null : () => _openMeetingStats(classes),
      ),
      (
        label: 'التقارير',
        hint: 'مقارنة شهرين والحضور',
        icon: Icons.analytics_rounded,
        color: _green,
        onTap: disabled ? null : () => _openReports(classes),
      ),
      (
        label: 'السجل',
        hint: 'مين عدّل إيه ومتى',
        icon: Icons.history_rounded,
        color: const Color(0xFFB7791F),
        onTap: _openAuditLog,
      ),
      (
        label: 'بحث',
        hint: 'في كل فصول الاجتماع',
        icon: Icons.person_search_rounded,
        color: const Color(0xFFD9558B),
        onTap: disabled ? null : () => _openGlobalSearch(classes),
      ),
      (
        label: 'Excel',
        hint: 'ملف الاجتماع كامل',
        icon: Icons.download_rounded,
        color: const Color(0xFF1E7B4F),
        onTap: disabled ? null : () => _exportMeeting(classes),
      ),
      (
        label: 'الصلاحيات',
        hint: 'مين خادم على أنهي فصل',
        icon: Icons.key_rounded,
        color: const Color(0xFF7552C8),
        onTap: () => _openAccess(classes),
      ),
      (
        label: 'الطلبات',
        hint: 'طلبات الانضمام بالكود',
        icon: Icons.how_to_reg_rounded,
        color: const Color(0xFFD08A1E),
        onTap: _openRequests,
      ),
      (
        label: 'فصل جديد',
        hint: 'إضافة فصل للاجتماع',
        icon: Icons.add_home_work_rounded,
        color: const Color(0xFF548B2A),
        onTap: () => _addClass(classes),
      ),
    ];
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('أدوات الاجتماع',
                style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(_ink))),
            const Spacer(),
            TextButton.icon(
              onPressed: _refresh,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.fg(_purple),
                padding: EdgeInsets.symmetric(horizontal: 8.w),
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(Icons.refresh_rounded, size: 17.sp),
              label: Text('تحديث',
                  style: TextStyle(
                      fontSize: 11.sp, fontWeight: FontWeight.bold)),
            ),
          ]),
          SizedBox(height: 8.h),
          // ارتفاع ثابت يكفي سطرين للاسم وسطرين للوصف علشان الاسم يظهر كامل.
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 7.w,
              mainAxisSpacing: 7.h,
              mainAxisExtent: 74.h,
            ),
            children: [for (final t in tools) _toolTile(t.label, t.hint, t.icon, t.color, t.onTap)],
          ),
        ],
      ),
    );
  }

  /// أداة صغيرة: أيقونة + اسم قصير (الوصف بيظهر لما تضغط ضغطة طويلة).
  Widget _toolTile(String label, String hint, IconData icon, Color color, VoidCallback? onTap) {
    return Tooltip(
      message: hint,
      child: Opacity(
        opacity: onTap == null ? .45 : 1,
        child: Material(
          color: AppColors.bg(color.withOpacity(.08)),
          borderRadius: BorderRadius.circular(14.r),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14.r),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: AppColors.fg(color), size: 23.sp),
                SizedBox(height: 5.h),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(_ink))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState() => Container(
        padding: EdgeInsets.symmetric(vertical: 36.h, horizontal: 18.w),
        decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(18.r)),
        child: Column(children: [
          Icon(Icons.meeting_room_outlined, size: 44.sp, color: AppColors.fg(_purple.withOpacity(.5))),
          SizedBox(height: 10.h),
          Text('لا توجد فصول مرتبطة بهذا الكود', style: TextStyle(color: AppColors.fg(Colors.black54))),
        ]),
      );

  void _openClass(ClassModel classItem) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ClassDetailsPage(
          classId: classItem.id,
          className: classItem.className,
        ),
      ),
    ).then((_) {
      if (!mounted) return;
      _studentsByClass.remove(classItem.id);
      context.read<ClassCubit>().fetchClassesByAdminCode(widget.adminCode);
    });
  }

  Widget _buildClassCard(ClassModel classItem) {
    final isExpanded = expandedItems.contains(classItem.id);
    final genderColor = switch (classItem.classGender.trim()) {
      'اولاد' => const Color(0xFF3D7BD9),
      'بنات' => const Color(0xFFD9558B),
      _ => _purple,
    };
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openClass(classItem),
            onLongPress: () => _toggleExpanded(classItem.id),
            child: Padding(
              padding: EdgeInsets.fromLTRB(14.w, 14.h, 8.w, 10.h),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48.r,
                    height: 48.r,
                    decoration: BoxDecoration(
                      color: AppColors.bg(genderColor.withOpacity(.12)),
                      borderRadius: BorderRadius.circular(15.r),
                    ),
                    child: Icon(Icons.groups_rounded, color: AppColors.fg(genderColor), size: 26.sp),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(classItem.shortName.isEmpty ? classItem.className : classItem.shortName,
                            style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                        SizedBox(height: 3.h),
                        Text(
                          [classItem.churchName, classItem.className]
                              .where((p) => p.trim().isNotEmpty)
                              .join(' • '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54)),
                        ),
                        SizedBox(height: 8.h),
                        Wrap(
                          spacing: 6.w,
                          runSpacing: 6.h,
                          children: [
                            _infoChip(Icons.key_rounded, 'كود الفصل: ${classItem.classCode}', _purple),
                            _infoChip(Icons.event_rounded, classItem.meetingDay, _green),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isExpanded ? 'إخفاء المخدومين' : 'عرض المخدومين',
                    onPressed: () => _toggleExpanded(classItem.id),
                    icon: AnimatedRotation(
                      turns: isExpanded ? .5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(Icons.expand_more_rounded, color: AppColors.fg(_purple)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          FutureBuilder<List<StudentModel>>(
            future: _loadClassStudents(classItem.id),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                  child: const LinearProgressIndicator(minHeight: 2),
                );
              }
              if (!snapshot.hasData) {
                return Padding(
                  padding: EdgeInsets.all(12.r),
                  child: Text('تعذر تحميل إحصائيات المخدومين',
                      style: TextStyle(color: AppColors.fg(Colors.black45))),
                );
              }
              final students = List<StudentModel>.from(snapshot.data!)
                ..sort((a, b) => a.name.compareTo(b.name));
              final totalPoints = students.fold<int>(0, (sum, s) => sum + s.points);
              final warningStudents = students.where((s) => s.warningsCount > 0).length;
              return Padding(
                padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 4.h),
                child: Column(
                  children: [
                    Row(children: [
                      _classMetric('المخدومين', '${students.length}', Icons.person_rounded, _purple),
                      _classMetric('مجموع النقاط', '$totalPoints', Icons.stars_rounded, const Color(0xFFB7791F)),
                      _classMetric('عليهم تحذيرات', '$warningStudents', Icons.warning_amber_rounded, _red),
                    ]),
                    if (isExpanded) ...[
                      SizedBox(height: 8.h),
                      if (students.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(10.r),
                          child: Text('لا يوجد مخدومين في هذا الفصل',
                              style: TextStyle(color: AppColors.fg(Colors.black45))),
                        ),
                      ...students.map(_studentTile),
                    ],
                  ],
                ),
              );
            },
          ),
          // إدارة الفصل: زراير تحت الفصل (زي الأول)
          Divider(height: 1, color: AppColors.lineN(Color(0xFFF0EDF5))),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 4.w,
              runSpacing: 4.h,
              children: [
                _actionButton(Icons.style_rounded, 'الكروت والنقاط', const Color(0xFFB7791F),
                    () => _manageCards(classItem)),
                _actionButton(Icons.restart_alt_rounded, 'تصفير النقاط', Colors.orange.shade800,
                    () => _resetClassPoints(classItem)),
                _actionButton(Icons.vpn_key_rounded, 'كود الفصل', const Color(0xFF3D7BD9),
                    () => updateClassCode(classItem)),
                if (_isAdmin)
                  _actionButton(Icons.admin_panel_settings_rounded, 'كود الأمين', _purple,
                      () => updateAdminCode(classItem)),
                _actionButton(Icons.delete_outline_rounded, 'حذف', _red,
                    () => deleteClass(classItem.id)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _studentTile(StudentModel student) {
    final warnings = student.warningsCount;
    return Container(
      margin: EdgeInsets.only(bottom: 6.h),
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: AppColors.bg(const Color(0xFFF8F6FB)),
        borderRadius: BorderRadius.circular(13.r),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16.r,
            backgroundColor: AppColors.bg(const Color(0xFFEDE7FA)),
            child: Text(student.name.trim().isEmpty ? '؟' : student.name.trim()[0],
                style: TextStyle(color: AppColors.fg(Color(0xFF6040AD)), fontWeight: FontWeight.bold)),
          ),
          SizedBox(width: 9.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(student.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.fg(_ink), fontSize: 13.sp)),
                Text('الكود: ${student.code}',
                    style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 10.sp)),
              ],
            ),
          ),
          _miniPill('${student.points} نقطة', const Color(0xFF98630B), const Color(0xFFFFF5D9)),
          if (warnings > 0) ...[
            SizedBox(width: 5.w),
            _miniPill('$warnings تحذير', _red, const Color(0xFFFFEEEE)),
          ],
        ],
      ),
    );
  }

  Widget _miniPill(String label, Color fg, Color bg) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 4.h),
        decoration: BoxDecoration(color: AppColors.bg(bg), borderRadius: BorderRadius.circular(9.r)),
        child: Text(label, style: TextStyle(color: AppColors.fg(fg), fontSize: 10.sp, fontWeight: FontWeight.w800)),
      );

  Widget _infoChip(IconData icon, String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withOpacity(.09)),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13.sp, color: AppColors.fg(color)),
          SizedBox(width: 4.w),
          Text(label, style: TextStyle(color: AppColors.fg(color), fontSize: 10.sp, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _classMetric(String label, String value, IconData icon, Color color) => Expanded(
        child: Container(
          margin: EdgeInsetsDirectional.only(end: 6.w),
          padding: EdgeInsets.symmetric(vertical: 9.h, horizontal: 6.w),
          decoration: BoxDecoration(
            color: AppColors.bg(color.withOpacity(.07)),
            borderRadius: BorderRadius.circular(13.r),
          ),
          child: Column(children: [
            Icon(icon, color: AppColors.fg(color), size: 18.sp),
            SizedBox(height: 4.h),
            Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.sp, color: AppColors.fg(_ink))),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 10.sp)),
          ]),
        ),
      );

  Widget _actionButton(IconData icon, String label, Color color, VoidCallback onTap) =>
      TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.fg(color),
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
        ),
        icon: Icon(icon, size: 17.sp),
        label: Text(label, style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.bold)),
      );
}
