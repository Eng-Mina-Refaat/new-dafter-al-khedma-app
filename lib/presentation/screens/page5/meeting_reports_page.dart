import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/meeting_stats.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/data/services/report_export_service.dart';
import 'package:absence_management/data/services/xlsx_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// تجميع أرقام شهر واحد (لفصل واحد أو للاجتماع كله).
/// كل الأرقام "تسجيلات" = عدد مرات (مخدوم × يوم) اتسجل له الكارت.
class _MonthAgg {
  /// اسم الكارت -> عدد التسجيلات (بأسماء كروت الفصل زي ما هي).
  final Map<String, int> cards = {};

  /// تسجيلات حضور الاجتماع (أي كارت من نوع اجتماع/حضور).
  int meeting = 0;

  /// عدد أيام الاجتماع اللي فيها تسجيل حضور فعلًا.
  int meetingDays = 0;

  /// الحضور المتوقع = عدد المخدومين × أيام الاجتماع المسجلة.
  int expected = 0;

  void add(_MonthAgg o) {
    o.cards.forEach((k, v) => cards[k] = (cards[k] ?? 0) + v);
    meeting += o.meeting;
    meetingDays += o.meetingDays;
    expected += o.expected;
  }

  int count(String card) => cards[card] ?? 0;
  int get absent => expected > meeting ? expected - meeting : 0;
  double? get rate => expected == 0 ? null : meeting / expected;
}

/// تقارير ورسوم بيانية بسيطة لتطور النقاط/التحذيرات/الكروت
/// على مستوى الفصل والاجتماع (من غير باكج خارجي للرسوم).
class MeetingReportsPage extends StatefulWidget {
  final List<ClassModel> classes;
  final String? churchFilter;

  const MeetingReportsPage({
    super.key,
    required this.classes,
    this.churchFilter,
  });

  @override
  State<MeetingReportsPage> createState() => _MeetingReportsPageState();
}

class _MeetingReportsPageState extends State<MeetingReportsPage> {
  static const _ink = Color(0xFF302942);
  static const _purple = Color(0xFF7552C8);
  static const _green = Color(0xFF82AD2E);
  static const _red = Color(0xFFD32F2F);
  static const _amber = Color(0xFFB7791F);
  static const _blue = Color(0xFF3D7BD9);

  bool _loading = true;
  bool _manualRefresh = false;
  String? _error;
  MeetingStats? _stats;

  /// التاريخ -> عدد تسجيلات حضور الاجتماع (كل الفصول).
  Map<String, int> _attendanceByDate = {};

  /// الفصل -> الشهر -> الأرقام.
  Map<String, Map<String, _MonthAgg>> _byClassMonth = {};

  /// الفصل -> التاريخ (yyyy-MM-dd) -> (اسم الكارت -> العدد). بنستخدمها لتفاصيل كل يوم اجتماع.
  Map<String, Map<String, Map<String, int>>> _byClassDate = {};
  bool _exporting = false;
  DateTime _reportCutoff = DateTime.now();
  DateTime _compareMonthA =
      DateTime(DateTime.now().year, DateTime.now().month - 1, 1);
  DateTime _compareMonthB =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _comparisonClassId;

  /// الكروت المختارة للمقارنة. فاضية = كل كروت النطاق المختار.
  final Set<String> _selectedCards = {};

  DateTime _lastFriday(DateTime value) {
    final today = DateTime(value.year, value.month, value.day);
    final daysBack = (today.weekday - DateTime.friday + 7) % 7;
    return today.subtract(Duration(days: daysBack));
  }

  List<ClassModel> get _classes {
    final filter = widget.churchFilter?.trim();
    if (filter == null || filter.isEmpty) return widget.classes;
    return widget.classes.where((c) => c.churchName.contains(filter)).toList();
  }

  String _className(ClassModel c) =>
      c.shortName.isEmpty ? c.className : c.shortName;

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
      final map = <String, List<StudentModel>>{};
      final att = <String, int>{};
      final byClassMonth = <String, Map<String, _MonthAgg>>{};
      final byClassDate = <String, Map<String, Map<String, int>>>{};
      final cutoff = _lastFriday(DateTime.now());

