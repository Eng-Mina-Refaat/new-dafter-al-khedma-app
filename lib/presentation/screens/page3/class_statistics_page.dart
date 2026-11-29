import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// إحصائيات الفصل: نسبة حضور كل مخدوم لكل كارت (اجتماع، قداس، تناول، مشاركة...).
/// الصفحة للقراءة فقط ومش بتعدّل أي بيانات.
class ClassStatisticsPage extends StatefulWidget {
  final String classId;

  const ClassStatisticsPage({super.key, required this.classId});

  @override
  State<ClassStatisticsPage> createState() => _ClassStatisticsPageState();
}

class _OptionStat {
  final String option;
  final int attended;
  final int total;

  const _OptionStat(this.option, this.attended, this.total);

  double get percent => total == 0 ? 0 : attended * 100 / total;
}

class _StudentStat {
  final StudentModel student;
  final List<_OptionStat> options;
  final int warnings;

  const _StudentStat(this.student, this.options, this.warnings);

  double get average {
    if (options.isEmpty) return 0;
    double sum = 0;
    for (final o in options) {
      sum += o.percent;
    }
    return sum / options.length;
  }
}

class _ClassStats {
  final int meetingsCount;
  final List<String> options;
  final List<_StudentStat> students;

  const _ClassStats(this.meetingsCount, this.options, this.students);
}

