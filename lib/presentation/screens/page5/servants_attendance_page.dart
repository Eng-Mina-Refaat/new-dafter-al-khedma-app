import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/meeting_servants_models.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/meeting_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// تسجيل حضور الخدام لكل اجتماع (نفس فكرة تسجيل كروت المخدومين).
class ServantsAttendancePage extends StatefulWidget {
  final MeetingModel meeting;

  const ServantsAttendancePage({super.key, required this.meeting});

  @override
  State<ServantsAttendancePage> createState() => _ServantsAttendancePageState();
}

class _ServantsAttendancePageState extends State<ServantsAttendancePage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _green = Color(0xFF548B2A);
  static const Color _red = Color(0xFFD32F2F);

  static const Map<String, int> _weekDays = {
    'الاثنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'الأربعاء': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعة': DateTime.friday,
    'السبت': DateTime.saturday,
    'الأحد': DateTime.sunday,
  };
  static const List<String> _monthNames = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
  ];

  final MeetingRepository _repo = MeetingRepository();
  List<ServantModel> _servants = [];
  bool _loading = true;
  String? _error;
  late DateTime _date;
  String _filter = 'الكل';

  @override
  void initState() {
    super.initState();
    _date = _nearestMeetingDate();
    _load();
  }

  int get _weekday => _weekDays[widget.meeting.meetingDay.trim()] ?? DateTime.friday;

  /// أقرب يوم اجتماع للنهارده (قبله أو بعده).
  DateTime _nearestMeetingDate() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var back = today;
    while (back.weekday != _weekday) {
      back = DateTime(back.year, back.month, back.day - 1);
    }
    final forward = DateTime(back.year, back.month, back.day + 7);
    return today.difference(back).inDays <= forward.difference(today).inDays ? back : forward;
  }

  String get _key =>
      '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  String get _dateLabel =>
      '${widget.meeting.meetingDay} ${_date.day} ${_monthNames[_date.month - 1]} ${_date.year}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final servants = await _repo.getServants(widget.meeting.id);
      if (mounted) setState(() => _servants = servants);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الخدام: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _moveWeek(int weeks) =>
      setState(() => _date = DateTime(_date.year, _date.month, _date.day + 7 * weeks));

  Future<String?> _askReason(ServantModel servant, String option, {String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: AppColors.fg(_red)),
        title: Text('$option - ${servant.name}', textAlign: TextAlign.center),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 3,
          style: TextStyle(color: AppColors.fg(_ink)),
          decoration: const InputDecoration(labelText: 'سبب التحذير', alignLabelWithHint: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(_red)),
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _saveReason(ServantModel servant, String option, String? reason) {
    final reasons = {
      for (final e in servant.warningReasons.entries) e.key: Map<String, String>.from(e.value),
    };
    final day = reasons.putIfAbsent(_key, () => <String, String>{});
    if (reason == null || reason.isEmpty) {
      day.remove(option);
      if (day.isEmpty) reasons.remove(_key);
    } else {
      day[option] = reason;
    }
    servant.warningReasons = reasons;
    _repo
        .setWarningReason(widget.meeting.id, servant.id, _key, option, reason)
        .catchError((_) {});
  }

  Future<void> _toggle(ServantModel servant, String option, bool value) async {
    final isWarning = StudentModel.isWarningOption(option);
    String? reason;
    if (isWarning && value) {
      reason = await _askReason(servant, option);
      if (reason == null || !mounted) return;
    }
    final key = _key;
    final previous = servant.attendance[key]?[option] ?? false;
    setState(() {
      servant.attendance.putIfAbsent(key, () => <String, bool>{})[option] = value;
    });
    if (isWarning) _saveReason(servant, option, value ? reason : null);
    try {
      await _repo.updateAttendance(widget.meeting.id, servant);
    } catch (e) {
      if (!mounted) return;
      setState(() => servant.attendance[key]![option] = previous);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('حضور الخدام',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
        actions: [
          IconButton(tooltip: 'تحديث', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : _error != null
              ? Center(child: Padding(padding: EdgeInsets.all(24.r), child: Text(_error!, textAlign: TextAlign.center)))
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final key = _key;
    final present = _servants.where((s) => s.isPresent(key)).length;
    final absent = _servants.length - present;
    final ratio = _servants.isEmpty ? 0.0 : present / _servants.length;
    final visible = _servants.where((s) {
      final p = s.isPresent(key);
      return switch (_filter) {
        'الحاضرين' => p,
        'الغائبين' => !p,
        _ => true,
      };
    }).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 28.h),
      children: [
        // اختيار الاجتماع
        Container(
          padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 6.h),
          decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(16.r)),
          child: Row(children: [
            IconButton(
              tooltip: 'الاجتماع اللي قبله',
              onPressed: () => _moveWeek(-1),
              icon: Icon(Icons.chevron_right_rounded, color: AppColors.fg(_purple)),
            ),
            Expanded(
              child: Column(children: [
                Text(_dateLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                if (key == _keyOf(_nearestMeetingDate()))
                  Text('أقرب اجتماع', style: TextStyle(fontSize: 10.sp, color: AppColors.fg(_green), fontWeight: FontWeight.w700)),
              ]),
            ),
            IconButton(
              tooltip: 'الاجتماع اللي بعده',
              onPressed: () => _moveWeek(1),
              icon: Icon(Icons.chevron_left_rounded, color: AppColors.fg(_purple)),
            ),
          ]),
        ),
        SizedBox(height: 10.h),
        Row(children: [
          Expanded(child: _countCard('الحاضرين', present, _green, const Color(0xFFEAF6E5))),
          SizedBox(width: 8.w),
          Expanded(child: _countCard('الغائبين', absent, _red, const Color(0xFFFFEBEE))),
        ]),
        SizedBox(height: 10.h),
        Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(13.r)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('نسبة حضور الخدام في الاجتماع ده',
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(_ink), fontWeight: FontWeight.w700)),
            SizedBox(height: 8.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(20.r),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 10.h,
                backgroundColor: AppColors.bg(_servants.isEmpty ? const Color(0xFFF0EDF5) : const Color(0xFFF2C4C8)),
                color: const Color(0xFF82AD2E),
              ),
            ),
            SizedBox(height: 6.h),
            Row(children: [
              Text('حضور ${(ratio * 100).round()}%',
                  style: TextStyle(fontSize: 12.sp, color: AppColors.fg(_green), fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('غياب ${_servants.isEmpty ? 0 : 100 - (ratio * 100).round()}%',
                  style: TextStyle(fontSize: 12.sp, color: AppColors.fg(_red), fontWeight: FontWeight.w800)),
            ]),
          ]),
        ),
        SizedBox(height: 10.h),
        Wrap(
          spacing: 7.w,
          children: ['الكل', 'الحاضرين', 'الغائبين'].map((f) {
            final selected = _filter == f;
            return ChoiceChip(
              label: Text(f),
              selected: selected,
              onSelected: (_) => setState(() => _filter = f),
              selectedColor: AppColors.bg(const Color(0xFFEDE7FA)),
              backgroundColor: AppColors.bg(Colors.white),
              labelStyle: TextStyle(
                color: AppColors.fg(selected ? const Color(0xFF6040AD) : Colors.black87),
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                fontSize: 12.sp,
              ),
            );
          }).toList(),
        ),
        SizedBox(height: 10.h),
        if (_servants.isEmpty)
          Padding(
            padding: EdgeInsets.all(30.r),
            child: Text('مفيش خدام مضافين. ارجع لصفحة خدام الاجتماع وضيفهم الأول.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.black54))),
          )
        else if (widget.meeting.servantCards.isEmpty)
          Padding(
            padding: EdgeInsets.all(30.r),
            child: Text('مفيش كروت للخدام. حددها من "كروت الخدام والنقاط".',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.black54))),
          )
        else
          ...visible.map(_servantCard),
      ],
    );
  }

  static String _keyOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _countCard(String label, int value, Color color, Color bg) => Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
        decoration: BoxDecoration(color: AppColors.bg(bg), borderRadius: BorderRadius.circular(13.r)),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: AppColors.fg(color), fontSize: 12.sp, fontWeight: FontWeight.w700))),
          Text('$value', style: TextStyle(color: AppColors.fg(color), fontSize: 17.sp, fontWeight: FontWeight.w900)),
        ]),
      );

  Widget _servantCard(ServantModel servant) {
    final key = _key;
    final selected = servant.attendance[key] ?? const <String, bool>{};
    final present = servant.isPresent(key);
    final points = widget.meeting.servantCardPoints;
    final warningsToday =
        selected.entries.where((e) => e.value && StudentModel.isWarningOption(e.key)).map((e) => e.key).toList();
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(
          color: AppColors.line(warningsToday.isNotEmpty ? Colors.red.shade200 : const Color(0xFFECE8F4)),
          width: warningsToday.isNotEmpty ? 1.4 : 1,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 17.r,
            backgroundColor: AppColors.bg(present ? const Color(0xFFEAF6E5) : const Color(0xFFF0EDF6)),
            child: present
                ? Icon(Icons.check_rounded, color: AppColors.fg(_green), size: 19.sp)
                : Text(servant.name.trim().isEmpty ? '؟' : servant.name.trim()[0],
                    style: TextStyle(color: AppColors.fg(const Color(0xFF6040AD)), fontWeight: FontWeight.bold, fontSize: 13.sp)),
          ),
          SizedBox(width: 9.w),
          Expanded(
            child: Text(servant.name,
                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
          ),
          Text('${servant.points(points)} نقطة',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(const Color(0xFF98630B)), fontWeight: FontWeight.w800)),
        ]),
        SizedBox(height: 10.h),
        Wrap(
          spacing: 7.w,
          runSpacing: 7.h,
          children: widget.meeting.servantCards.map((option) {
            final isWarning = StudentModel.isWarningOption(option);
            final checked = selected[option] ?? false;
            final active = isWarning ? _red : const Color(0xFF659B35);
            final value = StudentModel.optionValue(option, points);
            return FilterChip(
              selected: checked,
              showCheckmark: true,
              checkmarkColor: Colors.white,
              onSelected: (v) => _toggle(servant, option, v),
              selectedColor: AppColors.bg(active),
              backgroundColor: AppColors.bg(isWarning ? const Color(0xFFFFEBEE) : const Color(0xFFF5F2FA)),
              side: BorderSide(color: AppColors.line(checked ? active : (isWarning ? const Color(0xFFEF9A9A) : const Color(0xFFE6DFEF)))),
              label: Text(
                '$option (${value > 0 ? '+$value' : '$value'})',
                style: TextStyle(
                  color: AppColors.fg(checked ? Colors.white : (isWarning ? const Color(0xFFC62828) : const Color(0xFF443A55))),
                  fontSize: 12.sp,
                  fontWeight: checked ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
        ...warningsToday.map((option) {
          final reason = servant.warningReasons[key]?[option] ?? '';
          return Container(
            margin: EdgeInsets.only(top: 8.h),
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
            decoration: BoxDecoration(
              color: AppColors.bg(const Color(0xFFFFEBEE)),
              borderRadius: BorderRadius.circular(11.r),
              border: Border.all(color: AppColors.line(const Color(0xFFEF9A9A))),
            ),
            child: Row(children: [
              Icon(Icons.info_outline_rounded, size: 15.sp, color: AppColors.fg(_red)),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(reason.isEmpty ? '$option: لم يتم ذكر سبب' : '$option: $reason',
                    style: TextStyle(fontSize: 11.sp, color: AppColors.fg(const Color(0xFFB71C1C)), fontWeight: FontWeight.w600)),
              ),
              InkWell(
                onTap: () async {
                  final newReason = await _askReason(servant, option, initial: reason);
                  if (newReason == null || !mounted) return;
                  setState(() => _saveReason(servant, option, newReason));
                },
                child: Icon(Icons.edit_rounded, size: 16.sp, color: AppColors.fg(_red)),
              ),
            ]),
          );
        }),
      ]),
    );
  }
}
