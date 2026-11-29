import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/student_cubit/student_cubit.dart';
import 'package:absence_management/core/app_theme.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/reusable_widget/card_stats_section.dart';
import 'package:absence_management/presentation/screens/page4/add_student.dart';
import 'package:absence_management/presentation/screens/page4/transfer_student_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class StudentDetailsPage extends StatefulWidget {
  final String classId;

  const StudentDetailsPage({super.key, required this.classId});

  @override
  State<StudentDetailsPage> createState() => _StudentDetailsPageState();
}

class _StudentDetailsPageState extends State<StudentDetailsPage> {
  final TextEditingController searchController = TextEditingController();
  String searchQuery = '';
  String selectedFilter = 'الكل';
  String churchName = '';
  String className = '';
  List<String> classOptions = [];

  @override
  void initState() {
    super.initState();
    _loadClassInfo();
  }

  Future<void> _loadClassInfo() async {
    try {
      final classInfo = await ClassRepository().getClassById(widget.classId);
      if (!mounted || classInfo == null) return;
      setState(() {
        churchName = classInfo.churchName;
        // مثال: "تانية اعدادي بنات" = السنة + اسم الاجتماع + النوع
        className = [
          classInfo.classYear.replaceFirst('سنة', '').trim(),
          classInfo.className.trim(),
          classInfo.classGender.trim(),
        ].where((part) => part.isNotEmpty).join(' ');
        classOptions = classInfo.attendanceOptions;
      });
    } catch (_) {}
  }

  // ───────────────────────── إدارة المخدوم (نقل / تصفير / حذف) ─────────────────────────

  Future<bool> _confirmAction({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(icon, color: AppColors.fg(color), size: 30),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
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
    return confirmed == true;
  }

  Future<void> _transferStudent(StudentModel student) async {
    final moved = await showTransferStudentDialog(
      context,
      student: student,
      fromClassId: widget.classId,
    );
    if (moved && mounted) {
      context.read<StudentCubit>().getStudents(widget.classId);
    }
  }

  Future<void> _resetStudentCards(StudentModel student) async {
    final ok = await _confirmAction(
      icon: Icons.restart_alt_rounded,
      color: Colors.orange.shade800,
      title: 'تصفير كروت ${student.name}',
      message:
          'هيتم مسح كل الكروت والنقاط وأسباب التحذير المسجلة للمخدوم ده في كل الأيام. '
          'الخطوة دي مش ممكن التراجع عنها.',
      action: 'تصفير',
    );
    if (!ok || !mounted) return;
    await context.read<StudentCubit>().resetStudentPoints(
          widget.classId,
          student.id,
          studentName: student.name,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('تم تصفير كروت ${student.name}')));
  }

