import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// متابعة تسجيل الكروت لكل فصول أمين الاجتماع:
/// مين سجّل آخر اجتماع ومين لسه، ومواعيد الاجتماعات اللي مفيهاش أي بيانات.
/// الصفحة للقراءة فقط.
class RegistrationTrackingPage extends StatefulWidget {
  final List<ClassModel> classes;

  const RegistrationTrackingPage({super.key, required this.classes});

  @override
  State<RegistrationTrackingPage> createState() =>
      _RegistrationTrackingPageState();
}

class _ClassTracking {
  final ClassModel classModel;
  final int studentsCount;

  /// مواعيد الاجتماعات في الفترة (من الأحدث للأقدم) + عدد المخدومين المسجلين في كل ميعاد.
  final List<({DateTime date, int registered})> meetings;

  const _ClassTracking(this.classModel, this.studentsCount, this.meetings);

  ({DateTime date, int registered})? get lastMeeting =>
      meetings.isEmpty ? null : meetings.first;

  bool get registeredLast => (lastMeeting?.registered ?? 0) > 0;

  List<DateTime> get missingDates =>
      meetings.where((m) => m.registered == 0).map((m) => m.date).toList();

  DateTime? get lastRegisteredDate {
    for (final m in meetings) {
      if (m.registered > 0) return m.date;
    }
    return null;
  }
}