class _ClassStatisticsPageState extends State<ClassStatisticsPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _green = Color(0xFF82ad2e);

  bool _loading = true;
  String? _error;
  List<StudentModel> _students = [];
  List<String> _options = [];

  /// الفترة بعدد الاجتماعات (آخر 4 / 8 / 12)، و0 = كل الاجتماعات.
  static const List<int> _periodOptions = [4, 8, 12, 0];
  int _periodMeetings = 4;
  String _meetingDay = 'الجمعة';

  /// الترتيب: 'alpha' أبجدي، 'low' الأقل التزامًا، أو اسم كارت (الأعلى في الكارت ده أولًا).
  String _sort = 'alpha';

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
      final students = await StudentRepository().getStudents(widget.classId);
      final classModel = await ClassRepository().getClassById(widget.classId);
      if (!mounted) return;
      setState(() {
        _students = students;
        _options = classModel?.attendanceOptions ?? [];
        _meetingDay = classModel?.meetingDay ?? 'الجمعة';
        if (_sort != 'alpha' && _sort != 'low' && !_options.contains(_sort)) {
          _sort = 'alpha';
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'حدث خطأ أثناء تحميل البيانات';
        _loading = false;
      });
    }
  }

  bool _isBirthday(String option) =>
      option == 'عيد الميلاد' || option == 'عيد ميلاد';

  /// اسم يوم الاجتماع بالجمع (مثال: جمع، آحاد) لعرضه في الفلتر.
  String get _meetingDayPlural => switch (_meetingDay.trim()) {
        'الجمعة' => 'جمع',
        'السبت' => 'سبوت',
        'الأحد' => 'آحاد',
        'الاثنين' => 'اثانين',
        'الثلاثاء' => 'ثلاثاوات',
        'الأربعاء' => 'أربعاوات',
        'الخميس' => 'خمسان',
        _ => 'اجتماعات',
      };

  _ClassStats _computeStats() {
    // الاجتماعات اللي اتسجل فيها حضور فعلًا (أي مخدوم عليه علامة) لحد النهارده
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final Set<String> allHeld = {};
    for (final s in _students) {
      s.attendance.forEach((date, options) {
        final d = DateTime.tryParse(date);
        if (d == null || d.isAfter(today)) return;
        if (options.values.any((v) => v)) allHeld.add(date);
      });
    }
    // آخر N اجتماع حسب الفلتر
    final sortedHeld = allHeld.toList()..sort((a, b) => b.compareTo(a));
    final Set<String> held = (_periodMeetings == 0
            ? sortedHeld
            : sortedHeld.take(_periodMeetings))
        .toSet();

    // الكروت اللي هتتحسب (من غير التحذير وعيد الميلاد)
    List<String> options = List<String>.from(_options);
    if (options.isEmpty) {
      final Set<String> found = {};
      for (final s in _students) {
        for (final m in s.attendance.values) {
          found.addAll(m.keys);
        }
      }
      options = found.toList();
    }
    options = options
        .where((o) => !StudentModel.isWarningOption(o) && !_isBirthday(o))
        .toList();

    final stats = <_StudentStat>[];
    for (final s in _students) {
      final optionStats = options.map((option) {
        int attended = 0;
        for (final date in held) {
          if (s.attendance[date]?[option] == true) attended++;
        }
        return _OptionStat(option, attended, held.length);
      }).toList();

      int warnings = 0;
      s.attendance.forEach((date, opts) {
        if (!held.contains(date)) return;
        opts.forEach((option, checked) {
          if (checked && StudentModel.isWarningOption(option)) warnings++;
        });
      });

      stats.add(_StudentStat(s, optionStats, warnings));
    }

    int attendedIn(_StudentStat stat, String option) {
      for (final o in stat.options) {
        if (o.option == option) return o.attended;
      }
      // كارت مش بيتحسب في النسب (زي التحذير): نعد مرات الحصول عليه في الفترة
      var count = 0;
      for (final date in held) {
        if (stat.student.attendance[date]?[option] == true) count++;
      }
      return count;
    }

    if (_sort == 'low') {
      stats.sort((a, b) => a.average.compareTo(b.average));
    } else if (_sort != 'alpha') {
      stats.sort((a, b) {
        final byCard = attendedIn(b, _sort).compareTo(attendedIn(a, _sort));
        return byCard != 0 ? byCard : a.student.name.compareTo(b.student.name);
      });
    } else {
      stats.sort((a, b) => a.student.name.compareTo(b.student.name));
    }

    return _ClassStats(held.length, options, stats);
  }

  Color _colorFor(double percent) {
    if (percent >= 75) return _green;
    if (percent >= 50) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        centerTitle: true,
        title: Text(
          'إحصائيات الفصل',
          style: TextStyle(
              fontSize: 20.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.fg(Colors.white)),
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: Icon(Icons.refresh_rounded, color: AppColors.fg(Colors.white)),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _purple),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!,
                style: TextStyle(color: AppColors.fg(Colors.black87), fontSize: 16.sp)),
            SizedBox(height: 12.h),
            ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ],
        ),
      );
    }
    if (_students.isEmpty) {
      return Center(
        child: Text('لا يوجد مخدومين في الفصل',
            style: TextStyle(
                color: AppColors.fg(Colors.black87),
                fontSize: 17.sp,
                fontWeight: FontWeight.bold)),
      );
    }

    final stats = _computeStats();

    return ListView(
      padding: EdgeInsets.all(12.r),
      children: [
        _buildFilters(),
        SizedBox(height: 10.h),
        if (stats.meetingsCount == 0)
          _whiteCard(
            child: Padding(
              padding: EdgeInsets.all(8.r),
              child: Text(
                'مفيش حضور متسجل في الفترة دي.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 15.sp, fontWeight: FontWeight.bold),
              ),
            ),
          )
        else ...[
          _buildClassSummary(stats),
          SizedBox(height: 10.h),
          ...stats.students.map(_buildStudentCard),
        ],
      ],
    );
  }

  Widget _whiteCard({required Widget child}) {
    return Card(
      color: AppColors.bg(Colors.white),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
      child: Padding(padding: EdgeInsets.all(12.r), child: child),
    );
  }

  /// الفلاتر في قائمتين منسدلتين (الفترة + الترتيب) بدل زراير كتير.
  Widget _buildFilters() {
    final sortOptions = <(String, String)>[
      ('alpha', 'ترتيب أبجدي'),
      ('low', 'الأقل التزامًا أولًا'),
      ..._options
          .where((o) => !_isBirthday(o))
          .map((o) => (o, 'الأكثر في: $o')),
    ];
    final sortValue =
        sortOptions.any((o) => o.$1 == _sort) ? _sort : sortOptions.first.$1;
    return _whiteCard(
      child: Row(
        children: [
          Expanded(
            child: _dropdown<int>(
              label: 'الفترة',
              icon: Icons.date_range_rounded,
              value: _periodMeetings,
              items: [
                for (final count in _periodOptions)
                  DropdownMenuItem(
                    value: count,
                    child: Text(count == 0
                        ? 'كل الاجتماعات'
                        : 'آخر $count $_meetingDayPlural'),
                  ),
              ],
              onChanged: (v) => setState(() => _periodMeetings = v),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: _dropdown<String>(
              label: 'الترتيب',
              icon: Icons.sort_rounded,
              value: sortValue,
              items: [
                for (final option in sortOptions)
                  DropdownMenuItem(
                    value: option.$1,
                    child: Text(option.$2, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _sort = v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required IconData icon,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T> onChanged,
  }) {
    return DropdownButtonFormField<T>(
      value: value,
      isExpanded: true,
      items: items,
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
      style: TextStyle(fontSize: 12.5.sp, color: AppColors.fg(const Color(0xFF302942))),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.fg(_purple), size: 19.sp),
        isDense: true,
        filled: true,
        fillColor: AppColors.bg(const Color(0xFFF6F5FA)),
        contentPadding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 10.h),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12.r),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildClassSummary(_ClassStats stats) {
    return _whiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ملخص الفصل',
              style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.bold)),
          SizedBox(height: 4.h),
          Text(
            'عدد الاجتماعات المسجلة: ${stats.meetingsCount}  |  عدد المخدومين: ${stats.students.length}',
            style: TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black54)),
          ),
          SizedBox(height: 8.h),
          ...stats.options.map((option) {
            double sum = 0;
            int attended = 0;
            int total = 0;
            for (final s in stats.students) {
              final o = s.options.firstWhere((x) => x.option == option);
              sum += o.percent;
              attended += o.attended;
              total += o.total;
            }
            final avg = stats.students.isEmpty ? 0.0 : sum / stats.students.length;
            return _buildBarRow(option, avg, '$attended / $total');
          }),
        ],
      ),
    );
  }

  Widget _buildStudentCard(_StudentStat stat) {
    final student = stat.student;
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: _whiteCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    student.name,
                    style: TextStyle(
                        fontSize: 16.sp, fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                  decoration: BoxDecoration(
                    color: AppColors.bg(_colorFor(stat.average)),
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Text(
                    '${stat.average.toStringAsFixed(0)}%',
                    style: TextStyle(
                        color: AppColors.fg(Colors.white),
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            SizedBox(height: 4.h),
            Row(
              children: [
                Icon(Icons.stars, size: 16.sp, color: AppColors.fg(Colors.amber)),
                SizedBox(width: 4.w),
                Text('النقاط: ${student.points}',
                    style:
                        TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black54))),
                if (stat.warnings > 0) ...[
                  SizedBox(width: 14.w),
                  Icon(Icons.warning, size: 16.sp, color: AppColors.fg(Colors.red)),
                  SizedBox(width: 4.w),
                  Text('التحذيرات: ${stat.warnings}',
                      style:
                          TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black54))),
                ],
              ],
            ),
            SizedBox(height: 8.h),
            ...stat.options.map(
              (o) => _buildBarRow(
                  o.option, o.percent, '${o.attended} / ${o.total}'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBarRow(String label, double percent, String detail) {
    final color = _colorFor(percent);
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13.sp, fontWeight: FontWeight.w500)),
              ),
              Text(detail,
                  style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
              SizedBox(width: 8.w),
              Text('${percent.toStringAsFixed(0)}%',
                  style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: AppColors.fg(color))),
            ],
          ),
          SizedBox(height: 3.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(6.r),
            child: LinearProgressIndicator(
              value: (percent / 100).clamp(0.0, 1.0),
              minHeight: 8.h,
              backgroundColor: AppColors.bg(Colors.grey[200]),
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
