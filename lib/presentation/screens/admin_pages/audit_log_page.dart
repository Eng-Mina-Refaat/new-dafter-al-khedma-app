import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/audit_log_model.dart';
import 'package:absence_management/data/repo/audit_repository.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

/// سجل العمليات.
///
/// - عند أدمن التطبيق (من غير adminCode): كل السجلات متقسمة حسب الكنيسة والاجتماع،
///   وفيه فلتر لاختيار اجتماع واحد، علشان يبقى واضح إن السجل ده يخص أنهي اجتماع.
/// - عند أمين الاجتماع (adminCode): سجلات اجتماعه بس.
///
/// المسح: سجل واحد (أيقونة سلة)، أو أكثر من سجل (اضغط مطولًا لبدء التحديد).
/// مفيش مسح "كل السجلات مرة واحدة" بدون تحديد.
class AuditLogPage extends StatefulWidget {
  final String? adminCode;
  final String? classId;
  final List<String> classIds;
  final String title;

  /// هل المستخدم يقدر يمسح سجلات؟ (اقفله لو عايز أمين الاجتماع يشوف بس).
  final bool canDelete;

  const AuditLogPage({
    super.key,
    this.adminCode,
    this.classId,
    this.classIds = const [],
    this.title = 'سجل العمليات',
    this.canDelete = true,
  });

