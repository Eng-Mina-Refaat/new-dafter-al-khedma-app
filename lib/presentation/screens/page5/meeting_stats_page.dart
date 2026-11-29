import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/meeting_stats.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/data/services/report_export_service.dart';
import 'package:absence_management/data/services/xlsx_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// إحصائيات الاجتماع كله لأمين الاجتماع.
class MeetingStatsPage extends StatefulWidget {
  final List<ClassModel> classes;

  const MeetingStatsPage({super.key, required this.classes});

  @override
  State<MeetingStatsPage> createState() => _MeetingStatsPageState();
}

class _MeetingStatsPageState extends State<MeetingStatsPage> {
  static const _ink = Color(0xFF302942);
  static const _purple = Color(0xFF7552C8);
  static const _green = Color(0xFF82AD2E);
  static const _red = Color(0xFFD32F2F);
  static const _amber = Color(0xFFB7791F);

  bool _loading = true;
  bool _manualRefresh = false;
  String? _error;
  MeetingStats? _stats;
  Map<String, List<StudentModel>> _students = {};

  /// الشهر المختار لتفاصيل النقاط (yyyy-MM). null = كل الفترة.
  String? _periodMonth;
  bool _exporting = false;
  bool _periodChosen = false;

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
      // تحميل كل الفصول بالتوازي (ومن الكاش لو لسه جديد). التحديث اليدوي بيتجاهل الكاش.
      final map = await StudentRepository()
          .getStudentsForClasses(widget.classes, forceRefresh: _manualRefresh);
      _manualRefresh = false;
      final stats = MeetingStats.fromClasses(widget.classes, map);
      if (!mounted) return;
      setState(() {
        _students = map;
        _stats = stats;
        // أول مرة: نفتح على آخر شهر فيه تسجيلات.
        if (_periodMonth == null && !_periodChosen) {
          final months = _availableMonths();
          _periodMonth = months.isEmpty ? null : months.first;
          _periodChosen = true;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        title: const Text('إحصائيات الاجتماع'),
        actions: [
          IconButton(
            tooltip: 'تصدير Excel',
            onPressed: (_loading || _stats == null || _exporting) ? null : _exportExcel,
            icon: _exporting
                ? SizedBox(
                    width: 18.r,
                    height: 18.r,
                    child: const CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_rounded),
          ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : () { _manualRefresh = true; _load(); },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text('خطأ: $_error'))
              : _stats == null
                  ? const Center(child: Text('لا توجد بيانات'))
                  : RefreshIndicator(
                      onRefresh: () { _manualRefresh = true; return _load(); },
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
                        children: [
                          _summaryCard(_stats!),
                          SizedBox(height: 14.h),
                          _attendanceLeadersCard(_stats!),
                          SizedBox(height: 14.h),
                          _perClassCard(_stats!),
                        ],
                      ),
                    ),
    );
  }

  Widget _summaryCard(MeetingStats s) {
    return _section(
      title: 'ملخص الاجتماع',
      child: Row(
        children: [
          _metric('المخدومين', '${s.totalStudents}', Icons.groups_rounded, _purple),
          _metric('النقاط', '${s.totalPoints}', Icons.stars_rounded, _amber),
          _metric('التحذيرات', '${s.totalWarnings}', Icons.warning_amber_rounded, _red),
          _metric('الفصول', '${s.classes.length}', Icons.school_rounded, _green),
        ],
      ),
    );
  }

  /// ترتيب الفصول: صفوف بتتبني من كروت الاجتماع ده نفسه (مش قائمة ثابتة)،
  /// لأن كل اجتماع ممكن يكون عنده كروت مختلفة (مثلًا مفيش تسبحة أو تحذير).
  Widget _attendanceLeadersCard(MeetingStats s) {
    ({IconData icon, Color color}) styleFor(String card) {
      return switch (classifyCard(card)) {
        CardKind.mass => (icon: Icons.church_rounded, color: _purple),
        CardKind.meeting => (icon: Icons.groups_rounded, color: _green),
        CardKind.communion =>
          (icon: Icons.local_dining_rounded, color: _amber),
        CardKind.tasbeha =>
          (icon: Icons.music_note_rounded, color: const Color(0xFF3D7BD9)),
        CardKind.warning => (icon: Icons.warning_amber_rounded, color: _red),
        CardKind.birthday =>
          (icon: Icons.cake_rounded, color: const Color(0xFFD9558B)),
        CardKind.other =>
          (icon: Icons.style_rounded, color: const Color(0xFF2A9D8F)),
      };
    }

    final rows = <Widget>[
      _leaderRow(
        'أكثر فصل نقاطًا',
        s.topByPoints != null && s.topByPoints!.totalPoints > 0
            ? s.topByPoints
            : null,
        (x) => '${x.totalPoints} نقطة',
        Icons.emoji_events_rounded,
        _amber,
      ),
      for (final card in s.cardNames)
        ...(() {
          final st = styleFor(card);
          final isWarning = classifyCard(card) == CardKind.warning;
          final top = s.topByCard(card);
          return [
            const Divider(height: 18),
            _leaderRow(
              isWarning
                  ? 'أكثر فصل عليه «$card»'
                  : 'أكثر فصل في «$card»',
              top,
              (x) => '${x.cardCounts[card] ?? 0} مرة',
              st.icon,
              st.color,
            ),
          ];
        }()),
    ];

    return _section(
      title: 'ترتيب الفصول والإنجازات',
      child: s.cardNames.isEmpty
          ? Text('لا توجد كروت معرّفة لفصول هذا الاجتماع بعد.',
              style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54)))
          : Column(children: rows),
    );
  }

  Widget _leaderRow(
    String title,
    ClassStanding? standing,
    String Function(ClassStanding) valueText,
    IconData icon,
    Color color,
  ) {
    if (standing == null) {
      return Row(
        children: [
          Icon(icon, color: AppColors.fg(color), size: 21.sp),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700),
            ),
          ),
          Text('لا توجد بيانات كافية',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
        ],
      );
    }

    return Row(
      children: [
        Container(
          width: 34.w,
          height: 34.w,
          decoration: BoxDecoration(
            color: AppColors.bg(color.withValues(alpha: 0.12)),
            borderRadius: BorderRadius.circular(10.r),
          ),
          child: Icon(icon, color: AppColors.fg(color), size: 19.sp),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              SizedBox(height: 2.h),
              Text(standing.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(_ink))),
              Text(standing.classModel.churchName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black45))),
            ],
          ),
        ),
        SizedBox(width: 8.w),
        Text(valueText(standing),
            style: TextStyle(
                fontSize: 12.sp, fontWeight: FontWeight.w800, color: AppColors.fg(color))),
      ],
    );
  }

  bool _expandAll = false;

  // ───────────────────────── الفترة (شهر) وحساب الإجمالي ─────────────────────────

  static const _monthNames = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
  ];

  String _monthLabelOf(String key) {
    final parts = key.split('-');
    final y = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 1;
    return '${_monthNames[(m - 1).clamp(0, 11)]} $y';
  }

  /// الشهور اللي فيها تسجيلات (الأحدث أولًا) + الشهر الحالي.
  List<String> _availableMonths() {
    final set = <String>{};
    for (final list in _students.values) {
      for (final st in list) {
        for (final date in st.attendance.keys) {
          final d = DateTime.tryParse(date);
          if (d != null) set.add(dateKey(d).substring(0, 7));
        }
      }
    }
    return set.toList()..sort((a, b) => b.compareTo(a));
  }

  /// حساب فصل واحد في الفترة المختارة.
  _ClassPeriod _periodFor(ClassStanding c) {
    final students = _students[c.classModel.id] ?? const <StudentModel>[];
    final counts = <String, int>{};
    final registeredDates = <String>{};
    for (final st in students) {
      st.attendance.forEach((date, options) {
        final d = DateTime.tryParse(date);
        if (d == null) return;
        if (_periodMonth != null && dateKey(d).substring(0, 7) != _periodMonth) {
          return;
        }
        options.forEach((card, checked) {
          if (!checked) return;
          counts[card] = (counts[card] ?? 0) + 1;
          if (!StudentModel.isWarningOption(card) &&
              !StudentModel.isBirthdayOption(card)) {
            registeredDates.add(date);
          }
        });
      });
    }
    var days = registeredDates.length;
    if (_periodMonth != null) {
      final parts = _periodMonth!.split('-');
      final month = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
      final scheduled = scheduledMeetingDates(
              month, c.classModel.meetingDay, DateTime.now())
          .length;
      if (scheduled > days) days = scheduled;
    }
    return _ClassPeriod(
      students: students.length,
      days: days,
      counts: counts,
    );
  }

  /// تفاصيل الصفوف: [اسم الكارت، العدد، النقاط، الإجمالي الممكن (أو null للتحذير)].
  List<_CardRowData> _rowsFor(ClassStanding c, _ClassPeriod p) {
    final cardPoints = c.classModel.cardPoints;
    final options = c.classModel.attendanceOptions
        .where((o) => !StudentModel.isBirthdayOption(o))
        .toList();
    final names = <String>[
      ...options,
      ...p.counts.keys
          .where((k) => !options.contains(k) && !StudentModel.isBirthdayOption(k)),
    ];
    return [
      for (final n in names)
        () {
          final value = StudentModel.optionValue(n, cardPoints);
          final count = p.counts[n] ?? 0;
          final isWarning = StudentModel.isWarningOption(n);
          return _CardRowData(
            name: n,
            count: count,
            points: count * value,
            possibleCount: p.students * p.days,
            possiblePoints: (isWarning || value <= 0) ? null : p.students * p.days * value,
          );
        }(),
    ];
  }

  Widget _periodSelector() {
    final months = _availableMonths();
    final items = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(value: null, child: Text('كل الفترة')),
      for (final m in months)
        DropdownMenuItem<String?>(value: m, child: Text(_monthLabelOf(m))),
    ];
    return DropdownButtonFormField<String?>(
      value: months.contains(_periodMonth) ? _periodMonth : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الفترة',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: items,
      onChanged: (v) => setState(() => _periodMonth = v),
    );
  }

  /// تفاصيل كل فصل: النقاط اللي جابها كل كارت من إجمالي الممكن.
  Widget _perClassCard(MeetingStats s) {
    final entries = [
      for (final c in s.classes)
        (c: c, p: _periodFor(c)),
    ].map((e) => (c: e.c, p: e.p, rows: _rowsFor(e.c, e.p))).toList()
      ..sort((a, b) {
        final pa = a.rows.fold<int>(0, (x, r) => x + r.points);
        final pb = b.rows.fold<int>(0, (x, r) => x + r.points);
        return pb.compareTo(pa);
      });

    return _section(
      title: 'تفاصيل نقاط الفصول',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _periodSelector(),
          SizedBox(height: 8.h),
          Row(
            children: [
              Expanded(
                child: Text(
                  'لكل فصل: نقاط كل كارت من إجمالي النقاط الممكنة. '
                  'الإجمالي = المخدومين × أيام الاجتماع × نقاط الكارت.',
                  style: TextStyle(
                      fontSize: 11.sp, color: AppColors.fg(Colors.black54), height: 1.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _expandAll = !_expandAll),
                icon: Icon(
                    _expandAll
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    size: 18.sp),
                label: Text(_expandAll ? 'طي الكل' : 'فتح الكل',
                    style: TextStyle(
                        fontSize: 11.sp, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          for (var i = 0; i < entries.length; i++)
            _classDetailTile(i + 1, entries[i].c, entries[i].p, entries[i].rows),
        ],
      ),
    );
  }

  Widget _classDetailTile(
      int rank, ClassStanding c, _ClassPeriod p, List<_CardRowData> rows) {
    final netPoints = rows.fold<int>(0, (sum, r) => sum + r.points);
    final possible = rows.fold<int>(0, (sum, r) => sum + (r.possiblePoints ?? 0));
    final warnings = rows
        .where((r) => StudentModel.isWarningOption(r.name))
        .fold<int>(0, (sum, r) => sum + r.count);

    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: AppColors.bg(const Color(0xFFFAF9FD)),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('${c.classModel.id}-$_expandAll-$_periodMonth'),
          initiallyExpanded: _expandAll,
          tilePadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 2.h),
          childrenPadding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
          leading: CircleAvatar(
            radius: 15,
            backgroundColor: AppColors.bg(_purple.withValues(alpha: 0.12)),
            child: Text('$rank',
                style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: AppColors.fg(_purple))),
          ),
          title: Text(c.label,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14.sp, color: AppColors.fg(_ink))),
          subtitle: Padding(
            padding: EdgeInsets.only(top: 4.h),
            child: Wrap(
              spacing: 6.w,
              runSpacing: 4.h,
              children: [
                _pill(possible > 0 ? '$netPoints من $possible نقطة' : '$netPoints نقطة',
                    _amber),
                _pill('${p.students} مخدوم', _purple),
                _pill('${p.days} يوم اجتماع', const Color(0xFF3D7BD9)),
                if (warnings > 0) _pill('$warnings تحذير', _red),
                if (c.classModel.churchName.isNotEmpty)
                  _pill(c.classModel.churchName, Colors.black54),
              ],
            ),
          ),
          children: [
            if (rows.isEmpty)
              Padding(
                padding: EdgeInsets.all(8.r),
                child: Text('لا توجد كروت لهذا الفصل',
                    style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
              )
            else
              for (final r in rows) _cardRow(r),
            Divider(height: 18.h),
            Row(
              children: [
                Text('إجمالي نقاط الفصل',
                    style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(_ink))),
                const Spacer(),
                Text(possible > 0 ? '$netPoints من $possible' : '$netPoints',
                    style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w900,
                        color: AppColors.fg(_amber))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardRow(_CardRowData r) {
    final kind = classifyCard(r.name);
    final isWarning = kind == CardKind.warning;
    final color = isWarning
        ? _red
        : switch (kind) {
            CardKind.mass => _purple,
            CardKind.communion => _amber,
            CardKind.tasbeha => const Color(0xFF3D7BD9),
            CardKind.birthday => const Color(0xFFD9558B),
            _ => _green,
          };
    final muted = r.count == 0;
    final possible = r.possiblePoints;
    final ratio = possible != null && possible > 0
        ? (r.points / possible).clamp(0.0, 1.0)
        : 0.0;
    final pointsText = possible != null
        ? '${r.points} من $possible'
        : (r.points > 0 ? '+${r.points}' : '${r.points}');
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5.h),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w700,
                        color: AppColors.fg(muted ? Colors.black38 : _ink))),
              ),
              Text(
                  isWarning
                      ? '${r.count} مرة'
                      : '${r.count} من ${r.possibleCount} مرة',
                  style: TextStyle(
                      fontSize: 10.5.sp,
                      color: AppColors.fg(muted ? Colors.black38 : Colors.black54))),
              SizedBox(width: 8.w),
              Container(
                constraints: BoxConstraints(minWidth: 70.w),
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: AppColors.bg((muted ? Colors.black26 : color).withValues(alpha: 0.12)),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Text('$pointsText نقطة',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(muted ? Colors.black38 : color))),
              ),
            ],
          ),
          if (possible != null) ...[
            SizedBox(height: 4.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5.h,
                backgroundColor: AppColors.bg(color.withValues(alpha: 0.08)),
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ───────────────────────── تصدير Excel ─────────────────────────

  Future<void> _exportExcel() async {
    final s = _stats;
    if (s == null) return;
    setState(() => _exporting = true);
    try {
      final period = _periodMonth == null ? 'كل الفترة' : _monthLabelOf(_periodMonth!);

      final summary = <List<String>>[
        ['الفصل', 'الكنيسة', 'المخدومين', 'إجمالي النقاط (كل الفترة)', 'التحذيرات'],
        for (final c in s.classes)
          [
            c.label,
            c.classModel.churchName,
            '${c.studentsCount}',
            '${c.totalPoints}',
            '${c.warningsCount}',
          ],
      ];

      final leaders = <List<String>>[
        ['الترتيب', 'أفضل فصل', 'القيمة'],
        [
          'أكثر فصل نقاطًا',
          s.topByPoints?.label ?? '—',
          '${s.topByPoints?.totalPoints ?? 0} نقطة'
        ],
        for (final card in s.cardNames)
          [
            'أكثر فصل في «$card»',
            s.topByCard(card)?.label ?? '—',
            '${s.topByCard(card)?.cardCounts[card] ?? 0} مرة',
          ],
      ];

      final details = <List<String>>[
        [
          'الفترة', 'الفصل', 'الكنيسة', 'الكارت', 'العدد',
          'العدد الممكن', 'النقاط', 'النقاط الممكنة', 'النسبة'
        ],
      ];
      for (final c in s.classes) {
        final p = _periodFor(c);
        for (final r in _rowsFor(c, p)) {
          final possible = r.possiblePoints;
          details.add([
            period,
            c.label,
            c.classModel.churchName,
            r.name,
            '${r.count}',
            StudentModel.isWarningOption(r.name) ? '' : '${r.possibleCount}',
            '${r.points}',
            possible == null ? '' : '$possible',
            possible == null || possible == 0
                ? ''
                : '${(r.points / possible * 100).round()}%',
          ]);
        }
      }

      await ReportExportService.shareSheets(
        sheets: [
          XlsxSheet('ترتيب الفصول', leaders),
          XlsxSheet('ملخص الفصول', summary),
          XlsxSheet('تفاصيل النقاط', details),
        ],
        fileName: 'meeting_stats',
        subject: 'إحصائيات الاجتماع — $period',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('فشل التصدير: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _pill(String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withValues(alpha: 0.1)),
          borderRadius: BorderRadius.circular(8.r),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 10.sp, fontWeight: FontWeight.w800, color: AppColors.fg(color))),
      );

  Widget _metric(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.fg(color), size: 22.sp),
          SizedBox(height: 6.h),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16.sp,
              color: AppColors.fg(color),
            ),
          ),
          Text(label, style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
        ],
      ),
    );
  }

  Widget _section({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15.sp,
              fontWeight: FontWeight.w800,
              color: AppColors.fg(_ink),
            ),
          ),
          SizedBox(height: 12.h),
          child,
        ],
      ),
    );
  }
}


/// أرقام فصل في فترة معينة: عدد المخدومين، أيام الاجتماع، وعدد كل كارت.
class _ClassPeriod {
  final int students;
  final int days;
  final Map<String, int> counts;
  const _ClassPeriod(
      {required this.students, required this.days, required this.counts});
}

class _CardRowData {
  final String name;
  final int count;
  final int points;
  final int possibleCount;

  /// null للتحذير (مفيش "إجمالي ممكن" للخصم).
  final int? possiblePoints;
  const _CardRowData({
    required this.name,
    required this.count,
    required this.points,
    required this.possibleCount,
    required this.possiblePoints,
  });
}