      // تحميل كل الفصول بالتوازي (ومن الكاش لو لسه جديد). التحديث اليدوي بيتجاهل الكاش.
      final loaded = await repo.getStudentsForClasses(_classes,
          forceRefresh: _manualRefresh);
      _manualRefresh = false;

      for (final c in _classes) {
        final students = loaded[c.id] ?? <StudentModel>[];
        map[c.id] = students;
        final months = <String, _MonthAgg>{};
        final meetingDatesByMonth = <String, Set<String>>{};
        final dayCards = <String, Map<String, int>>{};

        for (final s in students) {
          s.attendance.forEach((date, options) {
            final parsedDate = DateTime.tryParse(date);
            if (parsedDate == null) return;
            final normalized =
                DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
            if (normalized.isAfter(cutoff)) return; // التقرير حتى آخر جمعة فقط
            final key = _monthKey(parsedDate);
            final agg = months.putIfAbsent(key, () => _MonthAgg());

            var hasMeeting = false;
            options.forEach((option, checked) {
              if (!checked) return;
              if (StudentModel.isBirthdayOption(option)) return; // تلقائي
              agg.cards[option] = (agg.cards[option] ?? 0) + 1;
              final day = dayCards.putIfAbsent(date, () => <String, int>{});
              day[option] = (day[option] ?? 0) + 1;
              if (classifyCard(option) == CardKind.meeting) hasMeeting = true;
            });

            if (hasMeeting) {
              agg.meeting++;
              att[date] = (att[date] ?? 0) + 1;
              meetingDatesByMonth.putIfAbsent(key, () => <String>{}).add(date);
            }
          });
        }

        meetingDatesByMonth.forEach((key, dates) {
          final agg = months[key];
          if (agg == null) return;
          agg.meetingDays = dates.length;
          agg.expected = dates.length * students.length;
        });
        byClassMonth[c.id] = months;
        byClassDate[c.id] = dayCards;
      }

      final stats = MeetingStats.fromClasses(_classes, map);
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _attendanceByDate = att;
        _byClassMonth = byClassMonth;
        _byClassDate = byClassDate;
        _reportCutoff = cutoff;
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