  @override
  State<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends State<AuditLogPage> {
  static const _ink = Color(0xFF302942);
  static const _purple = Color(0xFF7552C8);
  static const _red = Color(0xFFC94B55);

  final _repo = AuditRepository();
  bool _loading = true;
  bool _deleting = false;
  String? _error;
  List<AuditLogModel> _logs = [];
  String? _actionFilter;

  /// فلتر الاجتماع (للأدمن فقط). null = كل الاجتماعات.
  String? _meetingFilter;

  /// السجلات المحددة للمسح.
  final Set<String> _selected = {};

  bool get _selecting => _selected.isNotEmpty;

  /// الأدمن (من غير كود اجتماع) بيشوف السجلات متقسمة حسب الاجتماع.
  bool get _isAdminView =>
      widget.adminCode == null || widget.adminCode!.isEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([String? selectedAction]) async {
    setState(() {
      _loading = true;
      _error = null;
      _selected.clear();
    });
    try {
      final logs = await _repo.fetchRecent(
        limit: 500,
        classId: widget.classId,
        classIds: widget.classIds,
        adminCode: widget.adminCode,
        action: selectedAction ?? _actionFilter,
      );
      if (!mounted) return;
      setState(() {
        _logs = logs;
        // لو الاجتماع المختار اختفى (اتمسحت كل سجلاته) نرجع لكل الاجتماعات.
        if (_meetingFilter != null &&
            !logs.any((l) => l.meetingKey == _meetingFilter)) {
          _meetingFilter = null;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<AuditLogModel> get _visibleLogs => _meetingFilter == null
      ? _logs
      : _logs.where((l) => l.meetingKey == _meetingFilter).toList();

  // ───────────────────────── التحديد والمسح ─────────────────────────

  void _toggle(AuditLogModel log) {
    setState(() {
      if (!_selected.remove(log.id)) _selected.add(log.id);
    });
  }

  void _selectAllVisible() {
    final ids = _visibleLogs.map((l) => l.id).toSet();
    setState(() {
      if (_selected.length == ids.length && _selected.containsAll(ids)) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(ids);
      }
    });
  }

  Future<void> _confirmAndDelete(List<AuditLogModel> targets) async {
    if (targets.isEmpty) return;
    final single = targets.length == 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(_red)),
        title: Text(single ? 'مسح السجل' : 'مسح ${targets.length} سجلات'),
        content: Text(
          single
              ? 'هيتم مسح السجل ده نهائيًا ومش هينفع ترجعه تاني. تكمل؟'
              : 'هيتم مسح السجلات المحددة (${targets.length}) نهائيًا ومش هينفع ترجعهم تاني. تكمل؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(_red)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('نعم، امسح'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ids = targets.map((l) => l.id).toList();
      final count = await _repo.deleteLogs(ids);
      if (!mounted) return;
      setState(() {
        _logs.removeWhere((l) => ids.contains(l.id));
        _selected.removeAll(ids);
        if (_meetingFilter != null &&
            !_logs.any((l) => l.meetingKey == _meetingFilter)) {
          _meetingFilter = null;
        }
      });
      messenger.showSnackBar(SnackBar(content: Text('تم مسح $count سجل')));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('تعذر مسح السجلات: $e')));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  // ───────────────────────── العرض ─────────────────────────

  Color _actionColor(AuditLogModel log) {
    switch (log.action) {
      case AuditLogModel.actionDeleteClass:
      case AuditLogModel.actionDeleteStudent:
        return _red;
      case AuditLogModel.actionResetPoints:
      case AuditLogModel.actionResetClassPoints:
        return const Color(0xFFD08A1E);
      case AuditLogModel.actionTransferStudent:
        return const Color(0xFF3D7BD9);
      case AuditLogModel.actionUpdateAttendance:
        return log.isCardRemoval ? _red : const Color(0xFF548B2A);
      default:
        return _purple;
    }
  }

  Widget _infoChip(IconData icon, String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withValues(alpha: 0.1)),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13.sp, color: AppColors.fg(color)),
          SizedBox(width: 4.w),
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(color))),
          ),
        ]),
      );

  Widget _logCard(AuditLogModel log, DateFormat fmt) {
    final color = _actionColor(log);
    final classText = log.classDisplay;
    final hasClass = classText != null && classText.isNotEmpty;
    final hasStudent = log.studentName?.trim().isNotEmpty == true;
    final isSelected = _selected.contains(log.id);
    final isCardAction = log.action == AuditLogModel.actionUpdateAttendance;

    return Material(
      color: AppColors.bg(isSelected ? const Color(0xFFF3EEFC) : Colors.white),
      borderRadius: BorderRadius.circular(16.r),
      child: InkWell(
        borderRadius: BorderRadius.circular(16.r),
        onTap: _selecting && widget.canDelete ? () => _toggle(log) : null,
        onLongPress: widget.canDelete ? () => _toggle(log) : null,
        child: Container(
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(
              color: AppColors.line(isSelected ? _purple : const Color(0xFFEDEAF3)),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_selecting && widget.canDelete) ...[
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20.sp,
                      color: AppColors.fg(isSelected ? _purple : Colors.black26),
                    ),
                    SizedBox(width: 8.w),
                  ],
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      color: AppColors.bg(color.withValues(alpha: 0.12)),
                      borderRadius: BorderRadius.circular(9.r),
                    ),
                    child: Text(
                      log.actionLabelAr,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(color),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.schedule_rounded,
                      size: 12.sp, color: AppColors.fg(Colors.black38)),
                  SizedBox(width: 3.w),
                  Text(
                    fmt.format(log.createdAt.toLocal()),
                    style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45)),
                  ),
                  if (widget.canDelete && !_selecting)
                    SizedBox(
                      width: 34.w,
                      height: 28.h,
                      child: IconButton(
                        tooltip: 'مسح هذا السجل',
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            _deleting ? null : () => _confirmAndDelete([log]),
                        icon: Icon(Icons.delete_outline_rounded,
                            size: 19.sp, color: AppColors.fg(Colors.black38)),
                      ),
                    ),
                ],
              ),
              if (hasStudent || hasClass) ...[
                SizedBox(height: 10.h),
                Wrap(
                  spacing: 6.w,
                  runSpacing: 6.h,
                  children: [
                    if (hasStudent)
                      _infoChip(
                          Icons.person_rounded, log.studentName!.trim(), _ink),
                    if (hasClass)
                      _infoChip(Icons.groups_rounded, 'فصل $classText', _purple),
                  ],
                ),
              ],
              SizedBox(height: 9.h),
              Text(
                log.details,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.fg(_ink),
                  height: 1.5,
                ),
              ),
              if (isCardAction && hasStudent && hasClass) ...[
                SizedBox(height: 4.h),
                Text(
                  'المخدوم: ${log.studentName!.trim()} — في فصل $classText',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54)),
                ),
              ],
              SizedBox(height: 8.h),
              Text(
                [
                  'بواسطة: ${log.actorName}',
                  // الأدمن بيشوف الكنيسة والاجتماع في عنوان القسم، فمش بنكررهم.
                  if (!_isAdminView &&
                      log.churchName != null &&
                      log.churchName!.isNotEmpty)
                    'الكنيسة: ${log.churchName}',
                ].join('  •  '),
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meetingHeader(String key, List<AuditLogModel> logs) {
    final ids = logs.map((l) => l.id).toList();
    final allSelected = ids.isNotEmpty && ids.every(_selected.contains);
    return Padding(
      padding: EdgeInsets.fromLTRB(4.w, 10.h, 4.w, 2.h),
      child: Row(children: [
        Icon(Icons.church_rounded, size: 18.sp, color: AppColors.fg(_purple)),
        SizedBox(width: 6.w),
        Expanded(
          child: Text(key,
              style: TextStyle(
                  fontSize: 13.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
        ),
        Text('${logs.length} عملية',
            style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
        if (widget.canDelete)
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.symmetric(horizontal: 8.w),
            ),
            onPressed: () => setState(() {
              if (allSelected) {
                _selected.removeAll(ids);
              } else {
                _selected.addAll(ids);
              }
            }),
            child: Text(allSelected ? 'إلغاء تحديد الاجتماع' : 'تحديد الاجتماع',
                style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800)),
          ),
      ]),
    );
  }

  /// القائمة: للأدمن متقسمة بعناوين اجتماعات (لو مفيش اجتماع مختار)،
  /// وغير كده قائمة عادية.
  List<Widget> _listChildren(List<AuditLogModel> visible, DateFormat fmt) {
    if (!(_isAdminView && _meetingFilter == null)) {
      return [
        for (final log in visible) ...[
          _logCard(log, fmt),
          SizedBox(height: 8.h),
        ],
      ];
    }
    // تقسيم حسب الاجتماع (visible مرتبة بالأحدث، فالأحدث نشاطًا بيظهر الأول).
    final groups = <String, List<AuditLogModel>>{};
    for (final log in visible) {
      groups.putIfAbsent(log.meetingKey, () => []).add(log);
    }
    return [
      for (final entry in groups.entries) ...[
        _meetingHeader(entry.key, entry.value),
        SizedBox(height: 4.h),
        for (final log in entry.value) ...[
          _logCard(log, fmt),
          SizedBox(height: 8.h),
        ],
      ],
    ];
  }

  Widget _meetingDropdown() {
    final counts = <String, int>{};
    for (final l in _logs) {
      counts[l.meetingKey] = (counts[l.meetingKey] ?? 0) + 1;
    }
    final keys = counts.keys.toList()..sort();
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 0),
      child: DropdownButtonFormField<String?>(
        value: _meetingFilter,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'الكنيسة / الاجتماع',
          border: OutlineInputBorder(),
          isDense: true,
          filled: true,
          fillColor: AppColors.bg(Colors.white),
        ),
        items: [
          DropdownMenuItem<String?>(
              value: null, child: Text('كل الاجتماعات (${_logs.length})')),
          for (final k in keys)
            DropdownMenuItem<String?>(
              value: k,
              child: Text('$k (${counts[k]})', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() {
          _meetingFilter = v;
          _selected.clear();
        }),
      ),
    );
  }

  PreferredSizeWidget _appBar() {
    if (_selecting) {
      return AppBar(
        leading: IconButton(
          tooltip: 'إلغاء التحديد',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => setState(_selected.clear),
        ),
        title: Text('${_selected.length} محدد'),
        actions: [
          IconButton(
            tooltip: 'تحديد كل المعروض',
            icon: const Icon(Icons.select_all_rounded),
            onPressed: _selectAllVisible,
          ),
          IconButton(
            tooltip: 'مسح المحدد',
            icon: _deleting
                ? SizedBox(
                    width: 18.r,
                    height: 18.r,
                    child: const CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.delete_rounded),
            onPressed: _deleting
                ? null
                : () => _confirmAndDelete(
                    _logs.where((l) => _selected.contains(l.id)).toList()),
          ),
        ],
      );
    }
    return AppBar(
      // في تبويب الأدمن مفيش صفحة قبلها نرجعلها، فنشيل السهم.
      // أمين الاجتماع بيفتح السجل من صفحته فيفضل السهم عنده.
      automaticallyImplyLeading: !_isAdminView,
      title: Text(widget.title),
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loading ? null : _load,
        ),
        if (_isAdminView)
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => AdminUi.logout(context),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('yyyy/MM/dd  hh:mm a');
    final visible = _visibleLogs;
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: _appBar(),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
            color: AppColors.bg(const Color(0xFFF1ECFA)),
            child: Row(children: [
              Icon(Icons.auto_delete_outlined, size: 15.sp, color: AppColors.fg(const Color(0xFF7552C8))),
              SizedBox(width: 6.w),
              Expanded(
                child: Text('السجل بيتمسح تلقائي بعد 48 ساعة علشان المساحة.',
                    style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(const Color(0xFF302942)))),
              ),
            ]),
          ),
          if (_isAdminView && !_loading && _logs.isNotEmpty) _meetingDropdown(),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 4.h),
            child: Row(
              children: [
                for (final e in [
                  (null, 'الكل'),
                  (AuditLogModel.actionUpdateAttendance, 'إضافة/إلغاء كرت'),
                  (AuditLogModel.actionResetPoints, 'تصفير مخدوم'),
                  (AuditLogModel.actionResetClassPoints, 'تصفير فصل'),
                  (AuditLogModel.actionUpdateStudent, 'تعديل بيانات'),
                  (AuditLogModel.actionTransferStudent, 'نقل'),
                  (AuditLogModel.actionDeleteStudent, 'حذف مخدوم'),
                  (AuditLogModel.actionDeleteClass, 'حذف فصل'),
                  (AuditLogModel.actionAddStudents, 'إضافة مخدومين'),
                ]) ...[
                  Padding(
                    padding: EdgeInsets.only(left: 6.w),
                    child: FilterChip(
                      label: Text(e.$2),
                      selected: _actionFilter == e.$1,
                      onSelected: (_) {
                        setState(() => _actionFilter = e.$1);
                        _load(e.$1);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(14.w, 2.h, 14.w, 4.h),
            child: Row(
              children: [
                Text(
                  _loading ? '...' : '${visible.length} عملية',
                  style: TextStyle(
                      fontSize: 11.5.sp,
                      color: AppColors.fg(Colors.black54),
                      fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (widget.canDelete && !_selecting && visible.isNotEmpty)
                  Row(children: [
                    Icon(Icons.touch_app_rounded,
                        size: 14.sp, color: AppColors.fg(Colors.black38)),
                    SizedBox(width: 3.w),
                    Text('اضغط مطولًا لتحديد أكثر من سجل',
                        style:
                            TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black45))),
                  ]),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text('خطأ: $_error'))
                    : visible.isEmpty
                        ? const Center(child: Text('لا توجد عمليات مسجّلة بعد'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView(
                              padding:
                                  EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 20.h),
                              children: _listChildren(visible, fmt),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
