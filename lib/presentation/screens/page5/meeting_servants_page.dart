import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/meeting_servants_models.dart';
import 'package:absence_management/data/repo/meeting_repository.dart';
import 'package:absence_management/presentation/reusable_widget/card_stats_section.dart';
import 'package:absence_management/presentation/reusable_widget/manage_cards_dialog.dart';
import 'package:absence_management/presentation/screens/page5/servants_attendance_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

/// خدام الاجتماع (لأمين الاجتماع): إضافة/تعديل/حذف الخدام، وكروت الخدام ونقاطها.
class MeetingServantsPage extends StatefulWidget {
  final String adminCode;
  final String defaultMeetingDay;

  const MeetingServantsPage({
    super.key,
    required this.adminCode,
    this.defaultMeetingDay = 'الجمعة',
  });

  @override
  State<MeetingServantsPage> createState() => _MeetingServantsPageState();
}

class _MeetingServantsPageState extends State<MeetingServantsPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _red = Color(0xFFD32F2F);
  static const Color _gold = Color(0xFFB7791F);
  static const List<String> _days = [
    'السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'
  ];

  final MeetingRepository _repo = MeetingRepository();
  final TextEditingController _searchController = TextEditingController();
  MeetingModel? _meeting;
  List<ServantModel> _servants = [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final meeting = await _repo.getOrCreate(widget.adminCode,
          meetingDay: widget.defaultMeetingDay);
      final servants = await _repo.getServants(meeting.id);
      if (!mounted) return;
      setState(() {
        _meeting = meeting;
        _servants = servants;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'تعذر تحميل بيانات الخدام.\nلو أول مرة تستخدم الصفحة دي، اتأكد إن قواعد Firestore بتسمح بمجموعة meetings.\n$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// آخر 8 مواعيد اجتماع (من النهارده ورا) حسب يوم الاجتماع.
  List<String> _recentMeetingDates([int count = 8]) {
    const weekDays = {
      'الاثنين': DateTime.monday,
      'الثلاثاء': DateTime.tuesday,
      'الأربعاء': DateTime.wednesday,
      'الخميس': DateTime.thursday,
      'الجمعة': DateTime.friday,
      'السبت': DateTime.saturday,
      'الأحد': DateTime.sunday,
    };
    final weekday = weekDays[_meeting?.meetingDay.trim()] ?? DateTime.friday;
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day);
    while (d.weekday != weekday) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    final dates = <String>[];
    for (var i = 0; i < count; i++) {
      dates.add('${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
      d = DateTime(d.year, d.month, d.day - 7);
    }
    return dates;
  }

  Future<void> _editServant([ServantModel? servant]) async {
    final name = TextEditingController(text: servant?.name ?? '');
    final phone = TextEditingController(text: servant?.phone ?? '');
    final notes = TextEditingController(text: servant?.notes ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.person_add_alt_1_rounded, color: AppColors.fg(_purple)),
        title: Text(servant == null ? 'إضافة خادم' : 'تعديل بيانات الخادم'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: servant == null,
              style: TextStyle(color: AppColors.fg(_ink)),
              decoration: const InputDecoration(
                  labelText: 'اسم الخادم', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              style: TextStyle(color: AppColors.fg(_ink)),
              decoration: const InputDecoration(
                  labelText: 'رقم الهاتف (اختياري)', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              maxLines: 2,
              style: TextStyle(color: AppColors.fg(_ink)),
              decoration: const InputDecoration(
                  labelText: 'ملاحظات / الخدمة (اختياري)', prefixIcon: Icon(Icons.notes_rounded)),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.pop(dialogContext, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved != true || _meeting == null) return;
    final updated = ServantModel(
      id: servant?.id ?? '',
      name: name.text.trim(),
      phone: phone.text.trim(),
      notes: notes.text.trim(),
      attendance: servant?.attendance ?? {},
      warningReasons: servant?.warningReasons,
    );
    try {
      if (servant == null) {
        await _repo.addServant(_meeting!.id, updated);
        _snack('تم إضافة ${updated.name}');
      } else {
        await _repo.updateServantInfo(_meeting!.id, updated);
        _snack('تم حفظ بيانات ${updated.name}');
      }
      await _load();
    } catch (e) {
      _snack('تعذر الحفظ: $e');
    }
  }

  Future<void> _deleteServant(ServantModel servant) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف خادم'),
        content: Text('هل أنت متأكد من حذف ${servant.name} وكل الحضور المسجل له؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(_red)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || _meeting == null) return;
    try {
      await _repo.deleteServant(_meeting!.id, servant.id);
      setState(() => _servants.removeWhere((s) => s.id == servant.id));
      _snack('تم حذف ${servant.name}');
    } catch (e) {
      _snack('تعذر الحذف: $e');
    }
  }

  Future<void> _editCards() async {
    final meeting = _meeting;
    if (meeting == null) return;
    final result = await showCardsEditorDialog(
      context,
      title: 'كروت الخدام',
      options: meeting.servantCards,
      cardPoints: meeting.servantCardPoints,
    );
    if (result == null) return;
    try {
      await _repo.updateCards(meeting.id, result.options, result.cardPoints);
      setState(() => _meeting = meeting.copyWith(
          servantCards: result.options, servantCardPoints: result.cardPoints));
      _snack('تم حفظ كروت الخدام');
    } catch (e) {
      _snack('تعذر حفظ الكروت: $e');
    }
  }

  Future<void> _changeDay() async {
    final meeting = _meeting;
    if (meeting == null) return;
    final day = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('يوم اجتماع الخدام'),
        children: _days
            .map((d) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogContext, d),
                  child: Row(children: [
                    Icon(d == meeting.meetingDay ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: AppColors.fg(_purple), size: 20),
                    const SizedBox(width: 10),
                    Text(d),
                  ]),
                ))
            .toList(),
      ),
    );
    if (day == null || day == meeting.meetingDay) return;
    try {
      await _repo.updateMeetingDay(meeting.id, day);
      setState(() => _meeting = meeting.copyWith(meetingDay: day));
    } catch (e) {
      _snack('تعذر تغيير اليوم: $e');
    }
  }

  void _openAttendance() {
    final meeting = _meeting;
    if (meeting == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute(
            builder: (_) => ServantsAttendancePage(meeting: meeting)))
        .then((_) => _load());
  }

  void _showDetails(ServantModel servant) {
    final meeting = _meeting!;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * .85),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.bg(Color(0xFFF6F5FA)),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(
                child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(color: AppColors.bg(Colors.black12), borderRadius: BorderRadius.circular(8))),
              ),
              const SizedBox(height: 16),
              Text(servant.name, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
              const SizedBox(height: 4),
              Text('${servant.points(meeting.servantCardPoints)} نقطة • ${servant.warningsCount} تحذير',
                  style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
              if (servant.notes.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(servant.notes, style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
              ],
              const SizedBox(height: 14),
              CardStatsSection(
                student: servant.toStudentView(meeting.servantCardPoints),
                options: meeting.servantCards,
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('خدام الاجتماع',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
        actions: [
          IconButton(tooltip: 'تحديث', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: _meeting == null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.bg(const Color(0xFF82AD2E)),
              foregroundColor: AppColors.fg(Colors.white),
              onPressed: () => _editServant(),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة خادم'),
            ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: _purple));
    if (_error != null || _meeting == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24.r),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.error_outline_rounded, color: AppColors.fg(_red), size: 40.sp),
            SizedBox(height: 10.h),
            Text(_error ?? 'تعذر تحميل البيانات',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.black54))),
            SizedBox(height: 12.h),
            ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ]),
        ),
      );
    }
    final meeting = _meeting!;
    final recent = _recentMeetingDates();
    final query = _search.trim().toLowerCase();
    final visible = _servants
        .where((s) => query.isEmpty || s.name.toLowerCase().contains(query) || s.phone.contains(query))
        .toList();
    final lastDate = recent.first;
    final presentLast = _servants.where((s) => s.isPresent(lastDate)).length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 90.h),
        children: [
          Container(
            padding: EdgeInsets.all(16.r),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: AppColors.grad([_purple, Color(0xFF5740A0)]),
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(22.r),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.diversity_3_rounded, color: AppColors.fg(Colors.white), size: 24.sp),
                SizedBox(width: 9.w),
                Expanded(
                  child: Text('خدام الاجتماع',
                      style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 16.sp, fontWeight: FontWeight.w800)),
                ),
                InkWell(
                  onTap: _changeDay,
                  borderRadius: BorderRadius.circular(10.r),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
                    decoration: BoxDecoration(
                        color: AppColors.bg(Colors.white.withOpacity(.16)), borderRadius: BorderRadius.circular(10.r)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.event_rounded, color: AppColors.fg(Colors.white), size: 14.sp),
                      SizedBox(width: 4.w),
                      Text('يوم ${meeting.meetingDay}',
                          style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 11.sp, fontWeight: FontWeight.w700)),
                      Icon(Icons.edit_rounded, color: AppColors.fg(Colors.white70), size: 12.sp),
                    ]),
                  ),
                ),
              ]),
              SizedBox(height: 14.h),
              Row(children: [
                Expanded(child: _metric('عدد الخدام', '${_servants.length}')),
                Container(width: 1, height: 34.h, color: AppColors.bg(Colors.white24)),
                Expanded(child: _metric('حضروا آخر اجتماع', '$presentLast')),
                Container(width: 1, height: 34.h, color: AppColors.bg(Colors.white24)),
                Expanded(child: _metric('كروت الخدام', '${meeting.servantCards.length}')),
              ]),
            ]),
          ),
          SizedBox(height: 12.h),
          Row(children: [
            Expanded(
              child: _bigButton(Icons.fact_check_rounded, 'تسجيل حضور الخدام', const Color(0xFF548B2A), _openAttendance),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: _bigButton(Icons.style_rounded, 'كروت الخدام والنقاط', _gold, _editCards),
            ),
          ]),
          SizedBox(height: 12.h),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _search = v),
            style: TextStyle(color: AppColors.fg(_ink)),
            decoration: InputDecoration(
              hintText: 'ابحث باسم الخادم أو رقمه',
              prefixIcon: Icon(Icons.search_rounded, color: AppColors.fg(_purple)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(15.r), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15.r), borderSide: BorderSide.none),
            ),
          ),
          SizedBox(height: 12.h),
          if (_servants.isEmpty)
            Padding(
              padding: EdgeInsets.all(30.r),
              child: Column(children: [
                Icon(Icons.group_add_rounded, size: 50.sp, color: AppColors.fg(_purple.withOpacity(.4))),
                SizedBox(height: 10.h),
                Text('لسه مفيش خدام. اضغط "إضافة خادم" تحت.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.black54))),
              ]),
            )
          else
            ...visible.map((s) => _servantCard(s, meeting, recent)),
        ],
      ),
    );
  }

  Widget _metric(String label, String value) => Column(children: [
        Text(value, style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 19.sp, fontWeight: FontWeight.w900)),
        Text(label, textAlign: TextAlign.center, style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 10.5.sp)),
      ]);

  Widget _bigButton(IconData icon, String label, Color color, VoidCallback onTap) => Material(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16.r),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 14.h, horizontal: 8.w),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: AppColors.line(color.withOpacity(.3))),
            ),
            child: Column(children: [
              Icon(icon, color: AppColors.fg(color), size: 24.sp),
              SizedBox(height: 6.h),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.fg(_ink), fontSize: 12.sp, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );

  Widget _servantCard(ServantModel servant, MeetingModel meeting, List<String> recent) {
    final points = servant.points(meeting.servantCardPoints);
    final warnings = servant.warningsCount;
    final attended = recent.where(servant.isPresent).length;
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: AppColors.line(warnings > 0 ? Colors.red.shade200 : const Color(0xFFECE8F4))),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17.r),
        onTap: () => _showDetails(servant),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12.w, 10.h, 4.w, 10.h),
          child: Row(children: [
            CircleAvatar(
              radius: 20.r,
              backgroundColor: AppColors.bg(const Color(0xFFEDE7FA)),
              child: Text(servant.name.trim().isEmpty ? '؟' : servant.name.trim()[0],
                  style: TextStyle(color: AppColors.fg(const Color(0xFF6040AD)), fontWeight: FontWeight.bold, fontSize: 15.sp)),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(servant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                if (servant.notes.isNotEmpty)
                  Text(servant.notes,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
                SizedBox(height: 5.h),
                Wrap(spacing: 5.w, runSpacing: 5.h, children: [
                  _pill(Icons.stars_rounded, '$points نقطة', _gold, const Color(0xFFFFF5D9)),
                  _pill(Icons.event_available_rounded, 'حضر $attended من آخر ${recent.length}',
                      const Color(0xFF548B2A), const Color(0xFFEAF6E5)),
                  if (warnings > 0)
                    _pill(Icons.warning_amber_rounded, '$warnings تحذير', Colors.white, Colors.red.shade600),
                ]),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'خيارات',
              icon: Icon(Icons.more_vert_rounded, color: AppColors.fg(Colors.black45)),
              onSelected: (value) {
                switch (value) {
                  case 'details':
                    _showDetails(servant);
                  case 'edit':
                    _editServant(servant);
                  case 'call':
                    launchUrl(Uri(scheme: 'tel', path: servant.phone));
                  case 'delete':
                    _deleteServant(servant);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                    value: 'details',
                    child: ListTile(
                        leading: Icon(Icons.insights_rounded),
                        title: Text('الكروت والإحصائيات'),
                        contentPadding: EdgeInsets.zero)),
                const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                        leading: Icon(Icons.edit_rounded), title: Text('تعديل'), contentPadding: EdgeInsets.zero)),
                if (servant.phone.isNotEmpty)
                  const PopupMenuItem(
                      value: 'call',
                      child: ListTile(
                          leading: Icon(Icons.call_rounded), title: Text('اتصال'), contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                        leading: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
                        title: Text('حذف'),
                        contentPadding: EdgeInsets.zero)),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color fg, Color bg) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
        decoration: BoxDecoration(color: AppColors.bg(bg), borderRadius: BorderRadius.circular(8.r)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12.sp, color: AppColors.fg(fg)),
          SizedBox(width: 3.w),
          Text(label, style: TextStyle(color: AppColors.fg(fg), fontSize: 10.5.sp, fontWeight: FontWeight.w800)),
        ]),
      );
}

