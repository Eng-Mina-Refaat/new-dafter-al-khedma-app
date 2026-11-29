import 'package:absence_management/core/app_colors.dart';
import 'dart:math' as math;

import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// سجل نقاط المخدوم: إجمالي نقاطه، رسم بنقاطه شهر بشهر، وكروت كل يوم.
class PointsHistoryPage extends StatefulWidget {
  final StudentModel student;
  const PointsHistoryPage({super.key, required this.student});

  @override
  State<PointsHistoryPage> createState() => _PointsHistoryPageState();
}

class _PointsHistoryPageState extends State<PointsHistoryPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _red = Color(0xFFC94B55);
  static const List<String> _months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  static const List<String> _days = [
    'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد',
  ];

  Map<String, int> _cardPoints = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cls = await ClassRepository().getClassById(widget.student.classId);
      _cardPoints = cls?.cardPoints ?? const {};
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  int _dayPoints(Map<String, bool> options) {
    var total = 0;
    options.forEach((option, checked) {
      if (checked) total += StudentModel.optionValue(option, _cardPoints);
    });
    return total;
  }

  /// النقاط لكل شهر (yyyy-MM) من الحضور.
  Map<String, int> _byMonth() {
    final result = <String, int>{};
    widget.student.attendance.forEach((date, options) {
      if (date.length < 7) return;
      final key = date.substring(0, 7);
      final pts = _dayPoints(options);
      if (options.values.any((v) => v)) {
        result[key] = (result[key] ?? 0) + pts;
      }
    });
    return result;
  }

  /// آخر 6 شهور (من الأقدم للأحدث).
  List<String> _lastMonths(int count) {
    final now = DateTime.now();
    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final d = DateTime(now.year, now.month - i);
          return '${d.year}-${d.month.toString().padLeft(2, '0')}';
        }(),
    ];
  }

  String _monthName(String key) {
    final m = int.tryParse(key.substring(5, 7)) ?? 1;
    return _months[m - 1];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final total = _cardPoints.isEmpty ? s.points : s.computePoints(_cardPoints);
    final byMonth = _byMonth();
    final counts = s.cardCounts();
    final attended = s.attendance.values.where((o) => o.entries.any((e) =>
        e.value &&
        !StudentModel.isWarningOption(e.key) &&
        !StudentModel.isBirthdayOption(e.key))).length;
    final now = DateTime.now();
    final thisMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // الأيام المسجّلة مرتبة من الأحدث، متجمعة بالشهر
    final dates = s.attendance.keys
        .where((d) => s.attendance[d]!.values.any((v) => v))
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final datesByMonth = <String, List<String>>{};
    for (final d in dates) {
      if (d.length < 7) continue;
      datesByMonth.putIfAbsent(d.substring(0, 7), () => []).add(d);
    }

    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: const Text('نقاطي'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : ListView(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 28.h),
              children: [
                _header(total, byMonth[thisMonthKey] ?? 0, attended, s.warningsCount),
                SizedBox(height: 18.h),
                _title('نقاطك شهر بشهر'),
                _chart(byMonth),
                if (counts.isNotEmpty) ...[
                  SizedBox(height: 18.h),
                  _title('كروتك كلها'),
                  Wrap(
                    spacing: 7.w,
                    runSpacing: 7.h,
                    children: [
                      for (final e in (counts.entries.toList()
                        ..sort((a, b) => b.value.compareTo(a.value))))
                        _cardChip(e.key, e.value),
                    ],
                  ),
                ],
                SizedBox(height: 18.h),
                _title('التفاصيل'),
                if (datesByMonth.isEmpty)
                  _note('لسه مفيش كروت متسجّلة. احضر الاجتماع واجمع نقاط! 💪')
                else
                  for (final entry in datesByMonth.entries)
                    _monthTile(entry.key, entry.value, byMonth[entry.key] ?? 0,
                        initiallyExpanded: entry.key == thisMonthKey),
              ],
            ),
    );
  }

  Widget _header(int total, int thisMonth, int attended, int warnings) =>
      Container(
        padding: EdgeInsets.all(18.r),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.grad([Color(0xFF6A47BD), Color(0xFF9679D5)]),
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(22.r),
        ),
        child: Column(children: [
          Text('مجموع نقاطك',
              style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
          Text('$total',
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontSize: 40.sp,
                  fontWeight: FontWeight.w900)),
          SizedBox(height: 10.h),
          Row(children: [
            _stat('الشهر ده', '$thisMonth'),
            _stat('اجتماعات حضرتها', '$attended'),
            _stat('تحذيرات', '$warnings'),
          ]),
        ]),
      );

  Widget _stat(String label, String value) => Expanded(
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: 3.w),
          padding: EdgeInsets.symmetric(vertical: 8.h),
          decoration: BoxDecoration(
            color: AppColors.bg(Colors.white.withOpacity(.15)),
            borderRadius: BorderRadius.circular(13.r),
          ),
          child: Column(children: [
            Text(value,
                style: TextStyle(
                    color: AppColors.fg(Colors.white),
                    fontWeight: FontWeight.w900,
                    fontSize: 16.sp)),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.5.sp)),
          ]),
        ),
      );

  Widget _title(String text) => Padding(
        padding: EdgeInsets.only(bottom: 9.h),
        child: Text(text,
            style: TextStyle(
                fontSize: 15.sp, fontWeight: FontWeight.w900, color: AppColors.fg(_ink))),
      );

  Widget _note(String text) => Container(
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
            color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(14.r)),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.5.sp)),
      );

  /// رسم أعمدة بسيط لآخر 6 شهور.
  Widget _chart(Map<String, int> byMonth) {
    final months = _lastMonths(6);
    final values = months.map((m) => byMonth[m] ?? 0).toList();
    final maxV = math.max(1, values.fold<int>(0, (a, b) => math.max(a, b)));
    return Container(
      height: 190.h,
      padding: EdgeInsets.fromLTRB(10.w, 14.h, 10.w, 8.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < months.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${values[i]}',
                      style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg(values[i] < 0 ? _red : _ink))),
                  SizedBox(height: 4.h),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: math.max(0, values[i]) / maxV),
                    duration: Duration(milliseconds: 500 + i * 80),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Container(
                      height: math.max(4.0, 120.h * v),
                      margin: EdgeInsets.symmetric(horizontal: 7.w),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: AppColors.grad(i == months.length - 1
                              ? const [Color(0xFF82AD2E), Color(0xFFA8CF5A)]
                              : const [Color(0xFF7552C8), Color(0xFFA48BE0)]),
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Text(_monthName(months[i]),
                      style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black54))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cardChip(String card, int count) {
    final warning = StudentModel.isWarningOption(card);
    final color = warning ? _red : _purple;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: AppColors.bg(color.withOpacity(.10)),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text('$card × $count',
          style: TextStyle(
              color: AppColors.fg(color), fontWeight: FontWeight.w800, fontSize: 12.sp)),
    );
  }

  Widget _monthTile(String month, List<String> dates, int points,
      {bool initiallyExpanded = false}) {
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
          initiallyExpanded: initiallyExpanded,
          title: Text('${_monthName(month)} ${month.substring(0, 4)}',
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14.sp, color: AppColors.fg(_ink))),
          subtitle: Text('${dates.length} يوم • $points نقطة',
              style: TextStyle(fontSize: 11.5.sp, color: AppColors.fg(Colors.black54))),
          childrenPadding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 10.h),
          children: [
            for (final d in dates) _dayRow(d),
          ],
        ),
      ),
    );
  }

  Widget _dayRow(String date) {
    final options = widget.student.attendance[date] ?? const <String, bool>{};
    final parsed = DateTime.tryParse(date);
    final label = parsed == null
        ? date
        : '${_days[parsed.weekday - 1]} ${parsed.day}/${parsed.month}';
    final checked = options.entries.where((e) => e.value).map((e) => e.key);
    final pts = _dayPoints(options);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92.w,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12.sp, fontWeight: FontWeight.w700, color: AppColors.fg(_ink))),
          ),
          Expanded(
            child: Wrap(spacing: 4.w, runSpacing: 4.h, children: [
              for (final c in checked)
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
                  decoration: BoxDecoration(
                    color: AppColors.bg(StudentModel.isWarningOption(c)
                        ? const Color(0xFFFDECEC)
                        : const Color(0xFFF1ECFA)),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(c,
                      style: TextStyle(
                          fontSize: 10.5.sp,
                          color: AppColors.fg(StudentModel.isWarningOption(c)
                              ? _red
                              : _purple))),
                ),
            ]),
          ),
          Text('${pts >= 0 ? '+' : ''}$pts',
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13.sp,
                  color: AppColors.fg(pts < 0 ? _red : const Color(0xFF548B2A)))),
        ],
      ),
    );
  }
}