  Future<void> _deleteStudent(StudentModel student) async {
    final ok = await _confirmAction(
      icon: Icons.delete_forever_rounded,
      color: const Color(0xFFC94B55),
      title: 'حذف ${student.name}',
      message:
          'هيتم حذف المخدوم وحساب الدخول بتاعه نهائيًا مع كل كروته. لا يمكن التراجع عن الحذف.',
      action: 'حذف نهائيًا',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(
      content: Text('جارٍ حذف ${student.name}...'),
      duration: const Duration(seconds: 20),
    ));
    final message = await context
        .read<StudentCubit>()
        .deleteStudentCompletely(widget.classId, student);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _manageButton(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return Material(
      color: AppColors.bg(color.withOpacity(.08)),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.line(color.withOpacity(.22))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.fg(color), size: 21.sp),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.fg(color), fontSize: 10.5.sp, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// قسم إدارة المخدوم: نقل / تصفير الكروت / حذف.
  Widget _manageSection(StudentModel student) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg(const Color(0xFFFAF9FD)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.tune_rounded, color: AppColors.fg(AppTheme.primaryDark), size: 18.sp),
            const SizedBox(width: 7),
            Text('إدارة المخدوم',
                style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.bold,
                    color: AppColors.fg(const Color(0xFF302942)))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: _manageButton(Icons.swap_horiz_rounded, 'نقل لفصل آخر',
                  const Color(0xFF3D7BD9), () => _transferStudent(student)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _manageButton(Icons.restart_alt_rounded, 'تصفير الكروت',
                  Colors.orange.shade800, () => _resetStudentCards(student)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _manageButton(Icons.delete_outline_rounded, 'حذف',
                  const Color(0xFFC94B55), () => _deleteStudent(student)),
            ),
          ]),
        ],
      ),
    );
  }

  void _showStudentReadOnlyDetails(StudentModel student) {
    final meetingCount = student.attendance.values
        .where((options) => options.values.any((checked) => checked))
        .length;
    final warningCount = _warningCount(student);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * .88),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: AppColors.bg(Colors.black12), borderRadius: BorderRadius.circular(8)))),
                const SizedBox(height: 18),
                Row(children: [
                  CircleAvatar(radius: 25, backgroundColor: AppColors.bg(AppTheme.primary.withOpacity(.12)), child: Text(student.name.trim().isEmpty ? '؟' : student.name.trim()[0], style: TextStyle(color: AppColors.fg(AppTheme.primaryDark), fontWeight: FontWeight.bold, fontSize: 20.sp))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(student.name, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold)),
                    Text('كود المخدوم: ${student.code.isEmpty ? 'غير محدد' : student.code}', style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
                  ])),
                ]),
                const SizedBox(height: 18),
                Text('البيانات الشخصية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp)),
                const SizedBox(height: 10),
                _readOnlyRow(Icons.phone_outlined, 'رقم الهاتف', student.phone.isEmpty ? 'غير مسجل' : student.phone),
                _readOnlyRow(Icons.cake_outlined, 'تاريخ الميلاد', '${student.birthDate.day}/${student.birthDate.month}/${student.birthDate.year}'),
                _readOnlyRow(Icons.notes_outlined, 'ملاحظات', student.details.isEmpty ? 'لا توجد ملاحظات' : student.details),
                const SizedBox(height: 16),
                Text('إحصائيات المخدوم', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _readOnlyMetric('النقاط', '${student.points}', Icons.stars_rounded),
                  _readOnlyMetric('الاجتماعات المسجلة', '$meetingCount', Icons.event_available_rounded),
                  _readOnlyMetric('التحذيرات', '$warningCount', Icons.warning_amber_rounded),
                ]),
                const SizedBox(height: 16),
                Text('الكروت اللي حصل عليها', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp)),
                const SizedBox(height: 10),
                CardStatsSection(
                  student: student,
                  options: classOptions,
                  onDeleteWarning: (date, option) async {
                    final ok = await context
                        .read<StudentCubit>()
                        .deleteWarning(widget.classId, student, date, option);
                    if (!mounted) return;
                    if (Navigator.of(sheetContext).canPop()) {
                      Navigator.pop(sheetContext);
                    }
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'تم حذف التحذير من ${student.name}'
                              : 'تعذر حذف التحذير')));
                  },
                ),
                const SizedBox(height: 12),
                Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('إغلاق'))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _readOnlyRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: AppColors.fg(AppTheme.primary), size: 19),
      const SizedBox(width: 9),
      SizedBox(width: 105, child: Text(label, style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp))),
      Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.sp))),
    ]),
  );

  Widget _readOnlyMetric(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: AppColors.bg(AppTheme.primary.withOpacity(.08)), borderRadius: BorderRadius.circular(13)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 17, color: AppColors.fg(AppTheme.primaryDark)), const SizedBox(width: 6),
      Text('$label: ', style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
      Text(value, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold)),
    ]),
  );

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  List<StudentModel> _filterStudents(List<StudentModel> students) {
    final query = searchQuery.trim().toLowerCase();
    return students.where((student) {
      final matchesQuery = query.isEmpty ||
          student.name.toLowerCase().contains(query) ||
          student.code.toLowerCase().contains(query) ||
          student.phone.contains(query);
      final matchesFilter = switch (selectedFilter) {
        'لديهم نقاط' => student.points > 0,
        'عليهم تحذيرات' => student.attendance.values.any((options) =>
            options.entries.any((entry) =>
                entry.value && StudentModel.isWarningOption(entry.key))),
        _ => true,
      };
      return matchesQuery && matchesFilter;
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  int _warningCount(StudentModel student) {
    return student.attendance.values
        .expand((options) => options.entries)
        .where((entry) =>
            entry.value && StudentModel.isWarningOption(entry.key))
        .length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          'مخدومين${className.isEmpty ? '' : ' $className'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: BlocBuilder<StudentCubit, StudentState>(
        builder: (context, state) {
          if (state is StudentLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is StudentError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('تعذر تحميل المخدومين\n${state.message}',
                    textAlign: TextAlign.center),
              ),
            );
          }
          if (state is! StudentLoaded) {
            return const Center(child: Text('لا توجد بيانات لعرضها'));
          }

          final students = state.students;
          final visibleStudents = _filterStudents(students);
          final totalPoints = students.fold<int>(0, (sum, item) => sum + item.points);
          final warningStudents = students.where((student) => _warningCount(student) > 0).length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: AppColors.grad([AppTheme.primary, AppTheme.primaryDark]),
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withOpacity(.18),
                        blurRadius: 16,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _summaryItem('إجمالي المخدومين', '${students.length}', Icons.groups_rounded)),
                      Container(width: 1, height: 48, color: AppColors.bg(Colors.white24)),
                      Expanded(child: _summaryItem('إجمالي النقاط', '$totalPoints', Icons.stars_rounded)),
                      Container(width: 1, height: 48, color: AppColors.bg(Colors.white24)),
                      Expanded(child: _summaryItem('تحذيرات', '$warningStudents', Icons.warning_amber_rounded)),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: searchController,
                  onChanged: (value) => setState(() => searchQuery = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو كود التسجيل أو الهاتف',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: searchQuery.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              searchController.clear();
                              setState(() => searchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    filled: true,
                    fillColor: AppColors.bg(Colors.white),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 54,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  scrollDirection: Axis.horizontal,
                  children: [
                    _filterChip('الكل'),
                    _filterChip('لديهم نقاط'),
                    _filterChip('عليهم تحذيرات'),
                  ],
                ),
              ),
              Expanded(
                child: visibleStudents.isEmpty
                    ? _emptyState(students.isEmpty
                        ? 'لم تتم إضافة مخدومين بعد'
                        : 'لا توجد نتائج مطابقة للبحث')
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: visibleStudents.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final student = visibleStudents[index];
                          return _studentCard(student);
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _summaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: AppColors.fg(Colors.white70), size: 21),
        const SizedBox(height: 5),
        Text(value,
            style: TextStyle(
                color: AppColors.fg(Colors.white), fontSize: 20.sp, fontWeight: FontWeight.w800)),
        Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp)),
      ],
    );
  }

  Widget _filterChip(String label) {
    final selected = selectedFilter == label;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => selectedFilter = label),
        selectedColor: AppColors.bg(AppTheme.primary.withValues(alpha: .14)),
        labelStyle: TextStyle(
          color: AppColors.fg(selected ? AppTheme.primaryDark : Colors.black87),
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        ),
        side: BorderSide(
          color: AppColors.line(selected ? AppTheme.primary.withValues(alpha: .4) : const Color(0xFFE8E4EF)),
        ),
        backgroundColor: AppColors.bg(Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    );
  }

  Widget _studentCard(StudentModel student) {
    final warnings = _warningCount(student);
    final initial = student.name.trim().isEmpty ? '؟' : student.name.trim()[0];
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.line(const Color(0xFFEDEAF3))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showStudentReadOnlyDetails(student),
              child: Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: AppColors.bg(AppTheme.primary.withOpacity(.11)),
                  child: Text(initial,
                      style: TextStyle(
                          color: AppColors.fg(AppTheme.primaryDark),
                          fontSize: 20.sp,
                          fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(student.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16.sp, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text('كود التسجيل: ${student.code.isEmpty ? 'غير محدد' : student.code}',
                          style: TextStyle(
                              color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
                    ],
                  ),
                ),
                _metricPill(Icons.stars_rounded, '${student.points} نقطة',
                    const Color(0xFFB7791F), const Color(0xFFFFF5D9)),
              ],
            )),
            const SizedBox(height: 13),
            const Divider(height: 1),
            Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(onPressed: () => _showStudentReadOnlyDetails(student), icon: const Icon(Icons.visibility_outlined, size: 16), label: const Text('التفاصيل وإحصائيات الكروت'))),
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: _detailLine(Icons.phone_rounded,
                      student.phone.isEmpty ? 'لا يوجد هاتف' : student.phone),
                ),
                if (warnings > 0)
                  _metricPill(Icons.warning_amber_rounded, '$warnings تحذير',
                      Colors.red.shade700, const Color(0xFFFFEEEE)),
              ],
            ),
            if (student.details.trim().isNotEmpty) ...[
              const SizedBox(height: 9),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.notes_rounded, size: 17, color: AppColors.fg(Colors.black45)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(student.details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.fg(Colors.black54), fontSize: 12.sp, height: 1.4)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AddEditStudentsScreen(
                          classId: widget.classId,
                          studentToEdit: student,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: const Text('تعديل البيانات'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _manageSection(student),
          ],
        ),
      ),
    );
  }

  Widget _detailLine(IconData icon, String value) {
    return Row(
      children: [
        Icon(icon, size: 17, color: AppColors.fg(AppTheme.primary)),
        const SizedBox(width: 7),
        Flexible(
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
        ),
      ],
    );
  }

  Widget _metricPill(
      IconData icon, String label, Color foreground, Color background) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.bg(background),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.fg(foreground)),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: AppColors.fg(foreground), fontSize: 11.sp, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _emptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search_rounded,
                size: 58, color: AppColors.fg(AppTheme.primary.withOpacity(.45))),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.fg(Colors.black54), fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
