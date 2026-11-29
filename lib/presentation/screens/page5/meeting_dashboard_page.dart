import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/contact_actions.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/followup_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/followup_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// لوحة متابعة أمين الخدمة:
/// - نسبة الحضور لكل فصل في آخر اجتماع مقارنة باللي قبله.
/// - الفصول اللي لسه ماسجلتش حضور آخر اجتماع.
/// - المخدومين اللي محتاجين افتقاد، ومين اتفقد ومين لأ.
class MeetingDashboardPage extends StatefulWidget {
  final List<ClassModel> classes;
  const MeetingDashboardPage({super.key, required this.classes});

  @override
  State<MeetingDashboardPage> createState() => _MeetingDashboardPageState();
}

class _ClassSummary {
  final ClassModel classModel;
  final int total;
  final DateTime lastMeeting;
  final int presentLast;
  final int presentPrev;
  final int registeredLast;

  /// الغايبين آخر اجتماعين + آخر افتقاد ليهم في الفترة دي (لو موجود).
  final List<({StudentModel student, FollowUpRecord? record})> followUps;

  _ClassSummary({
    required this.classModel,
    required this.total,
    required this.lastMeeting,
    required this.presentLast,
    required this.presentPrev,
    required this.registeredLast,
    required this.followUps,
  });

  double get rateLast => total == 0 ? 0 : presentLast / total;
  double get ratePrev => total == 0 ? 0 : presentPrev / total;
  bool get notRegistered => total > 0 && registeredLast == 0;
  int get followedCount =>
      followUps.where((f) => f.record?.isReached == true).length;
  int get needCount => followUps.length - followedCount;
}

