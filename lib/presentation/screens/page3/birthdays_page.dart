import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/birthdays.dart';
import 'package:absence_management/core/contact_actions.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// أعياد ميلاد مخدومين الفصل: الشهر ده، الأسبوع الجاي، وكل الشهور.
/// مع زرار تهنئة على واتساب برسالة جاهزة.
class BirthdaysPage extends StatefulWidget {
  final String classId;
  const BirthdaysPage({super.key, required this.classId});

  @override
  State<BirthdaysPage> createState() => _BirthdaysPageState();
}

class _BirthdaysPageState extends State<BirthdaysPage> {
  static const Color _orange = Color(0xFFE0663B);
  static const Color _ink = Color(0xFF302942);

  bool _loading = true;
  String? _error;
  List<StudentModel> _students = [];
  String _className = '';
  String _meetingDay = 'الجمعة';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final students = await StudentRepository().getStudents(widget.classId);
      final cls = await ClassRepository().getClassById(widget.classId);
      if (!mounted) return;
      setState(() {
        _students = students;
        _className = cls?.shortName ?? '';
        _meetingDay = cls?.meetingDay ?? 'الجمعة';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل أعياد الميلاد';
        _loading = false;
      });
    }
  }

  Future<void> _greet(StudentModel s) async {
    final ok = await ContactActions.whatsApp(
        s.phone, Birthdays.greeting(s, className: _className));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر فتح واتساب')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final valid = _students.where(Birthdays.hasValidBirthDate).toList();
    final missing = _students.length - valid.length;
    final thisMonth = Birthdays.inMonth(_students, now.month);
    final soon = valid.where((s) => Birthdays.daysUntil(s) <= 7).toList()
      ..sort((a, b) => Birthdays.daysUntil(a).compareTo(Birthdays.daysUntil(b)));
    final weekday = Birthdays.weekDays[_meetingDay.trim()] ?? DateTime.friday;
    final celebration =
        Birthdays.lastWeekdayOfMonth(now.year, now.month, weekday);

    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        centerTitle: true,
        title: const Text('أعياد الميلاد'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 28.h),
                    children: [
                      _header(thisMonth.length, celebration),
                      if (soon.isNotEmpty) ...[
                        _title(Icons.upcoming_rounded, 'خلال الأسبوع الجاي'),
                        ...soon.map((s) => _tile(s, highlight: true)),
                      ],
                      _title(Icons.cake_rounded,
                          'شهر ${Birthdays.monthNames[now.month - 1]} (${thisMonth.length})'),
                      if (thisMonth.isEmpty)
                        _note('مفيش أعياد ميلاد الشهر ده.')
                      else
                        ...thisMonth.map((s) => _tile(s)),
                      for (var i = 1; i < 12; i++) ...[
                        () {
                          final month = (now.month - 1 + i) % 12 + 1;
                          final list = Birthdays.inMonth(_students, month);
                          if (list.isEmpty) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _title(Icons.calendar_month_rounded,
                                  'شهر ${Birthdays.monthNames[month - 1]} (${list.length})'),
                              ...list.map((s) => _tile(s, compact: true)),
                            ],
                          );
                        }(),
                      ],
                      if (missing > 0)
                        _note(
                            '$missing مخدوم تاريخ ميلادهم مش متسجّل — تقدر تضيفه من «بيانات المخدومين».'),
                    ],
                  ),
                ),
    );
  }

  Widget _header(int count, DateTime celebration) => Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.grad([Color(0xFFE0663B), Color(0xFFF2A65A)]),
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(22.r),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count عيد ميلاد الشهر ده',
                    style: TextStyle(
                        color: AppColors.fg(Colors.white),
                        fontSize: 19.sp,
                        fontWeight: FontWeight.w900)),
                SizedBox(height: 5.h),
                Text(
                  'الاحتفال: آخر $_meetingDay في الشهر (${celebration.day}/${celebration.month}).\n'
                  'هيوصلك إشعار بالأسماء يومها.',
                  style: TextStyle(
                      color: AppColors.fg(Colors.white.withOpacity(.92)),
                      fontSize: 12.sp,
                      height: 1.5),
                ),
              ],
            ),
          ),
          Icon(Icons.celebration_rounded,
              color: AppColors.fg(Colors.white.withOpacity(.9)), size: 44.sp),
        ]),
      );

  Widget _title(IconData icon, String text) => Padding(
        padding: EdgeInsets.fromLTRB(4.w, 18.h, 4.w, 8.h),
        child: Row(children: [
          Icon(icon, size: 18.sp, color: AppColors.fg(_orange)),
          SizedBox(width: 6.w),
          Text(text,
              style: TextStyle(
                  fontSize: 14.5.sp,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg(_ink))),
        ]),
      );

  Widget _note(String text) => Container(
        margin: EdgeInsets.only(top: 6.h),
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Text(text,
            style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp)),
      );

  Widget _tile(StudentModel s, {bool highlight = false, bool compact = false}) {
    final days = Birthdays.daysUntil(s);
    final isToday = days == 0;
    final when = isToday
        ? 'النهارده 🎉'
        : days == 1
            ? 'بكرة'
            : days <= 7
                ? 'بعد $days أيام'
                : '${s.birthDate.day}/${s.birthDate.month}';
    final canWhatsApp = ContactActions.whatsAppNumber(s.phone) != null;
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: compact ? 6.h : 10.h),
      decoration: BoxDecoration(
        color: AppColors.bg(isToday ? const Color(0xFFFFF1E8) : Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
            color: AppColors.line(highlight || isToday
                ? const Color(0xFFF6C9A8)
                : const Color(0xFFECE8F4))),
      ),
      child: Row(children: [
        Container(
          width: 46.r,
          padding: EdgeInsets.symmetric(vertical: 5.h),
          decoration: BoxDecoration(
            color: AppColors.bg(_orange.withOpacity(.12)),
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: Column(children: [
            Text('${s.birthDate.day}',
                style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w900,
                    color: AppColors.fg(_orange))),
            Text(Birthdays.monthNames[s.birthDate.month - 1],
                style: TextStyle(fontSize: 9.sp, color: AppColors.fg(_orange))),
          ]),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.name,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5.sp,
                      color: AppColors.fg(_ink))),
              Text('$when • هيكمّل ${Birthdays.turningAge(s)} سنة',
                  style: TextStyle(
                      fontSize: 11.sp,
                      color: AppColors.fg(isToday ? _orange : Colors.black54),
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500)),
            ],
          ),
        ),
        IconButton(
          tooltip: 'تهنئة واتساب',
          onPressed: canWhatsApp ? () => _greet(s) : null,
          icon: Icon(Icons.chat_rounded,
              color: AppColors.fg(canWhatsApp ? const Color(0xFF1FA855) : Colors.black26)),
        ),
      ]),
    );
  }
}
