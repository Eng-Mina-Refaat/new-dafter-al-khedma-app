import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/birthdays.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/lesson_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// مواضيع الدروس: الخادم بيكتب موضوع كل اجتماع، فيتعمل أرشيف،
/// والتطبيق بينبّه لو الموضوع اتشرح قبل كده.
class LessonsPage extends StatefulWidget {
  final String classId;
  const LessonsPage({super.key, required this.classId});

  @override
  State<LessonsPage> createState() => _LessonsPageState();
}

class _LessonsPageState extends State<LessonsPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _teal = Color(0xFF1E8C8C);

  final LessonRepository _repo = LessonRepository();
  List<LessonNote> _notes = [];
  String _meetingDay = 'الجمعة';
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cls = await ClassRepository().getClassById(widget.classId);
      final notes = await _repo.forClass(widget.classId);
      if (!mounted) return;
      setState(() {
        _meetingDay = cls?.meetingDay ?? 'الجمعة';
        _notes = notes;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل المواضيع';
        _loading = false;
      });
    }
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// يوم الاجتماع الأقرب (النهارده أو اللي جاي لو لسه مجاش، أو آخر واحد).
  DateTime get _defaultDate {
    final weekday = Birthdays.weekDays[_meetingDay.trim()] ?? DateTime.friday;
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day);
    while (d.weekday != weekday) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return d;
  }

  static String _pretty(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return '${days[d.weekday - 1]} ${d.day} ${Birthdays.monthNames[d.month - 1]} ${d.year}';
  }

  Future<void> _edit([LessonNote? existing]) async {
    var date = existing?.date ?? _key(_defaultDate);
    final topic = TextEditingController(text: existing?.topic ?? '');
    final verse = TextEditingController(text: existing?.verse ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final repeats = LessonRepository.similar(_notes, topic.text, date);
          return Padding(
            padding: EdgeInsets.fromLTRB(
                18, 0, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(existing == null ? 'موضوع درس جديد' : 'تعديل الموضوع',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 17.sp,
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg(_ink))),
                  SizedBox(height: 12.h),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(DateTime.now().year + 1, 12, 31),
                      );
                      if (picked != null) setSheet(() => date = _key(picked));
                    },
                    icon: const Icon(Icons.event_rounded),
                    label: Text(_pretty(date)),
                  ),
                  SizedBox(height: 10.h),
                  TextField(
                    controller: topic,
                    onChanged: (_) => setSheet(() {}),
                    decoration: _input('موضوع الدرس', 'مثال: الابن الضال'),
                  ),
                  if (repeats.isNotEmpty) ...[
                    SizedBox(height: 8.h),
                    Container(
                      padding: EdgeInsets.all(10.r),
                      decoration: BoxDecoration(
                        color: AppColors.bg(const Color(0xFFFFF4E0)),
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: AppColors.fg(Color(0xFF9A5B00))),
                          SizedBox(width: 6.w),
                          Expanded(
                            child: Text(
                              'الموضوع ده (أو شبهه) اتشرح قبل كده:\n' +
                                  repeats
                                      .take(3)
                                      .map((n) => '• «${n.topic}» — ${_pretty(n.date)}')
                                      .join('\n'),
                              style: TextStyle(
                                  fontSize: 11.5.sp,
                                  height: 1.5,
                                  color: AppColors.fg(const Color(0xFF9A5B00))),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: 10.h),
                  TextField(
                    controller: verse,
                    decoration: _input('آية الدرس (اختياري)', 'مثال: لوقا 15: 11-32'),
                  ),
                  SizedBox(height: 10.h),
                  TextField(
                    controller: notes,
                    minLines: 2,
                    maxLines: 5,
                    decoration: _input('ملاحظات (اختياري)',
                        'النشاط، الوسيلة، اللي حصل في الاجتماع…'),
                  ),
                  SizedBox(height: 14.h),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.bg(_purple),
                      minimumSize: Size.fromHeight(48.h),
                    ),
                    onPressed: topic.text.trim().isEmpty
                        ? null
                        : () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('حفظ'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved != true || !mounted) return;
    final note = await _repo.save(widget.classId,
        date: date, topic: topic.text, verse: verse.text, notes: notes.text);
    if (!mounted) return;
    setState(() {
      _notes.removeWhere((n) => n.date == note.date);
      _notes = [note, ..._notes]..sort((a, b) => b.date.compareTo(a.date));
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('اتحفظ الموضوع ✓')));
  }

  Future<void> _delete(LessonNote n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسح الموضوع؟'),
        content: Text('«${n.topic}» — ${_pretty(n.date)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(const Color(0xFFC94B55))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _notes.removeWhere((x) => x.date == n.date));
    try {
      await _repo.delete(widget.classId, n.date);
    } catch (_) {}
  }

  InputDecoration _input(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppColors.bg(const Color(0xFFF6F5FA)),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final q = LessonRepository.normalize(_search);
    final visible = q.isEmpty
        ? _notes
        : _notes
            .where((n) => LessonRepository.normalize(
                    '${n.topic} ${n.verse} ${n.notes}')
                .contains(q))
            .toList();
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(centerTitle: true, title: const Text('مواضيع الدروس')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        onPressed: _loading ? null : () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('موضوع جديد'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 90.h),
                    children: [
                      Container(
                        padding: EdgeInsets.all(16.r),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: AppColors.grad([Color(0xFF1E8C8C), Color(0xFF4FB3A9)]),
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
                                Text('${_notes.length} موضوع اتشرح',
                                    style: TextStyle(
                                        color: AppColors.fg(Colors.white),
                                        fontSize: 19.sp,
                                        fontWeight: FontWeight.w900)),
                                SizedBox(height: 4.h),
                                Text(
                                  'اكتب موضوع كل اجتماع — والتطبيق هينبّهك لو الموضوع اتشرح قبل كده.',
                                  style: TextStyle(
                                      color: AppColors.fg(Colors.white.withOpacity(.92)),
                                      fontSize: 12.sp,
                                      height: 1.5),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.menu_book_rounded,
                              color: AppColors.fg(Colors.white), size: 42.sp),
                        ]),
                      ),
                      SizedBox(height: 12.h),
                      TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'ابحث في المواضيع',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: AppColors.bg(Colors.white),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      if (visible.isEmpty)
                        Container(
                          padding: EdgeInsets.all(20.r),
                          decoration: BoxDecoration(
                              color: AppColors.bg(Colors.white),
                              borderRadius: BorderRadius.circular(16.r)),
                          child: Text(
                            _notes.isEmpty
                                ? 'لسه مفيش مواضيع متسجّلة. دوس «موضوع جديد» واكتب موضوع آخر اجتماع.'
                                : 'مفيش نتايج.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.fg(Colors.black54), height: 1.6),
                          ),
                        )
                      else
                        for (final n in visible) _tile(n),
                    ],
                  ),
                ),
    );
  }

  Widget _tile(LessonNote n) => Container(
        margin: EdgeInsets.only(bottom: 9.h),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        ),
        child: ListTile(
          onTap: () => _edit(n),
          contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
          leading: CircleAvatar(
            backgroundColor: AppColors.bg(_teal.withOpacity(.12)),
            child: Icon(Icons.menu_book_rounded, color: AppColors.fg(_teal)),
          ),
          title: Text(n.topic,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14.sp, color: AppColors.fg(_ink))),
          subtitle: Text(
            [
              _pretty(n.date),
              if (n.verse.isNotEmpty) '📖 ${n.verse}',
              if (n.notes.isNotEmpty) n.notes,
              if (n.byName.isNotEmpty) '✍️ ${n.byName}',
            ].join('\n'),
            style: TextStyle(fontSize: 11.5.sp, height: 1.5, color: AppColors.fg(Colors.black54)),
          ),
          trailing: IconButton(
            tooltip: 'مسح',
            onPressed: () => _delete(n),
            icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.black38)),
          ),
        ),
      );
}