class _MeetingDashboardPageState extends State<MeetingDashboardPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _green = Color(0xFF548B2A);
  static const Color _red = Color(0xFFC94B55);
  static const Color _orange = Color(0xFFD9822B);
  static const Color _ink = Color(0xFF302942);

  static const Map<String, int> _weekDays = {
    'الاثنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'الأربعاء': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعة': DateTime.friday,
    'السبت': DateTime.saturday,
    'الأحد': DateTime.sunday,
  };

  bool _loading = true;
  String? _error;
  List<_ClassSummary> _summaries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _fmt(DateTime d) => '${d.day}/${d.month}';

  static bool _isPresent(Map<String, bool>? options) {
    if (options == null) return false;
    return options.entries.any((e) =>
        e.value &&
        !StudentModel.isWarningOption(e.key) &&
        !StudentModel.isBirthdayOption(e.key));
  }

  static bool _hasAny(Map<String, bool>? options) =>
      options?.values.any((v) => v) ?? false;

  /// آخر يوم اجتماع (النهارده أو قبله) حسب يوم اجتماع الفصل.
  static DateTime _lastMeetingFor(ClassModel c) {
    final weekday = _weekDays[c.meetingDay.trim()] ?? DateTime.friday;
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    while (date.weekday != weekday) {
      date = DateTime(date.year, date.month, date.day - 1);
    }
    return date;
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final studentsByClass = await StudentRepository()
          .getStudentsForClasses(widget.classes, forceRefresh: force);
      final followUpsByClass = await FollowUpRepository()
          .forClasses(widget.classes.map((c) => c.id));

      final summaries = <_ClassSummary>[];
      for (final c in widget.classes) {
        final students = studentsByClass[c.id] ?? const <StudentModel>[];
        final last = _lastMeetingFor(c);
        final prev = DateTime(last.year, last.month, last.day - 7);
        final lastKey = _key(last);
        final prevKey = _key(prev);
        final latest = FollowUpRepository.latestByStudent(
            followUpsByClass[c.id] ?? const <FollowUpRecord>[]);

        final followUps = <({StudentModel student, FollowUpRecord? record})>[];
        for (final s in students) {
          final absentBoth = !_isPresent(s.attendance[lastKey]) &&
              !_isPresent(s.attendance[prevKey]);
          if (!absentBoth) continue;
          final r = latest[s.id];
          followUps.add((
            student: s,
            record: r != null && !r.createdAt.isBefore(prev) ? r : null,
          ));
        }
        followUps.sort((a, b) {
          final ad = a.record?.isReached == true ? 1 : 0;
          final bd = b.record?.isReached == true ? 1 : 0;
          if (ad != bd) return ad.compareTo(bd); // اللي لسه الأول
          return a.student.name.compareTo(b.student.name);
        });

        summaries.add(_ClassSummary(
          classModel: c,
          total: students.length,
          lastMeeting: last,
          presentLast:
              students.where((s) => _isPresent(s.attendance[lastKey])).length,
          presentPrev:
              students.where((s) => _isPresent(s.attendance[prevKey])).length,
          registeredLast:
              students.where((s) => _hasAny(s.attendance[lastKey])).length,
          followUps: followUps,
        ));
      }
      summaries.sort((a, b) => b.rateLast.compareTo(a.rateLast));
      if (!mounted) return;
      setState(() {
        _summaries = summaries;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل البيانات. اسحب لتحت علشان تحاول تاني.';
        _loading = false;
      });
    }
  }

  bool _onlyPending = true;

  @override
  Widget build(BuildContext context) {
    final notReg = _summaries.where((s) => s.notRegistered).length;
    final need = _summaries.fold<int>(0, (a, s) => a + s.needCount);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
        appBar: AppBar(
          backgroundColor: AppColors.bg(_purple),
          foregroundColor: AppColors.fg(Colors.white),
          centerTitle: true,
          title: const Text('لوحة المتابعة'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: () => _load(force: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: TabBar(
            labelColor: AppColors.fg(Colors.white),
            unselectedLabelColor: AppColors.fg(Colors.white70),
            indicatorColor: Colors.white,
            labelStyle: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w800),
            tabs: [
              const Tab(text: 'الحضور'),
              Tab(text: notReg == 0 ? 'التسجيل' : 'ماسجلوش ($notReg)'),
              Tab(text: need == 0 ? 'الافتقاد' : 'الافتقاد ($need)'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _purple))
            : _error != null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.r),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        SizedBox(height: 12.h),
                        FilledButton.icon(
                          onPressed: () => _load(force: true),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('حاول تاني'),
                        ),
                      ]),
                    ),
                  )
                : TabBarView(children: [
                    _tab([
                      _overview(),
                      SizedBox(height: 16.h),
                      _sectionTitle(Icons.trending_up_rounded,
                          'كل فصل: آخر اجتماع مقارنة باللي قبله'),
                      ..._summaries.map(_attendanceRow),
                    ]),
                    _tab([
                      _sectionTitle(Icons.pending_actions_rounded,
                          'فصول لسه ماسجلتش حضور آخر اجتماع'),
                      _notRegistered(),
                      SizedBox(height: 14.h),
                      _sectionTitle(Icons.task_alt_rounded, 'فصول سجّلت'),
                      _registeredList(),
                    ]),
                    _tab([
                      Row(children: [
                        Expanded(
                          child: Text('الغايبين آخر اجتماعين في كل فصل',
                              style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.fg(_ink))),
                        ),
                        FilterChip(
                          label: const Text('اللي لسه بس'),
                          selected: _onlyPending,
                          onSelected: (v) => setState(() => _onlyPending = v),
                          selectedColor: AppColors.bg(const Color(0xFFFFE9CC)),
                          showCheckmark: true,
                        ),
                      ]),
                      SizedBox(height: 10.h),
                      ..._summaries
                          .where((s) => _onlyPending ? s.needCount > 0 : s.followUps.isNotEmpty)
                          .map(_followUpCard),
                      if (_summaries.every((s) => _onlyPending ? s.needCount == 0 : s.followUps.isEmpty))
                        _okBox(_onlyPending
                            ? 'كل الغايبين اتفقدوا 👏'
                            : 'مفيش حد غايب آخر اجتماعين 🎉'),
                    ]),
                  ]),
      ),
    );
  }

  Widget _tab(List<Widget> children) => RefreshIndicator(
        color: _purple,
        onRefresh: () => _load(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 28.h),
          children: children,
        ),
      );

  Widget _registeredList() {
    final list = _summaries.where((s) => !s.notRegistered).toList();
    if (list.isEmpty) return _note('لسه مفيش فصل سجّل آخر اجتماع.');
    return _card(
      child: Column(children: [
        for (final s in list)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 6.h),
            child: Row(children: [
              Icon(Icons.check_circle_rounded, color: AppColors.fg(_green), size: 20),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(_className(s.classModel),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5.sp, color: AppColors.fg(_ink))),
              ),
              Text('${s.registeredLast} من ${s.total} • ${_fmt(s.lastMeeting)}',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
            ]),
          ),
      ]),
    );
  }

  Widget _note(String text) => Container(
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Text(text, style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.5.sp)),
      );

  Widget _overview() {
    final total = _summaries.fold<int>(0, (a, s) => a + s.total);
    final last = _summaries.fold<int>(0, (a, s) => a + s.presentLast);
    final prev = _summaries.fold<int>(0, (a, s) => a + s.presentPrev);
    final rateLast = total == 0 ? 0.0 : last / total;
    final ratePrev = total == 0 ? 0.0 : prev / total;
    final delta = ((rateLast - ratePrev) * 100).round();
    final notReg = _summaries.where((s) => s.notRegistered).length;
    final need = _summaries.fold<int>(0, (a, s) => a + s.needCount);
    final done = _summaries.fold<int>(0, (a, s) => a + s.followedCount);

    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.grad([Color(0xFF6A47BD), Color(0xFF9679D5)]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('نسبة حضور الاجتماع كله',
              style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
          SizedBox(height: 4.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${(rateLast * 100).round()}%',
                  style: TextStyle(
                      color: AppColors.fg(Colors.white),
                      fontSize: 34.sp,
                      fontWeight: FontWeight.w900)),
              SizedBox(width: 10.w),
              Padding(
                padding: EdgeInsets.only(bottom: 7.h),
                child: _deltaChip(delta, onDark: true),
              ),
              const Spacer(),
              Padding(
                padding: EdgeInsets.only(bottom: 7.h),
                child: Text('$last من $total مخدوم',
                    style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          Row(children: [
            _overviewStat('ماسجلوش', '$notReg فصل',
                notReg == 0 ? Icons.check_circle_rounded : Icons.error_outline_rounded),
            _overviewStat('محتاجين افتقاد', '$need', Icons.hourglass_top_rounded),
            _overviewStat('اتفقدوا', '$done', Icons.verified_rounded),
          ]),
        ],
      ),
    );
  }

  Widget _overviewStat(String label, String value, IconData icon) => Expanded(
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: 3.w),
          padding: EdgeInsets.symmetric(vertical: 9.h, horizontal: 6.w),
          decoration: BoxDecoration(
            color: AppColors.bg(Colors.white.withOpacity(.15)),
            borderRadius: BorderRadius.circular(14.r),
          ),
          child: Column(children: [
            Icon(icon, color: AppColors.fg(Colors.white), size: 18.sp),
            SizedBox(height: 3.h),
            Text(value,
                style: TextStyle(
                    color: AppColors.fg(Colors.white),
                    fontWeight: FontWeight.w900,
                    fontSize: 15.sp)),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.5.sp)),
          ]),
        ),
      );

  Widget _deltaChip(int delta, {bool onDark = false}) {
    final up = delta > 0;
    final same = delta == 0;
    final color = same
        ? (onDark ? Colors.white : Colors.black54)
        : up
            ? (onDark ? const Color(0xFFB8E986) : _green)
            : (onDark ? const Color(0xFFFFB3B8) : _red);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(
          same
              ? Icons.remove_rounded
              : up
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
          size: 15.sp,
          color: AppColors.fg(color)),
      Text(same ? 'زي اللي قبله' : '${delta.abs()}%',
          style: TextStyle(
              color: AppColors.fg(color), fontWeight: FontWeight.w800, fontSize: 12.sp)),
    ]);
  }

  Widget _sectionTitle(IconData icon, String title) => Padding(
        padding: EdgeInsets.only(bottom: 9.h),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(_purple), size: 19.sp),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(title,
                style: TextStyle(
                    fontSize: 14.5.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(_ink))),
          ),
        ]),
      );

  Widget _card({required Widget child}) => Container(
        margin: EdgeInsets.only(bottom: 8.h),
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        ),
        child: child,
      );

  Widget _attendanceRow(_ClassSummary s) {
    final delta = ((s.rateLast - s.ratePrev) * 100).round();
    final color = s.rateLast >= .75
        ? _green
        : s.rateLast >= .5
            ? _orange
            : _red;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(_className(s.classModel),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5.sp,
                      color: AppColors.fg(_ink))),
            ),
            Text('${(s.rateLast * 100).round()}%',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15.sp,
                    color: AppColors.fg(color))),
            SizedBox(width: 8.w),
            _deltaChip(delta),
          ]),
          SizedBox(height: 7.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(6.r),
            child: Stack(children: [
              LinearProgressIndicator(
                value: s.ratePrev,
                minHeight: 8.h,
                backgroundColor: AppColors.bg(const Color(0xFFF0EDF6)),
                valueColor: const AlwaysStoppedAnimation(Color(0xFFDCD3EE)),
              ),
              LinearProgressIndicator(
                value: s.rateLast,
                minHeight: 8.h,
                backgroundColor: Colors.transparent,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ]),
          ),
          SizedBox(height: 5.h),
          Text(
            'آخر اجتماع (${_fmt(s.lastMeeting)}): ${s.presentLast} من ${s.total}  •  '
            'اللي قبله: ${s.presentPrev} من ${s.total}',
            style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black54)),
          ),
        ],
      ),
    );
  }

  Widget _notRegistered() {
    final list = _summaries.where((s) => s.notRegistered).toList();
    if (list.isEmpty) return _okBox('كل الفصول سجّلت حضور آخر اجتماع ✓');
    return _card(
      child: Column(
        children: [
          for (final s in list)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppColors.bg(Color(0xFFFDECEC)),
                child: Icon(Icons.edit_calendar_rounded, color: AppColors.fg(_red)),
              ),
              title: Text(_className(s.classModel),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                  'مفيش أي تسجيل يوم ${s.classModel.meetingDay} ${_fmt(s.lastMeeting)} • ${s.total} مخدوم'),
            ),
        ],
      ),
    );
  }

  Widget _followUpCard(_ClassSummary s) {
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.symmetric(horizontal: 12.w),
          childrenPadding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 10.h),
          title: Text(_className(s.classModel),
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 13.5.sp, color: AppColors.fg(_ink))),
          subtitle: Padding(
            padding: EdgeInsets.only(top: 4.h),
            child: Wrap(spacing: 6.w, runSpacing: 4.h, children: [
              _pill('${s.needCount} لسه', _orange),
              _pill('${s.followedCount} اتفقدوا', _green),
            ]),
          ),
          initiallyExpanded: s.needCount > 0,
          children: [
            for (final f in s.followUps)
              if (!_onlyPending || f.record?.isReached != true)
                _followUpRow(f.student, f.record),
          ],
        ),
      ),
    );
  }

  Widget _followUpRow(StudentModel student, FollowUpRecord? r) {
    final reached = r?.isReached == true;
    final color = r == null ? _orange : FollowUpRecord.colorOf(r.status);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 2.h),
            child: Icon(
              r == null
                  ? Icons.hourglass_top_rounded
                  : FollowUpRecord.iconOf(r.status),
              size: 18.sp,
              color: AppColors.fg(color),
            ),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(student.name,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5.sp,
                        color: AppColors.fg(_ink))),
                Text(
                  r == null
                      ? 'لسه ماتفقدش'
                      : '${FollowUpRecord.labelOf(r.status)} • ${_fmt(r.createdAt)}'
                          '${r.byName.isNotEmpty ? ' • ${r.byName}' : ''}'
                          '${r.note.isNotEmpty ? '\n${r.note}' : ''}',
                  style: TextStyle(
                      fontSize: 11.sp,
                      height: 1.4,
                      color: AppColors.fg(reached ? Colors.black54 : color)),
                ),
              ],
            ),
          ),
          if (!reached && ContactActions.canCall(student.phone)) ...[
            IconButton(
              tooltip: 'اتصال',
              visualDensity: VisualDensity.compact,
              onPressed: () => ContactActions.call(student.phone),
              icon: Icon(Icons.call_rounded, color: AppColors.fg(Colors.green.shade700), size: 20.sp),
            ),
            IconButton(
              tooltip: 'واتساب',
              visualDensity: VisualDensity.compact,
              onPressed: () => ContactActions.whatsApp(student.phone,
                  'أهلاً يا ${student.name.trim().split(' ').first} 💜\nوحشتنا في الاجتماع! إن شاء الله نشوفك المرة الجاية 🙏'),
              icon: Icon(Icons.chat_rounded, color: AppColors.fg(const Color(0xFF1FA855)), size: 20.sp),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withOpacity(.12)),
          borderRadius: BorderRadius.circular(9.r),
        ),
        child: Text(text,
            style: TextStyle(
                color: AppColors.fg(color), fontSize: 11.sp, fontWeight: FontWeight.w800)),
      );

  Widget _okBox(String text) => Container(
        margin: EdgeInsets.only(bottom: 8.h),
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.bg(const Color(0xFFEAF6E5)),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, color: AppColors.fg(_green)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: AppColors.fg(const Color(0xFF2F6B1E)),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5.sp)),
          ),
        ]),
      );

  static String _className(ClassModel c) {
    final short = c.shortName;
    final name = short.isNotEmpty ? short : c.className;
    return c.churchName.isNotEmpty ? '$name — ${c.churchName}' : name;
  }
}
