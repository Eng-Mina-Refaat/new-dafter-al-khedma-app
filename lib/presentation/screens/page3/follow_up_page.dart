import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/contact_actions.dart';
import 'package:absence_management/data/models/followup_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/followup_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// قائمة الافتقاد الذكية للخادم:
/// - المخدومين الغايبين آخر اجتماعين أو 3 في قايمة لوحدها.
/// - اتصال أو واتساب برسالة جاهزة.
/// - تسجيل "اتصلت / زرته / ماردش" مع ملاحظة (بيظهر لأمين الخدمة).
class FollowUpPage extends StatefulWidget {
  final String classId;
  const FollowUpPage({super.key, required this.classId});

  @override
  State<FollowUpPage> createState() => _FollowUpPageState();
}

enum _Filter { all, pending, done }

class _FollowUpPageState extends State<FollowUpPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _green = Color(0xFF548B2A);

  final FollowUpRepository _followUps = FollowUpRepository();

  bool loading = true;
  String? error;
  int requiredMeetings = 2;
  List<StudentModel> students = [];
  List<StudentModel> absentStudents = [];
  List<FollowUpRecord> records = [];
  String meetingName = ''; // اسم الاجتماع (مثال: ابتدائي)
  String className = ''; // اسم الفصل (مثال: تانية اولاد)
  String churchName = '';
  String meetingDay = 'الجمعة';
  _Filter filter = _Filter.all;

  static const Map<String, int> _weekDays = {
    'الاثنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'الأربعاء': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعة': DateTime.friday,
    'السبت': DateTime.saturday,
    'الأحد': DateTime.sunday,
  };

  static String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// آخر N اجتماعات من النهارده (حسب يوم اجتماع الفصل) من الأقدم للأحدث.
  List<String> get selectedMeetings {
    final weekday = _weekDays[meetingDay.trim()] ?? DateTime.friday;
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    while (date.weekday != weekday) {
      date = date.subtract(const Duration(days: 1));
    }
    final result = <String>[];
    for (var i = 0; i < requiredMeetings; i++) {
      result.add(_dateKey(date));
      date = DateTime(date.year, date.month, date.day - 7);
    }
    return result.reversed.toList();
  }

  /// بداية فترة الغياب: أي افتقاد من التاريخ ده وبعده بيتحسب "اتفقد".
  DateTime get _periodStart =>
      DateTime.tryParse(selectedMeetings.first) ?? DateTime.now();

  final TextEditingController searchController = TextEditingController();
  String searchQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  bool _isSpecial(String option) =>
      StudentModel.isWarningOption(option) ||
      StudentModel.isBirthdayOption(option);

  Future<void> _load() async {
    try {
      final data = await StudentRepository().getStudents(widget.classId);
      final cls = await ClassRepository().getClassById(widget.classId);
      List<FollowUpRecord> loadedRecords = const [];
      try {
        loadedRecords = await _followUps.forClass(widget.classId);
      } catch (_) {
        // لو مفيش صلاحية/نت للتسجيلات، القايمة نفسها تفضل شغالة
      }
      if (!mounted) return;
      setState(() {
        students = data;
        records = loadedRecords;
        meetingName = cls?.className ?? '';
        className = cls?.shortName ?? widget.classId;
        churchName = cls?.churchName ?? '';
        meetingDay = cls?.meetingDay ?? 'الجمعة';
        loading = false;
      });
      _calculate();
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'تعذر تحميل بيانات الافتقاد';
          loading = false;
        });
      }
    }
  }

  void _calculate() {
    final selected = selectedMeetings;
    final result = students.where((student) {
      return selected.every((date) {
        final options = student.attendance[date] ?? const <String, bool>{};
        final attendanceOptions =
            options.entries.where((e) => !_isSpecial(e.key));
        return !attendanceOptions.any((e) => e.value);
      });
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    setState(() => absentStudents = result);
  }

  /// آخر افتقاد لكل مخدوم.
  Map<String, FollowUpRecord> get _latest =>
      FollowUpRepository.latestByStudent(records);

  /// المخدوم اتفقد (اتصلت/زرته) في فترة الغياب الحالية؟
  bool _isFollowedUp(StudentModel s, Map<String, FollowUpRecord> latest) {
    final r = latest[s.id];
    if (r == null) return false;
    return r.isReached && !r.createdAt.isBefore(_periodStart);
  }

  List<StudentModel> get visibleStudents {
    final latest = _latest;
    Iterable<StudentModel> list = absentStudents;
    if (filter == _Filter.pending) {
      list = list.where((s) => !_isFollowedUp(s, latest));
    } else if (filter == _Filter.done) {
      list = list.where((s) => _isFollowedUp(s, latest));
    }
    final query = searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list.where((student) =>
          student.name.toLowerCase().contains(query) ||
          student.code.toLowerCase().contains(query) ||
          student.phone.toLowerCase().contains(query));
    }
    return list.toList();
  }

  // ─────────────── أفعال ───────────────

  String _whatsAppMessage(StudentModel s) {
    final first = s.name.trim().split(RegExp(r'\s+')).first;
    final where = className.isNotEmpty ? 'فصل $className' : 'الاجتماع';
    return 'أهلاً يا $first 💜\n'
        'وحشتنا جدًا في $where! إن شاء الله نشوفك $meetingDay الجاية.\n'
        'لو محتاج أي حاجة أو في حاجة مضايقاك كلّمني في أي وقت 🙏';
  }

  Future<void> _call(StudentModel s) async {
    final ok = await ContactActions.call(s.phone);
    if (!mounted) return;
    if (!ok) {
      _snack('تعذر فتح الاتصال');
      return;
    }
    // بعد ما يرجع من المكالمة نسأله يسجّل الافتقاد
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (mounted) _recordSheet(s, suggested: FollowUpRecord.called);
  }

  Future<void> _whatsApp(StudentModel s) async {
    final ok = await ContactActions.whatsApp(s.phone, _whatsAppMessage(s));
    if (!ok && mounted) _snack('تعذر فتح واتساب');
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _recordSheet(StudentModel s, {String? suggested}) async {
    var status = suggested ?? FollowUpRecord.called;
    final noteController = TextEditingController();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 0, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تسجيل افتقاد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 17.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(_ink))),
              SizedBox(height: 2.h),
              Text(s.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black54))),
              SizedBox(height: 14.h),
              Row(
                children: [
                  for (final st in FollowUpRecord.statuses)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4.w),
                        child: _statusChoice(
                          st,
                          selected: status == st,
                          onTap: () => setSheet(() => status = st),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 14.h),
              TextField(
                controller: noteController,
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                  hintText: 'مثال: كان عيان وهييجي الجمعة الجاية',
                  filled: true,
                  fillColor: AppColors.bg(const Color(0xFFF6F5FA)),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                ),
              ),
              SizedBox(height: 14.h),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.bg(_purple),
                  minimumSize: Size.fromHeight(48.h),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.check_rounded),
                label: const Text('حفظ',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
    // مش بنعمل dispose هنا علشان الشيت ممكن يكون لسه بيقفل (أنيميشن)
    final note = noteController.text;
    if (saved != true || !mounted) return;
    final record = await _followUps.add(
      classId: widget.classId,
      studentId: s.id,
      studentName: s.name,
      status: status,
      note: note,
    );
    if (!mounted) return;
    setState(() => records = [record, ...records]);
    _snack('اتسجّل: ${FollowUpRecord.labelOf(status)} — ${s.name}');
  }

  Widget _statusChoice(String status,
      {required bool selected, required VoidCallback onTap}) {
    final color = FollowUpRecord.colorOf(status);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(vertical: 12.h),
        decoration: BoxDecoration(
          color: AppColors.bg(selected ? color.withOpacity(.14) : const Color(0xFFF6F5FA)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: AppColors.line(selected ? color : Colors.transparent), width: 1.6),
        ),
        child: Column(children: [
          Icon(FollowUpRecord.iconOf(status), color: AppColors.fg(color), size: 24.sp),
          SizedBox(height: 4.h),
          Text(FollowUpRecord.labelOf(status),
              style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg(selected ? color : _ink))),
        ]),
      ),
    );
  }

  Future<void> _historySheet(StudentModel s) async {
    final history = records.where((r) => r.studentId == s.id).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * .7),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('سجل افتقاد ${s.name}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(_ink))),
              SizedBox(height: 12.h),
              if (history.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24.h),
                  child: Text('لسه مفيش أي افتقاد متسجّل للمخدوم ده.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 13.sp)),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: history.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = history[i];
                      final color = FollowUpRecord.colorOf(r.status);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.bg(color.withOpacity(.14)),
                          child: Icon(FollowUpRecord.iconOf(r.status),
                              color: AppColors.fg(color)),
                        ),
                        title: Text(FollowUpRecord.labelOf(r.status),
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(
                          [
                            '${_formatDateTime(r.createdAt)}${r.byName.isNotEmpty ? ' • ${r.byName}' : ''}',
                            if (r.note.isNotEmpty) r.note,
                          ].join('\n'),
                          style: const TextStyle(height: 1.5),
                        ),
                      );
                    },
                  ),
                ),
              SizedBox(height: 12.h),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.bg(_purple),
                  minimumSize: Size.fromHeight(46.h),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _recordSheet(s);
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('تسجيل افتقاد جديد'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────── التقرير ───────────────

  Future<void> _shareReport() async {
    final ok = await ContactActions.whatsApp('', _reportText());
    if (!ok && mounted) _snack('تعذر فتح واتساب لمشاركة التقرير');
  }

  String _reportText() {
    final selected = selectedMeetings.map(_formatDate);
    final names = visibleStudents;
    final latest = _latest;
    final buffer = StringBuffer()
      ..writeln('📋 قائمة الافتقاد')
      ..writeln('الكنيسة: $churchName')
      ..writeln('الاجتماع: $meetingName')
      ..writeln('الفصل: $className')
      ..writeln('تاريخ التقرير: ${_formatDate(_dateKey(DateTime.now()))}')
      ..writeln('الغياب في آخر $requiredMeetings اجتماعات: ${selected.join(' ، ')}')
      ..writeln('عدد الحالات: ${names.length}')
      ..writeln('--------------------------------');
    for (var i = 0; i < names.length; i++) {
      final s = names[i];
      final r = latest[s.id];
      final status = _isFollowedUp(s, latest)
          ? '✅ ${FollowUpRecord.labelOf(r!.status)}'
          : (r != null && !r.createdAt.isBefore(_periodStart)
              ? '⏳ ${FollowUpRecord.labelOf(r.status)}'
              : '❌ لسه');
      buffer.writeln(
          '${i + 1}. ${s.name} | ${s.phone.isEmpty ? 'لا يوجد رقم' : s.phone} | $status');
    }
    return buffer.toString();
  }

  // ─────────────── الواجهة ───────────────

  @override
  Widget build(BuildContext context) {
    final names = visibleStudents;
    final latest = _latest;
    final doneCount =
        absentStudents.where((s) => _isFollowedUp(s, latest)).length;
    final pendingCount = absentStudents.length - doneCount;
    final selectedDates = selectedMeetings.map(_formatDate).toList();
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        centerTitle: true,
        title: const Text('قائمة الافتقاد'),
        actions: [
          IconButton(
            tooltip: 'مشاركة التقرير على واتساب',
            onPressed: names.isEmpty ? null : _shareReport,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text(error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      _header(doneCount, pendingCount),
                      const SizedBox(height: 16),
                      Text('مدة الغياب المتتالي',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15.sp)),
                      const SizedBox(height: 9),
                      SegmentedButton<int>(
                        expandedInsets: EdgeInsets.zero,
                        segments: const [
                          ButtonSegment(value: 2, label: Text('اجتماعين')),
                          ButtonSegment(value: 3, label: Text('3 اجتماعات')),
                        ],
                        selected: {requiredMeetings},
                        onSelectionChanged: (value) {
                          setState(() => requiredMeetings = value.first);
                          _calculate();
                        },
                      ),
                      const SizedBox(height: 10),
                      Text(
                          'آخر $requiredMeetings اجتماعات ($meetingDay): ${selectedDates.join('  •  ')}',
                          style: TextStyle(
                              color: AppColors.fg(Colors.black54), fontSize: 11.sp)),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        children: [
                          _filterChip(_Filter.all, 'الكل (${absentStudents.length})'),
                          _filterChip(_Filter.pending, 'لسه ماتفقدش ($pendingCount)'),
                          _filterChip(_Filter.done, 'اتفقد ($doneCount)'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: searchController,
                        onChanged: (value) =>
                            setState(() => searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'ابحث بالاسم أو الكود أو الهاتف',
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
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 13),
                      if (names.isEmpty)
                        _emptyBox()
                      else
                        ...names.map((s) => _studentCard(s, latest)),
                    ],
                  ),
                ),
    );
  }

  Widget _header(int done, int pending) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.grad([Color(0xFF7552C8), Color(0xFF9679D5)]),
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (churchName.isNotEmpty)
                  _headerChip(Icons.church_rounded, churchName),
                if (meetingName.isNotEmpty)
                  _headerChip(Icons.groups_2_rounded, meetingName),
                if (className.isNotEmpty)
                  _headerChip(Icons.class_rounded, className),
              ],
            ),
            const SizedBox(height: 10),
            Text('متابعة المخدومين الغايبين',
                style: TextStyle(
                    color: AppColors.fg(Colors.white),
                    fontSize: 19.sp,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(
                'اتصل أو ابعت واتساب، وبعدها سجّل الافتقاد — أمين الخدمة بيشوف مين اتفقد ومين لأ.',
                style: TextStyle(
                    color: AppColors.fg(Colors.white70), height: 1.5, fontSize: 12.sp)),
            const SizedBox(height: 16),
            Row(
              children: [
                _summaryValue('غايبين', '${absentStudents.length}'),
                const SizedBox(width: 22),
                _summaryValue('اتفقدوا', '$done'),
                const SizedBox(width: 22),
                _summaryValue('لسه', '$pending'),
                const Spacer(),
                Icon(Icons.person_search_rounded,
                    color: AppColors.fg(Colors.white.withOpacity(.8)), size: 34),
              ],
            ),
            if (absentStudents.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: done / absentStudents.length,
                  minHeight: 7,
                  backgroundColor: AppColors.bg(Colors.white.withOpacity(.22)),
                  valueColor:
                      const AlwaysStoppedAnimation(Color(0xFFB8E986)),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _filterChip(_Filter value, String label) => ChoiceChip(
        label: Text(label),
        selected: filter == value,
        onSelected: (_) => setState(() => filter = value),
        selectedColor: AppColors.bg(const Color(0xFFE6DCFA)),
        labelStyle: TextStyle(
            fontSize: 12.sp,
            fontWeight: FontWeight.w700,
            color: AppColors.fg(filter == value ? _purple : _ink)),
      );

  Widget _emptyBox() => Container(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
        decoration: BoxDecoration(
            color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Icon(Icons.check_circle_outline_rounded,
                size: 42, color: AppColors.fg(Colors.green.shade600)),
            const SizedBox(height: 10),
            Text(
                absentStudents.isEmpty
                    ? 'مفيش حد غايب الاجتماعات دي 🎉'
                    : filter == _Filter.pending
                        ? 'كل الغايبين اتفقدوا 👏'
                        : 'مفيش نتايج.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black54), height: 1.5)),
          ],
        ),
      );

  Widget _studentCard(StudentModel s, Map<String, FollowUpRecord> latest) {
    final latestRecord = latest[s.id];
    final followed = _isFollowedUp(s, latest);
    // آخر افتقاد لو اتعمل في فترة الغياب الحالية (غير كده null)
    final FollowUpRecord? r = latestRecord != null &&
            !latestRecord.createdAt.isBefore(_periodStart)
        ? latestRecord
        : null;
    final hasPhone = ContactActions.canCall(s.phone);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: AppColors.line(followed ? const Color(0xFFCFE6C1) : const Color(0xFFECE8F4))),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _historySheet(s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  CircleAvatar(
                    backgroundColor: AppColors.bg(followed
                        ? const Color(0xFFEAF6E5)
                        : const Color(0xFFFFF0E8)),
                    child: followed
                        ? Icon(Icons.check_rounded, color: AppColors.fg(_green))
                        : Text(
                            s.name.trim().isEmpty
                                ? '?'
                                : String.fromCharCode(s.name.trim().runes.first),
                            style: TextStyle(
                                color: AppColors.fg(Color(0xFFB65A2B)),
                                fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name,
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5.sp,
                                color: AppColors.fg(_ink))),
                        Text(s.phone.isEmpty ? 'مفيش رقم متسجّل' : s.phone,
                            style: TextStyle(
                                fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                // حالة الافتقاد
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.bg(r != null
                        ? FollowUpRecord.colorOf(r.status).withOpacity(.10)
                        : const Color(0xFFFFF4E0)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: r != null
                      ? Row(children: [
                          Icon(FollowUpRecord.iconOf(r.status),
                              size: 16, color: AppColors.fg(FollowUpRecord.colorOf(r.status))),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${FollowUpRecord.labelOf(r.status)} • ${_ago(r.createdAt)}'
                              '${r.byName.isNotEmpty ? ' • ${r.byName}' : ''}'
                              '${r.note.isNotEmpty ? '\n${r.note}' : ''}',
                              style: TextStyle(
                                  fontSize: 11.5.sp,
                                  height: 1.45,
                                  color: AppColors.fg(_ink)),
                            ),
                          ),
                        ])
                      : Row(children: [
                          Icon(Icons.hourglass_top_rounded,
                              size: 16, color: AppColors.fg(Color(0xFF9A5B00))),
                          const SizedBox(width: 6),
                          Text('لسه ماتفقدش',
                              style: TextStyle(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.fg(const Color(0xFF9A5B00)))),
                        ]),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  _action(Icons.call_rounded, 'اتصال', Colors.green.shade700,
                      hasPhone ? () => _call(s) : null),
                  _action(Icons.chat_rounded, 'واتساب', const Color(0xFF1FA855),
                      hasPhone ? () => _whatsApp(s) : null),
                  _action(Icons.edit_note_rounded, 'سجّل افتقاد', _purple,
                      () => _recordSheet(s)),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(
          IconData icon, String label, Color color, VoidCallback? onTap) =>
      Expanded(
        child: TextButton.icon(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.fg(color),
            padding: const EdgeInsets.symmetric(vertical: 6),
          ),
          icon: Icon(icon, size: 19),
          label: Text(label,
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w800)),
        ),
      );

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return 'من ${d.inMinutes < 1 ? 1 : d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'من ${d.inHours} ساعة';
    if (d.inDays == 1) return 'امبارح';
    return 'من ${d.inDays} يوم';
  }

  static String _formatDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    return '${parsed.day}/${parsed.month}/${parsed.year}';
  }

  static String _formatDateTime(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.day}/${t.month}/${t.year} - $h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  Widget _headerChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white.withOpacity(.16)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 14),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _summaryValue(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontWeight: FontWeight.w800,
                  fontSize: 23.sp)),
          Text(label, style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 11.sp)),
        ],
      );
}