  String _monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  String _monthLabel(DateTime d) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر'
    ];
    return '${months[d.month - 1]} ${d.year}';
  }

  String get _scopeLabel {
    final church = widget.churchFilter?.trim();
    return (church == null || church.isEmpty)
        ? 'جميع الفصول'
        : 'جميع فصول $church';
  }

  /// اختيار شهر من شبكة شهور (أسهل من تقويم الأيام).
  Future<void> _pickComparisonMonth(bool first) async {
    final initial = first ? _compareMonthA : _compareMonthB;
    final now = DateTime.now();
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) {
        var year = initial.year;
        return StatefulBuilder(builder: (context, setLocal) {
          const names = [
            'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
            'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
          ];
          return AlertDialog(
            title: Text(first ? 'اختار الشهر الأول' : 'اختار الشهر الثاني'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    onPressed:
                        year > 2018 ? () => setLocal(() => year--) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Text('$year',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                  IconButton(
                    onPressed:
                        year < now.year ? () => setLocal(() => year++) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var m = 1; m <= 12; m++)
                    ChoiceChip(
                      label: Text(names[m - 1]),
                      selected: initial.year == year && initial.month == m,
                      onSelected: DateTime(year, m, 1)
                              .isAfter(DateTime(now.year, now.month, 1))
                          ? null
                          : (_) =>
                              Navigator.pop(dialogContext, DateTime(year, m, 1)),
                    ),
                ]),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء')),
            ],
          );
        });
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        _compareMonthA = picked;
      } else {
        _compareMonthB = picked;
      }
    });
  }

  /// أرقام شهر في النطاق المختار (فصل واحد أو كل الفصول).
  _MonthAgg _aggFor(String monthKey, {String? classId}) {
    if (classId != null) return _byClassMonth[classId]?[monthKey] ?? _MonthAgg();
    final total = _MonthAgg();
    for (final c in _classes) {
      final a = _byClassMonth[c.id]?[monthKey];
      if (a != null) total.add(a);
    }
    return total;
  }

  // ───────────────────────── الكروت المتاحة للمقارنة ─────────────────────────

  /// كروت النطاق المختار (فصل واحد أو كل الفصول) بترتيب الفصول،
  /// + أي كارت اتسجل قبل كده واتشال. عيد الميلاد بيتحسب تلقائي فمش بنقارنه.
  List<String> _availableCards(ClassModel? selectedClass) {
    final names = <String>[];
    void add(String n) {
      if (StudentModel.isBirthdayOption(n)) return;
      if (!names.contains(n)) names.add(n);
    }

    final scope = selectedClass == null ? _classes : [selectedClass];
    for (final c in scope) {
      c.attendanceOptions.forEach(add);
    }
    for (final c in scope) {
      for (final month in (_byClassMonth[c.id] ?? const {}).values) {
        month.cards.keys.forEach(add);
      }
    }
    return names;
  }

  /// الكروت اللي هتتقارن فعلًا: المختارة، أو كلها لو مفيش اختيار.
  List<String> _effectiveCards(ClassModel? selectedClass) {
    final available = _availableCards(selectedClass);
    if (_selectedCards.isEmpty) return available;
    final picked = available.where(_selectedCards.contains).toList();
    return picked.isEmpty ? available : picked;
  }

  ({IconData icon, Color color}) _cardStyle(String card) {
    return switch (classifyCard(card)) {
      CardKind.meeting => (icon: Icons.groups_rounded, color: _green),
      CardKind.mass => (icon: Icons.church_rounded, color: _purple),
      CardKind.tasbeha => (icon: Icons.music_note_rounded, color: _blue),
      CardKind.communion => (icon: Icons.local_dining_rounded, color: _amber),
      CardKind.warning => (icon: Icons.warning_amber_rounded, color: _red),
      CardKind.birthday =>
        (icon: Icons.cake_rounded, color: const Color(0xFFD9558B)),
      CardKind.other =>
        (icon: Icons.style_rounded, color: const Color(0xFF2A9D8F)),
    };
  }

  Widget _cardSelector(List<String> available) {
    final all = _selectedCards.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text('الكروت اللي عايز تقارن بينها',
              style: TextStyle(
                  fontSize: 12.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
          const Spacer(),
          Text(all ? 'كل الكروت' : '${_selectedCards.length} مختار',
              style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45))),
        ]),
        SizedBox(height: 6.h),
        if (available.isEmpty)
          Text('مفيش كروت معرّفة للنطاق ده.',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45)))
        else
          Wrap(spacing: 6.w, runSpacing: 4.h, children: [
            ChoiceChip(
              label: const Text('كل الكروت'),
              selected: all,
              onSelected: (_) => setState(_selectedCards.clear),
              visualDensity: VisualDensity.compact,
            ),
            for (final card in available)
              FilterChip(
                label: Text(card),
                selected: _selectedCards.contains(card),
                onSelected: (v) => setState(() {
                  if (v) {
                    _selectedCards.add(card);
                  } else {
                    _selectedCards.remove(card);
                  }
                }),
                avatar: Icon(_cardStyle(card).icon,
                    size: 15, color: AppColors.fg(_cardStyle(card).color)),
                visualDensity: VisualDensity.compact,
              ),
          ]),
      ],
    );
  }

  // ───────────────────────── المقارنة ─────────────────────────

  Widget _monthlyComparisonCard() {
    final keyA = _monthKey(_compareMonthA);
    final keyB = _monthKey(_compareMonthB);
    ClassModel? selectedClass;
    for (final c in _classes) {
      if (c.id == _comparisonClassId) selectedClass = c;
    }
    final a = _aggFor(keyA, classId: selectedClass?.id);
    final b = _aggFor(keyB, classId: selectedClass?.id);
    final scopeName =
        selectedClass == null ? _scopeLabel : 'فصل ${_className(selectedClass)}';
    final available = _availableCards(selectedClass);
    final cards = _effectiveCards(selectedClass);

    return _card(
      title: 'مقارنة شهرين',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            value: selectedClass?.id ?? '__all__',
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'نطاق المقارنة',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              DropdownMenuItem<String>(
                  value: '__all__', child: Text('$_scopeLabel (الاجتماع كله)')),
              ..._classes.map((c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text('${_className(c)} — ${c.churchName}',
                        overflow: TextOverflow.ellipsis),
                  )),
            ],
            onChanged: (v) => setState(() {
              _comparisonClassId = v == '__all__' ? null : v;
              // الكروت بتختلف من فصل لفصل: نشيل أي اختيار مش موجود في النطاق الجديد.
              final next = _availableCards(
                  _classes.where((c) => c.id == _comparisonClassId).firstOrNull);
              _selectedCards.removeWhere((c) => !next.contains(c));
            }),
          ),
          SizedBox(height: 10.h),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickComparisonMonth(true),
                icon: const Icon(Icons.calendar_month_rounded),
                label: Text(_monthLabel(_compareMonthA),
                    overflow: TextOverflow.ellipsis),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 6.w),
              child: Icon(Icons.compare_arrows_rounded,
                  color: AppColors.fg(Colors.black38), size: 20.sp),
            ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickComparisonMonth(false),
                icon: const Icon(Icons.calendar_month_rounded),
                label: Text(_monthLabel(_compareMonthB),
                    overflow: TextOverflow.ellipsis),
              ),
            ),
          ]),
          SizedBox(height: 12.h),
          _cardSelector(available),
          SizedBox(height: 12.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(10.r),
            decoration: BoxDecoration(
              color: AppColors.bg(_purple.withValues(alpha: 0.07)),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Text(
              'الأرقام دي لـ $scopeName. كل رقم = عدد مرات تسجيل الكارت لمخدوم في يوم '
              '(مش عدد أشخاص مختلفين). الأرقام بتتحسب حتى آخر جمعة.',
              style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(_ink), height: 1.5),
            ),
          ),
          SizedBox(height: 12.h),
          if (cards.isEmpty)
            Text('اختار نطاق فيه كروت علشان تظهر المقارنة.',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45)))
          else
            for (final card in cards)
              _compareRow(
                card,
                _cardStyle(card).icon,
                _cardStyle(card).color,
                a.count(card),
                b.count(card),
                lowerIsBetter: classifyCard(card) == CardKind.warning,
              ),
          if (cards.isNotEmpty) ...[
            SizedBox(height: 6.h),
            Text('تفاصيل أيام الاجتماع',
                style: TextStyle(
                    fontSize: 13.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
            SizedBox(height: 2.h),
            Text('اضغط على الشهر لعرض كل يوم اجتماع، ثم على اليوم لتفاصيل الكروت.',
                style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45))),
            SizedBox(height: 8.h),
            _monthDaysTile(_compareMonthA, cards, selectedClass),
            _monthDaysTile(_compareMonthB, cards, selectedClass),
          ],
          if (selectedClass == null && _classes.length > 1 && cards.isNotEmpty) ...[
            SizedBox(height: 14.h),
            Text('تفاصيل كل فصل',
                style: TextStyle(
                    fontSize: 13.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
            SizedBox(height: 2.h),
            Text('${_monthLabel(_compareMonthA)}  ←→  ${_monthLabel(_compareMonthB)}',
                style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45))),
            SizedBox(height: 8.h),
            ..._perClassComparison(keyA, keyB, cards),
          ],
        ],
      ),
    );
  }

  /// سطر مقارنة: شهر ١ ← شهر ٢ مع الفرق والنسبة.
  Widget _compareRow(
    String label,
    IconData icon,
    Color color,
    int before,
    int now, {
    bool lowerIsBetter = false,
  }) {
    final diff = now - before;
    final good = diff == 0 ? null : ((diff > 0) != lowerIsBetter);
    final deltaColor = good == null
        ? Colors.black45
        : (good ? const Color(0xFF2E7D32) : _red);
    String deltaText;
    if (diff == 0) {
      deltaText = 'ثابت';
    } else {
      final pct = before == 0 ? null : (diff.abs() / before * 100).round();
      deltaText =
          '${diff > 0 ? '▲ +' : '▼ -'}${diff.abs()}${pct == null ? '' : '  ($pct%)'}';
    }
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: AppColors.bg(color.withValues(alpha: 0.06)),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.line(color.withValues(alpha: 0.15))),
      ),
      child: Column(
        children: [
          Row(children: [
            Icon(icon, color: AppColors.fg(color), size: 18.sp),
            SizedBox(width: 7.w),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(_ink))),
            ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: AppColors.bg(deltaColor.withValues(alpha: 0.12)),
                borderRadius: BorderRadius.circular(9.r),
              ),
              child: Text(deltaText,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(deltaColor))),
            ),
          ]),
          SizedBox(height: 8.h),
          Row(children: [
            Expanded(child: _monthValue(_compareMonthA, before, color)),
            Icon(Icons.arrow_back_rounded, color: AppColors.fg(Colors.black26), size: 18.sp),
            Expanded(child: _monthValue(_compareMonthB, now, color)),
          ]),
        ],
      ),
    );
  }

  Widget _monthValue(DateTime month, int value, Color color) => Column(
        children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 19.sp, fontWeight: FontWeight.w900, color: AppColors.fg(color))),
          Text(_monthLabel(month),
              style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black54))),
        ],
      );

  static const _dayNames = [
    'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'
  ];

  /// أيام الاجتماع المسجلة في شهر داخل النطاق المختار (الأقدم أولًا).
  List<String> _datesInMonth(DateTime month, ClassModel? selectedClass) {
    final prefix = _monthKey(month);
    final scope = selectedClass == null ? _classes : [selectedClass];
    final dates = <String>{};
    for (final c in scope) {
      for (final d in (_byClassDate[c.id] ?? const <String, Map<String, int>>{}).keys) {
        if (d.startsWith(prefix)) dates.add(d);
      }
    }
    return dates.toList()..sort();
  }

  /// عدد كل كارت في يوم واحد داخل النطاق المختار.
  Map<String, int> _dayCardCounts(String date, ClassModel? selectedClass) {
    final scope = selectedClass == null ? _classes : [selectedClass];
    final total = <String, int>{};
    for (final c in scope) {
      (_byClassDate[c.id]?[date] ?? const <String, int>{})
          .forEach((card, n) => total[card] = (total[card] ?? 0) + n);
    }
    return total;
  }

  String _dayLabel(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    return '${_dayNames[d.weekday - 1]} ${d.day}/${d.month}';
  }

  /// شهر واحد: الإجمالي للكروت المختارة، وتحته كل يوم اجتماع بتفاصيله.
  Widget _monthDaysTile(
      DateTime month, List<String> cards, ClassModel? selectedClass) {
    final dates = _datesInMonth(month, selectedClass);
    final key = _monthKey(month);
    final agg = _aggFor(key, classId: selectedClass?.id);
    final monthTotal = cards.fold<int>(0, (sum, c) => sum + agg.count(c));

    Widget cardLine(String card, int n) {
      final st = _cardStyle(card);
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 3.h),
        child: Row(children: [
          Icon(st.icon, size: 15.sp, color: AppColors.fg(st.color)),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(card,
                style: TextStyle(fontSize: 11.5.sp, color: AppColors.fg(_ink))),
          ),
          Text('$n',
              style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg(n == 0 ? Colors.black38 : st.color))),
        ]),
      );
    }

    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: AppColors.bg(const Color(0xFFFAF9FD)),
        borderRadius: BorderRadius.circular(13.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.symmetric(horizontal: 12.w),
          childrenPadding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 10.h),
          title: Text(_monthLabel(month),
              style: TextStyle(
                  fontSize: 13.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
          subtitle: Text(
              dates.isEmpty
                  ? 'لا توجد أيام اجتماع مسجلة'
                  : '${dates.length} أيام اجتماع • إجمالي $monthTotal تسجيل',
              style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black54))),
          children: [
            if (dates.isEmpty)
              Padding(
                padding: EdgeInsets.all(6.r),
                child: Text('مفيش تسجيلات في الشهر ده.',
                    style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
              )
            else ...[
              // إجمالي الشهر لكل كارت
              Container(
                padding: EdgeInsets.all(10.r),
                margin: EdgeInsets.only(bottom: 8.h),
                decoration: BoxDecoration(
                  color: AppColors.bg(_purple.withValues(alpha: 0.06)),
                  borderRadius: BorderRadius.circular(11.r),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إجمالي الشهر',
                        style: TextStyle(
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.w800,
                            color: AppColors.fg(_ink))),
                    SizedBox(height: 4.h),
                    for (final c in cards) cardLine(c, agg.count(c)),
                  ],
                ),
              ),
              for (final date in dates)
                Builder(builder: (context) {
                  final counts = _dayCardCounts(date, selectedClass);
                  final dayTotal =
                      cards.fold<int>(0, (sum, c) => sum + (counts[c] ?? 0));
                  return Container(
                    margin: EdgeInsets.only(bottom: 6.h),
                    decoration: BoxDecoration(
                      color: AppColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(11.r),
                      border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.symmetric(horizontal: 10.w),
                      childrenPadding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 8.h),
                      title: Text(_dayLabel(date),
                          style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w800,
                              color: AppColors.fg(_ink))),
                      trailing: Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: 8.w, vertical: 3.h),
                        decoration: BoxDecoration(
                          color: AppColors.bg(_green.withValues(alpha: 0.12)),
                          borderRadius: BorderRadius.circular(9.r),
                        ),
                        child: Text('$dayTotal',
                            style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w800,
                                color: AppColors.fg(_green))),
                      ),
                      children: [
                        for (final c in cards) cardLine(c, counts[c] ?? 0),
                      ],
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _perClassComparison(
      String keyA, String keyB, List<String> cards) {
    int selectedTotal(_MonthAgg m, Iterable<String> names) =>
        names.fold<int>(0, (sum, n) => sum + m.count(n));

    final rows = <({ClassModel c, _MonthAgg a, _MonthAgg b, List<String> own})>[
      for (final c in _classes)
        (
          c: c,
          a: _byClassMonth[c.id]?[keyA] ?? _MonthAgg(),
          b: _byClassMonth[c.id]?[keyB] ?? _MonthAgg(),
          // الكروت المختارة اللي الفصل ده عنده فعلًا (أو اتسجل له قبل كده).
          own: [
            for (final n in cards)
              if (c.attendanceOptions.contains(n) ||
                  (_byClassMonth[c.id]?[keyA]?.count(n) ?? 0) > 0 ||
                  (_byClassMonth[c.id]?[keyB]?.count(n) ?? 0) > 0)
                n
          ],
        ),
    ]..sort((x, y) => selectedTotal(y.b, y.own).compareTo(selectedTotal(x.b, x.own)));

    Widget mini(String label, int va, int vb, Color color) => Container(
          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 5.h),
          decoration: BoxDecoration(
            color: AppColors.bg(color.withValues(alpha: 0.08)),
            borderRadius: BorderRadius.circular(9.r),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('$label ',
                style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black54))),
            Text('$va ← $vb',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(color))),
          ]),
        );

    return [
      for (final r in rows)
        Container(
          margin: EdgeInsets.only(bottom: 8.h),
          padding: EdgeInsets.all(10.r),
          decoration: BoxDecoration(
            color: AppColors.bg(const Color(0xFFFAF9FD)),
            borderRadius: BorderRadius.circular(13.r),
            border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(_className(r.c),
                      style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg(_ink))),
                ),
              ]),
              SizedBox(height: 7.h),
              if (r.own.isEmpty)
                Text('الفصل ده معندوش الكروت المختارة.',
                    style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black45)))
              else
                Wrap(spacing: 6.w, runSpacing: 6.h, children: [
                  for (final n in r.own)
                    mini(n, r.a.count(n), r.b.count(n), _cardStyle(n).color),
                ]),
            ],
          ),
        ),
    ];
  }

  // ───────────────────────── تصدير Excel ─────────────────────────

  Future<void> _exportExcel() async {
    if (_stats == null) return;
    setState(() => _exporting = true);
    try {
      final selectedClass =
          _classes.where((c) => c.id == _comparisonClassId).firstOrNull;
      final cards = _effectiveCards(selectedClass);
      final keyA = _monthKey(_compareMonthA);
      final keyB = _monthKey(_compareMonthB);
      final labelA = _monthLabel(_compareMonthA);
      final labelB = _monthLabel(_compareMonthB);
      final a = _aggFor(keyA, classId: selectedClass?.id);
      final b = _aggFor(keyB, classId: selectedClass?.id);
      final scope = selectedClass == null
          ? _scopeLabel
          : 'فصل ${_className(selectedClass)}';

      String pct(int before, int diff) =>
          before == 0 ? '' : '${(diff / before * 100).round()}%';

      final compare = <List<String>>[
        ['النطاق', 'الكارت', labelA, labelB, 'الفرق', 'النسبة'],
        for (final card in cards)
          [
            scope,
            card,
            '${a.count(card)}',
            '${b.count(card)}',
            '${b.count(card) - a.count(card)}',
            pct(a.count(card), b.count(card) - a.count(card)),
          ],
      ];

      final days = <List<String>>[
        ['النطاق', 'الشهر', 'التاريخ', 'اليوم', 'الكارت', 'العدد'],
      ];
      for (final month in [_compareMonthA, _compareMonthB]) {
        for (final date in _datesInMonth(month, selectedClass)) {
          final counts = _dayCardCounts(date, selectedClass);
          final d = DateTime.tryParse(date);
          for (final card in cards) {
            days.add([
              scope,
              _monthLabel(month),
              date,
              d == null ? '' : _dayNames[d.weekday - 1],
              card,
              '${counts[card] ?? 0}',
            ]);
          }
        }
      }

      final perClass = <List<String>>[
        ['الفصل', 'الكنيسة', 'الكارت', labelA, labelB, 'الفرق'],
      ];
      final classScope = selectedClass == null ? _classes : [selectedClass];
      for (final c in classScope) {
        for (final card in cards) {
          final own = c.attendanceOptions.contains(card) ||
              (_byClassMonth[c.id]?[keyA]?.count(card) ?? 0) > 0 ||
              (_byClassMonth[c.id]?[keyB]?.count(card) ?? 0) > 0;
          if (!own) continue;
          final va = _byClassMonth[c.id]?[keyA]?.count(card) ?? 0;
          final vb = _byClassMonth[c.id]?[keyB]?.count(card) ?? 0;
          perClass.add([
            _className(c), c.churchName, card, '$va', '$vb', '${vb - va}'
          ]);
        }
      }

      await ReportExportService.shareSheets(
        sheets: [
          XlsxSheet('المقارنة', compare),
          XlsxSheet('أيام الاجتماع', days),
          XlsxSheet('تفاصيل الفصول', perClass),
        ],
        fileName: 'meeting_comparison',
        subject: 'مقارنة $labelA و$labelB',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('فشل التصدير: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ───────────────────────── المحتوى ─────────────────────────

  List<Widget> _buildReportContent() {
    final s = _stats!;

    // نسبة حضور آخر اجتماع اتسجل له حضور.
    final attendedDates =
        _attendanceByDate.keys.where((d) => (_attendanceByDate[d] ?? 0) > 0).toList()
          ..sort();
    final lastDate = attendedDates.isEmpty ? null : attendedDates.last;
    final lastCount = lastDate == null ? 0 : (_attendanceByDate[lastDate] ?? 0);
    final lastRate = s.totalStudents == 0 ? 0 : (lastCount / s.totalStudents * 100).round();

    return [
      _card(
        title: 'ملخص سريع',
        child: Column(children: [
          Row(children: [
            _metric('المخدومين', '${s.totalStudents}', _purple),
            _metric('الفصول', '${s.classes.length}', _green),
          ]),
          SizedBox(height: 14.h),
          Row(children: [
            _metric('إجمالي النقاط', '${s.totalPoints}', _amber),
            _metric(
              'حضور آخر اجتماع',
              lastDate == null ? '—' : '$lastRate%',
              _blue,
              sub: lastDate == null
                  ? 'لا توجد بيانات'
                  : '$lastCount من ${s.totalStudents} • $lastDate',
            ),
          ]),
        ]),
      ),
      SizedBox(height: 12.h),
      _monthlyComparisonCard(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        title: Text(widget.churchFilter == null
            ? 'تقارير الاجتماع'
            : 'تقارير — ${widget.churchFilter}'),
        actions: [
          IconButton(
            tooltip: 'تصدير Excel',
            icon: _exporting
                ? SizedBox(
                    width: 18.r,
                    height: 18.r,
                    child: const CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_rounded),
            onPressed: (_loading || _stats == null || _exporting)
                ? null
                : _exportExcel,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : () { _manualRefresh = true; _load(); },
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
                        padding: EdgeInsets.all(12.r),
                        children: _buildReportContent(),
                      ),
                    ),
    );
  }

  Widget _metric(String label, String value, Color color, {String? sub}) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 18.sp, color: AppColors.fg(color))),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
          if (sub != null)
            Padding(
              padding: EdgeInsets.only(top: 2.h),
              child: Text(sub,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9.sp, color: AppColors.fg(Colors.black38))),
            ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14.sp, color: AppColors.fg(_ink))),
          SizedBox(height: 10.h),
          child,
        ],
      ),
    );
  }
}