class _RegistrationTrackingPageState extends State<RegistrationTrackingPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _green = Color(0xFF548B2A);
  static const Color _red = Color(0xFFC94B55);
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

  int _weeks = 8;
  bool _loading = true;
  String? _error;
  final Map<String, List<StudentModel>> _students = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = StudentRepository();
      final loaded = await repo.getStudentsForClasses(widget.classes);
      for (final c in widget.classes) {
        _students[c.id] = loaded[c.id] ?? <StudentModel>[];
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'تعذر تحميل بيانات الفصول';
          _loading = false;
        });
      }
    }
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _format(DateTime d) => '${d.day}/${d.month}';

  _ClassTracking _track(ClassModel classModel) {
    final students = _students[classModel.id] ?? const <StudentModel>[];
    final weekday = _weekDays[classModel.meetingDay.trim()] ?? DateTime.friday;
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    while (date.weekday != weekday) {
      date = DateTime(date.year, date.month, date.day - 1);
    }
    final meetings = <({DateTime date, int registered})>[];
    for (var i = 0; i < _weeks; i++) {
      final key = _key(date);
      final registered = students
          .where((s) => s.attendance[key]?.values.any((v) => v) ?? false)
          .length;
      meetings.add((date: date, registered: registered));
      date = DateTime(date.year, date.month, date.day - 7);
    }
    return _ClassTracking(classModel, students.length, meetings);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('متابعة تسجيل الفصول',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: _purple));
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, style: TextStyle(color: AppColors.fg(Colors.black54))),
          const SizedBox(height: 10),
          ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ]),
      );
    }

    final tracking = widget.classes.map(_track).toList()
      ..sort((a, b) {
        // اللي ماسجلش الأول، وبعدين حسب عدد المواعيد الفاضية
        if (a.registeredLast != b.registeredLast) return a.registeredLast ? 1 : -1;
        return b.missingDates.length.compareTo(a.missingDates.length);
      });
    final done = tracking.where((t) => t.registeredLast).toList();
    final pending = tracking.where((t) => !t.registeredLast).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 28.h),
        children: [
          _summary(done.length, tracking.length),
          SizedBox(height: 12.h),
          _periodSelector(),
          SizedBox(height: 14.h),
          if (pending.isNotEmpty) ...[
            _sectionTitle('لسه ماسجلوش آخر اجتماع', pending.length, _red),
            ...pending.map(_classCard),
            SizedBox(height: 8.h),
          ],
          if (done.isNotEmpty) ...[
            _sectionTitle('سجلوا آخر اجتماع', done.length, _green),
            ...done.map(_classCard),
          ],
        ],
      ),
    );
  }

  Widget _summary(int done, int total) {
    final ratio = total == 0 ? 0.0 : done / total;
    return Container(
      padding: EdgeInsets.all(18.r),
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
          Row(children: [
            Icon(Icons.fact_check_rounded, color: AppColors.fg(Colors.white), size: 26.sp),
            SizedBox(width: 10.w),
            Expanded(
              child: Text('تسجيل آخر اجتماع',
                  style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 17.sp, fontWeight: FontWeight.w800)),
            ),
            Text('$done / $total',
                style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 22.sp, fontWeight: FontWeight.w900)),
          ]),
          SizedBox(height: 12.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(20.r),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 9.h,
              backgroundColor: AppColors.bg(Colors.white24),
              color: const Color(0xFFB5E07A),
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            total == done
                ? 'كل الفصول سجلت آخر اجتماع 👏'
                : '${total - done} فصل لسه ماسجلش بيانات آخر اجتماع',
            style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp),
          ),
        ],
      ),
    );
  }

  Widget _periodSelector() {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(16.r)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('الفترة اللي بنراجعها',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.sp, color: AppColors.fg(_ink))),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 8.w,
            children: [4, 8, 12].map((weeks) {
              final selected = _weeks == weeks;
              return ChoiceChip(
                label: Text('آخر $weeks اجتماعات'),
                selected: selected,
                onSelected: (_) => setState(() => _weeks = weeks),
                selectedColor: AppColors.bg(const Color(0xFFEDE7FA)),
                backgroundColor: AppColors.bg(Colors.white),
                labelStyle: TextStyle(
                  color: AppColors.fg(selected ? const Color(0xFF6040AD) : Colors.black87),
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  fontSize: 12.sp,
                ),
                side: BorderSide(color: AppColors.line(selected ? const Color(0xFFB8A8E0) : const Color(0xFFE8E4EF))),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, int count, Color color) => Padding(
        padding: EdgeInsets.only(bottom: 8.h),
        child: Row(children: [
          Container(width: 4.w, height: 18.h, decoration: BoxDecoration(color: AppColors.bg(color), borderRadius: BorderRadius.circular(4))),
          SizedBox(width: 8.w),
          Text(title, style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
          const Spacer(),
          Text('$count فصل', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
        ]),
      );

  Widget _classCard(_ClassTracking t) {
    final last = t.lastMeeting;
    final missing = t.missingDates;
    final lastRegistered = t.lastRegisteredDate;
    final color = t.registeredLast ? _green : _red;
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.line(color.withOpacity(.25))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 18.r,
              backgroundColor: AppColors.bg(color.withOpacity(.12)),
              child: Icon(t.registeredLast ? Icons.check_rounded : Icons.priority_high_rounded,
                  color: AppColors.fg(color), size: 20.sp),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    t.classModel.shortName.isEmpty
                        ? t.classModel.className
                        : '${t.classModel.className} - ${t.classModel.shortName}',
                    style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                Text('يوم ${t.classModel.meetingDay} • ${t.studentsCount} مخدوم',
                    style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              ]),
            ),
          ]),
          SizedBox(height: 10.h),
          if (last != null)
            Text(
              t.registeredLast
                  ? 'آخر اجتماع (${_format(last.date)}): اتسجل ${last.registered} من ${t.studentsCount}'
                  : 'آخر اجتماع (${_format(last.date)}): لسه مفيش بيانات',
              style: TextStyle(fontSize: 12.sp, color: AppColors.fg(color), fontWeight: FontWeight.w700),
            ),
          if (!t.registeredLast)
            Padding(
              padding: EdgeInsets.only(top: 4.h),
              child: Text(
                lastRegistered == null
                    ? 'مفيش أي تسجيل في الفترة دي'
                    : 'آخر تسجيل كان يوم ${_format(lastRegistered)}',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54)),
              ),
            ),
          SizedBox(height: 10.h),
          if (missing.isEmpty)
            Row(children: [
              Icon(Icons.verified_rounded, color: AppColors.fg(_green), size: 16.sp),
              SizedBox(width: 5.w),
              Text('كل مواعيد الفترة متسجلة', style: TextStyle(fontSize: 11.sp, color: AppColors.fg(_green), fontWeight: FontWeight.w700)),
            ])
          else ...[
            Text('مواعيد مفيهاش أي بيانات (${missing.length}):',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54), fontWeight: FontWeight.w700)),
            SizedBox(height: 6.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              children: missing
                  .map((d) => Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: AppColors.bg(const Color(0xFFFFF0F0)),
                          borderRadius: BorderRadius.circular(9.r),
                        ),
                        child: Text(_format(d),
                            style: TextStyle(fontSize: 11.sp, color: AppColors.fg(_red), fontWeight: FontWeight.w700)),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
