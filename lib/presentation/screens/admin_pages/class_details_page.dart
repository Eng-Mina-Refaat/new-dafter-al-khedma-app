import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/student_cubit/student_cubit.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/reusable_widget/card_stats_section.dart';
import 'package:absence_management/presentation/screens/page4/transfer_student_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// صفحة مخدومين الفصل (أسماء + أكواد) لأمين الاجتماع والأدمن.
class ClassDetailsPage extends StatefulWidget {
  final String classId;
  final String className;

  const ClassDetailsPage({
    super.key,
    required this.classId,
    required this.className,
  });

  @override
  State<ClassDetailsPage> createState() => _ClassDetailsPageState();
}

class _ClassDetailsPageState extends State<ClassDetailsPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _red = Color(0xFFC94B55);
  static const Color _gold = Color(0xFFB7791F);

  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String _sort = 'name'; // name | points
  ClassModel? _classInfo;

  @override
  void initState() {
    super.initState();
    context.read<StudentCubit>().getStudents(widget.classId);
    _loadClass();
  }

  Future<void> _loadClass() async {
    try {
      final info = await ClassRepository().getClassById(widget.classId);
      if (mounted) setState(() => _classInfo = info);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _title {
    final info = _classInfo;
    if (info == null) return widget.className;
    return info.shortName.isEmpty ? info.className : info.shortName;
  }

  void _copy(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _copyAllCodes(List<StudentModel> students) {
    final buffer = StringBuffer()
      ..writeln('أكواد مخدومين ${_classInfo?.churchName ?? ''} - ${_classInfo?.className ?? widget.className} - $_title')
      ..writeln('كلمة المرور الافتراضية: 123456')
      ..writeln('------------------------');
    for (var i = 0; i < students.length; i++) {
      buffer.writeln('${i + 1}. ${students[i].name}: ${students[i].code}');
    }
    _copy(buffer.toString(), 'تم نسخ أكواد ${students.length} مخدوم');
  }

  Future<void> _confirm({
    required String title,
    required String message,
    required String action,
    required Color color,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await showDialog<bool>(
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
    if (confirmed == true) onConfirm();
  }

  Future<void> _deleteStudent(StudentModel student) async {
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

  void _resetClass(int count) {
    _confirm(
      title: 'تصفير نقاط الفصل كله',
      message:
          'هيتم مسح كل الكروت والنقاط وأسباب التحذير المسجلة لكل مخدومين الفصل ($count مخدوم). '
          'الخطوة دي مش ممكن التراجع عنها. يفضل تعمل تصدير Excel الأول.',
      action: 'تصفير الكل',
      color: Colors.orange.shade800,
      onConfirm: () async {
        await context.read<StudentCubit>().resetClassPoints(widget.classId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تصفير نقاط الفصل كله')),
        );
      },
    );
  }

  void _showDetails(StudentModel student) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * .85),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.bg(Color(0xFFF6F5FA)),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(color: AppColors.bg(Colors.black12), borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(student.name, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                const SizedBox(height: 4),
                Text('الكود: ${student.code}  •  ${student.points} نقطة  •  ${student.warningsCount} تحذير',
                    style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
                if (student.phone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('الهاتف: ${student.phone}', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
                ],
                const SizedBox(height: 16),
                Text('الكروت اللي حصل عليها',
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                const SizedBox(height: 8),
                CardStatsSection(
                  student: student,
                  options: _classInfo?.attendanceOptions ?? const [],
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<StudentModel> _visible(List<StudentModel> students) {
    final query = _search.trim().toLowerCase();
    final list = students.where((s) {
      if (query.isEmpty) return true;
      return s.name.toLowerCase().contains(query) ||
          s.code.contains(query) ||
          s.phone.contains(query);
    }).toList();
    if (_sort == 'points') {
      list.sort((a, b) {
        final byPoints = b.points.compareTo(a.points);
        return byPoints != 0 ? byPoints : a.name.compareTo(b.name);
      });
    } else {
      list.sort((a, b) => a.name.compareTo(b.name));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        title: Text(_title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold, fontSize: 18.sp)),
        actions: [
          BlocBuilder<StudentCubit, StudentState>(
            builder: (context, state) {
              final students = state is StudentLoaded ? state.students : const <StudentModel>[];
              return PopupMenuButton<String>(
                tooltip: 'خيارات الفصل',
                icon: const Icon(Icons.more_vert_rounded),
                enabled: students.isNotEmpty,
                onSelected: (value) {
                  if (value == 'codes') _copyAllCodes(_visible(students));
                  if (value == 'reset') _resetClass(students.length);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'codes',
                    child: ListTile(
                        leading: Icon(Icons.copy_all_rounded),
                        title: Text('نسخ كل الأكواد'),
                        contentPadding: EdgeInsets.zero),
                  ),
                  PopupMenuItem(
                    value: 'reset',
                    child: ListTile(
                        leading: Icon(Icons.restart_alt_rounded, color: AppColors.fg(Colors.orange.shade800)),
                        title: const Text('تصفير نقاط الفصل كله'),
                        contentPadding: EdgeInsets.zero),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: BlocBuilder<StudentCubit, StudentState>(
        builder: (context, state) {
          if (state is StudentLoading) {
            return const Center(child: CircularProgressIndicator(color: _purple));
          }
          if (state is StudentError) {
            return Center(child: Text('حدث خطأ: ${state.message}'));
          }
          if (state is! StudentLoaded) {
            return const Center(child: Text('لا توجد بيانات'));
          }
          final students = state.students;
          final visible = _visible(students);
          final totalPoints = students.fold<int>(0, (sum, s) => sum + s.points);
          final warned = students.where((s) => s.warningsCount > 0).length;

          return RefreshIndicator(
            onRefresh: () => context.read<StudentCubit>().getStudents(widget.classId),
            child: ListView(
              padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 24.h),
              children: [
                _header(students.length, totalPoints, warned),
                SizedBox(height: 12.h),
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _search = v),
                  style: TextStyle(color: AppColors.fg(_ink)),
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو الكود أو الهاتف',
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.fg(_purple)),
                    suffixIcon: _search.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _search = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.r), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15.r), borderSide: BorderSide.none),
                  ),
                ),
                SizedBox(height: 10.h),
                Row(children: [
                  Text('ترتيب:', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
                  SizedBox(width: 6.w),
                  _sortChip('name', 'الاسم'),
                  SizedBox(width: 6.w),
                  _sortChip('points', 'الأعلى نقاطًا'),
                  const Spacer(),
                  Text('${visible.length} مخدوم', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
                ]),
                SizedBox(height: 10.h),
                if (visible.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(30.r),
                    child: Text(
                      students.isEmpty ? 'لا يوجد مخدومين في هذا الفصل' : 'لا توجد نتائج مطابقة',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.fg(Colors.black54)),
                    ),
                  )
                else
                  ...visible.asMap().entries.map((e) => _studentCard(e.key + 1, e.value)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sortChip(String value, String label) {
    final selected = _sort == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _sort = value),
      visualDensity: VisualDensity.compact,
      selectedColor: AppColors.bg(const Color(0xFFEDE7FA)),
      backgroundColor: AppColors.bg(Colors.white),
      labelStyle: TextStyle(
        fontSize: 11.sp,
        color: AppColors.fg(selected ? const Color(0xFF6040AD) : Colors.black87),
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
      ),
      side: BorderSide(color: AppColors.line(selected ? const Color(0xFFB8A8E0) : const Color(0xFFE8E4EF))),
    );
  }

  Widget _header(int count, int points, int warned) {
    final info = _classInfo;
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.grad([_purple, Color(0xFF5740A0)]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (info != null)
            Text(
              [info.churchName, info.className, info.shortName]
                  .where((p) => p.trim().isNotEmpty)
                  .join(' • '),
              style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp),
            ),
          SizedBox(height: 12.h),
          Row(children: [
            Expanded(child: _metric('المخدومين', '$count', Icons.groups_rounded)),
            Container(width: 1, height: 36.h, color: AppColors.bg(Colors.white24)),
            Expanded(child: _metric('مجموع النقاط', '$points', Icons.stars_rounded)),
            Container(width: 1, height: 36.h, color: AppColors.bg(Colors.white24)),
            Expanded(child: _metric('عليهم تحذيرات', '$warned', Icons.warning_amber_rounded)),
          ]),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, IconData icon) => Column(children: [
        Icon(icon, color: AppColors.fg(Colors.white70), size: 18.sp),
        SizedBox(height: 3.h),
        Text(value, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 18.sp, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.sp)),
      ]);

  Widget _studentCard(int index, StudentModel student) {
    final warnings = student.warningsCount;
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17.r),
        onTap: () => _showDetails(student),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12.w, 10.h, 4.w, 10.h),
          child: Row(
            children: [
              CircleAvatar(
                radius: 19.r,
                backgroundColor: AppColors.bg(const Color(0xFFEDE7FA)),
                child: Text('$index',
                    style: TextStyle(color: AppColors.fg(const Color(0xFF6040AD)), fontWeight: FontWeight.bold, fontSize: 12.sp)),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                    SizedBox(height: 5.h),
                    Wrap(spacing: 5.w, runSpacing: 5.h, children: [
                      InkWell(
                        onTap: () => _copy(student.code, 'تم نسخ كود ${student.name}'),
                        borderRadius: BorderRadius.circular(8.r),
                        child: _pill(Icons.key_rounded, student.code.isEmpty ? 'بدون كود' : student.code,
                            _purple, const Color(0xFFF1ECFB)),
                      ),
                      _pill(Icons.stars_rounded, '${student.points}', _gold, const Color(0xFFFFF5D9)),
                      if (warnings > 0)
                        _pill(Icons.warning_amber_rounded, '$warnings', _red, const Color(0xFFFFEEEE)),
                    ]),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'خيارات',
                icon: Icon(Icons.more_vert_rounded, color: AppColors.fg(Colors.black45)),
                onSelected: (value) async {
                  switch (value) {
                    case 'details':
                      _showDetails(student);
                    case 'copy':
                      _copy('${student.name}\nالكود: ${student.code}\nكلمة المرور الافتراضية: 123456',
                          'تم نسخ بيانات الدخول');
                    case 'transfer':
                      final moved = await showTransferStudentDialog(
                        context,
                        student: student,
                        fromClassId: widget.classId,
                      );
                      if (moved && mounted) {
                        context.read<StudentCubit>().getStudents(widget.classId);
                      }
                    case 'reset':
                      _confirm(
                        title: 'تصفير النقاط',
                        message: 'سيتم مسح كل الكروت والنقاط المسجلة لـ ${student.name}. هل أنت متأكد؟',
                        action: 'تصفير',
                        color: Colors.orange.shade800,
                        onConfirm: () => context
                            .read<StudentCubit>()
                            .resetStudentPoints(widget.classId, student.id,
                                studentName: student.name),
                      );
                    case 'delete':
                      _confirm(
                        title: 'حذف المخدوم',
                        message: 'هيتم حذف ${student.name} وحساب الدخول بتاعه نهائيًا. لا يمكن التراجع عن الحذف.',
                        action: 'حذف',
                        color: _red,
                        onConfirm: () => _deleteStudent(student),
                      );
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'details',
                    child: ListTile(
                        leading: Icon(Icons.insights_rounded),
                        title: Text('الكروت والإحصائيات'),
                        contentPadding: EdgeInsets.zero),
                  ),
                  PopupMenuItem(
                    value: 'copy',
                    child: ListTile(
                        leading: Icon(Icons.copy_rounded),
                        title: Text('نسخ بيانات الدخول'),
                        contentPadding: EdgeInsets.zero),
                  ),
                  PopupMenuItem(
                    value: 'transfer',
                    child: ListTile(
                        leading: Icon(Icons.swap_horiz_rounded),
                        title: Text('نقل لفصل آخر'),
                        contentPadding: EdgeInsets.zero),
                  ),
                  PopupMenuItem(
                    value: 'reset',
                    child: ListTile(
                        leading: Icon(Icons.restart_alt_rounded, color: AppColors.fg(Colors.orange)),
                        title: Text('تصفير النقاط'),
                        contentPadding: EdgeInsets.zero),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                        leading: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
                        title: Text('حذف المخدوم'),
                        contentPadding: EdgeInsets.zero),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color fg, Color bg) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
        decoration: BoxDecoration(color: AppColors.bg(bg), borderRadius: BorderRadius.circular(8.r)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12.sp, color: AppColors.fg(fg)),
          SizedBox(width: 3.w),
          Text(label, style: TextStyle(color: AppColors.fg(fg), fontSize: 11.sp, fontWeight: FontWeight.w800)),
        ]),
      );
}
