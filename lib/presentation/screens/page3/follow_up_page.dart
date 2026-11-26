import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

class FollowUpPage extends StatefulWidget {
  final String classId;
  const FollowUpPage({super.key, required this.classId});

  @override
  State<FollowUpPage> createState() => _FollowUpPageState();
}

class _FollowUpPageState extends State<FollowUpPage> {
  bool loading = true;
  String? error;
  int requiredMeetings = 2;
  List<StudentModel> students = [];
  List<StudentModel> absentStudents = [];
  String meetingName = ''; // اسم الاجتماع (مثال: ابتدائي)
  String className = ''; // اسم الفصل (مثال: تانية اولاد)
  String churchName = '';
  String meetingDay = 'الجمعة';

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
      option == 'عيد الميلاد' || option == 'عيد ميلاد';

  Future<void> _load() async {
    try {
      final data = await StudentRepository().getStudents(widget.classId);
      final cls = await ClassRepository().getClassById(widget.classId);
      if (!mounted) return;
      setState(() {
        students = data;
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
        final attendanceOptions = options.entries.where((e) => !_isSpecial(e.key));
        return !attendanceOptions.any((e) => e.value);
      });
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    setState(() => absentStudents = result);
  }

  List<StudentModel> get visibleStudents {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return absentStudents;
    return absentStudents.where((student) =>
      student.name.toLowerCase().contains(query) ||
      student.code.toLowerCase().contains(query) ||
      student.phone.toLowerCase().contains(query)).toList();
  }

  Future<void> _shareReport() async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_reportText())}');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح واتساب لمشاركة التقرير')),
      );
    }
  }

  String _reportText() {
    final selected = selectedMeetings.map(_formatDate);
    final names = visibleStudents;
    final buffer = StringBuffer()
      ..writeln('قائمة الافتقاد')
      ..writeln('الكنيسة: $churchName')
      ..writeln('الاجتماع: $meetingName')
      ..writeln('الفصل: $className')
      ..writeln('تاريخ التقرير: ${DateTime.now().toString().split(' ').first}')
      ..writeln('الغياب في آخر $requiredMeetings اجتماعات: ${selected.join(' ، ')}')
      ..writeln('عدد الحالات: ${names.length}')
      ..writeln('--------------------------------');
    for (var i = 0; i < names.length; i++) {
      final s = names[i];
      buffer.writeln('${i + 1}. ${s.name} | ${s.phone.isEmpty ? 'لا يوجد رقم هاتف' : s.phone}');
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final names = visibleStudents;
    final selectedDates = selectedMeetings.map(_formatDate).toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: AppBar(
        centerTitle: true,
        title: const Text('قائمة الافتقاد'),
        actions: [
          IconButton(
            tooltip: 'مشاركة التقرير',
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
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF7552C8), Color(0xFF9679D5)],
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
                                if (churchName.isNotEmpty) _headerChip(Icons.church_rounded, churchName),
                                if (meetingName.isNotEmpty) _headerChip(Icons.groups_2_rounded, meetingName),
                                if (className.isNotEmpty) _headerChip(Icons.class_rounded, className),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text('متابعة المخدومين الغائبين',
                                style: TextStyle(color: Colors.white, fontSize: 19.sp, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 5),
                            Text('يعرض المخدومين الذين لم يتم تسجيل أي اختيار حضور لهم في الاجتماعات المتتالية المحددة.',
                                style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 12.sp)),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                _summaryValue('الحالات', '${absentStudents.length}'),
                                const SizedBox(width: 24),
                                _summaryValue('إجمالي المخدومين', '${students.length}'),
                                const Spacer(),
                                Icon(Icons.person_search_rounded, color: Colors.white.withOpacity(.8), size: 34),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('مدة الغياب المتتالي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp)),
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
                      Text('آخر $requiredMeetings اجتماعات ($meetingDay) من النهارده: ${selectedDates.join('  •  ')}',
                          style: TextStyle(color: Colors.black54, fontSize: 11.sp)),
                      const SizedBox(height: 16),
                      TextField(
                        controller: searchController,
                        onChanged: (value) => setState(() => searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'ابحث بالاسم أو الكود أو الهاتف',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: searchQuery.isEmpty ? null : IconButton(
                            onPressed: () { searchController.clear(); setState(() => searchQuery = ''); },
                            icon: const Icon(Icons.close_rounded),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Row(
                        children: [
                          Text('المخدومون المطلوب افتقادهم', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.sp)),
                          const Spacer(),
                          Text('${names.length} مخدوم', style: TextStyle(color: Colors.black54, fontSize: 12.sp)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (names.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                          child: Column(
                            children: [
                              Icon(Icons.check_circle_outline_rounded, size: 42, color: Colors.green.shade600),
                              const SizedBox(height: 10),
                              Text(absentStudents.isEmpty
                                  ? 'لا توجد حالات افتقاد مطابقة للاجتماعات المحددة.'
                                  : 'لا توجد نتائج مطابقة للبحث.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.black54, height: 1.5)),
                            ],
                          ),
                        )
                      else
                        ...names.map((student) => Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFECE8F4))),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFFFF0E8),
                              child: Text(student.name.trim().isEmpty ? '?' : student.name.trim().substring(0, 1), style: TextStyle(color: Color(0xFFB65A2B), fontWeight: FontWeight.bold)),
                            ),
                            title: Text(student.name, style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(student.phone.isEmpty ? 'لا يوجد رقم هاتف مسجل' : student.phone),
                            trailing: IconButton(
                              tooltip: 'اتصال',
                              icon: const Icon(Icons.call_rounded, color: Colors.green),
                              onPressed: student.phone.trim().isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: student.phone.replaceAll(RegExp(r'[^0-9+]'), ''))),
                            ),
                          ),
                        )),
                    ],
                  ),
                ),
    );
  }

  static String _formatDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    return '${parsed.day}/${parsed.month}/${parsed.year}';
  }

  Widget _headerChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.16),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: Colors.white, fontSize: 11.sp, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _summaryValue(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 23.sp)),
      Text(label, style: TextStyle(color: Colors.white70, fontSize: 11.sp)),
    ],
  );
}
