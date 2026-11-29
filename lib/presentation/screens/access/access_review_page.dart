import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/church_names.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/presentation/screens/access/access_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// الأدمن: مراجعة البيانات القديمة قبل قفل الصلاحيات.
/// - فصول مش مربوطة باجتماع
/// - كود اجتماع مستخدم في أكتر من كنيسة
/// - كنايس متسجلة بإسمين (دمج)
class AccessReviewPage extends StatefulWidget {
  const AccessReviewPage({super.key});

  @override
  State<AccessReviewPage> createState() => _AccessReviewPageState();
}

class _AccessReviewPageState extends State<AccessReviewPage> {
  final AccessRepository _repo = AccessRepository();
  List<ClassModel> _classes = const [];
  List<ChurchMeeting> _meetings = const [];
  List<ChurchModel> _churches = const [];
  bool _loading = true;
  String? _error;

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
      final results = await Future.wait([
        ClassRepository().fetchClasses(),
        _repo.fetchMeetings(),
        _repo.fetchChurches(),
      ]);
      if (!mounted) return;
      setState(() {
        _classes = results[0] as List<ClassModel>;
        _meetings = results[1] as List<ChurchMeeting>;
        _churches = results[2] as List<ChurchModel>;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _moveClass(ClassModel c) async {
    final target = await showMeetingPicker(context, title: 'نقل ${c.shortName} لاجتماع', meetings: _meetings);
    if (target == null || !mounted) return;
    final ok = await AccessUi.confirm(
      context,
      title: 'نقل الفصل',
      message: 'فصل "${c.id}" هيبقى تبع اجتماع ${target.title}.\n'
          'أمين الاجتماع ده هو اللي هيشوفه ويدير صلاحياته. '
          'المخدومين والحضور مش هيتأثروا.',
      ok: 'نقل',
    );
    if (!ok) return;
    try {
      await _repo.moveClassToMeeting(c, target);
      if (mounted) AccessUi.snack(context, 'اتنقل الفصل ✅');
      await _load();
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  Future<void> _mergeChurch(ChurchModel from) async {
    final others = _churches.where((c) => c.id != from.id).toList();
    final to = await showDialog<ChurchModel>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('دمج "${from.name}" في:'),
        content: SizedBox(
          width: 320.w,
          height: 360.h,
          child: ListView(children: [
            for (final c in others)
              ListTile(
                leading: const Icon(Icons.church_rounded),
                title: Text(c.name),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))],
      ),
    );
    if (to == null || !mounted) return;
    final ok = await AccessUi.confirm(
      context,
      title: 'دمج الكنيستين',
      message: 'كل اجتماعات وفصول "${from.name}" هتبقى تبع "${to.name}".\n'
          'أسماء الفصول ومعرّفاتها مش هتتغير.',
      ok: 'دمج',
    );
    if (!ok) return;
    try {
      await _repo.mergeChurch(from, to);
      if (mounted) AccessUi.snack(context, 'اتدمجت ✅');
      await _load();
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(AccessUi.background),
      appBar: AppBar(
        backgroundColor: AppColors.bg(AccessUi.purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('مراجعة البيانات',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text('تعذر التحميل: $_error'))
              : RefreshIndicator(onRefresh: _load, child: _content()),
    );
  }

  Widget _content() {
    final meetingCodes = _meetings.map((m) => m.adminCode).toSet();
    final noMeeting = _classes
        .where((c) => !isValidMeetingCode(c.adminCode) || !meetingCodes.contains(c.adminCode.trim()))
        .toList();

    final byCode = <String, List<ClassModel>>{};
    for (final c in _classes) {
      if (isValidMeetingCode(c.adminCode)) byCode.putIfAbsent(c.adminCode.trim(), () => []).add(c);
    }
    final mixed = byCode.entries
        .where((e) => e.value.map((c) => churchIdFor(c.churchName)).toSet().length > 1)
        .toList();

    final classCount = <String, int>{};
    for (final c in _classes) {
      final id = c.churchId.isNotEmpty ? c.churchId : churchIdFor(c.churchName);
      classCount[id] = (classCount[id] ?? 0) + 1;
    }

    final allGood = noMeeting.isEmpty && mixed.isEmpty;
    return ListView(
      padding: EdgeInsets.all(14.r),
      children: [
        AccessUi.card(
          child: Text(
            allGood
                ? 'كل الفصول مربوطة باجتماعات 👌\nراجع أسماء الكنايس تحت، لو فيه كنيسة متسجلة بإسمين ادمجهم.'
                : 'الحاجات اللي تحت محتاجة قرار منك قبل ما تنشر القواعد الجديدة.\n'
                    'لو لسه ماعملتش «تجهيز البيانات القديمة» اعمله الأول.',
            style: TextStyle(fontSize: 12.sp, height: 1.6, color: AppColors.fg(AccessUi.ink)),
          ),
        ),
        if (noMeeting.isNotEmpty)
          AccessUi.card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _title('فصول مش مربوطة باجتماع (${noMeeting.length})', AccessUi.red),
              Text('الفصول دي محدش هيشوفها غير الأدمن لحد ما تربطها باجتماع.',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              for (final c in noMeeting)
                _classRow(c, note: c.adminCode.trim().isEmpty ? 'من غير كود أمين' : 'الكود ${c.adminCode}'),
            ]),
          ),
        for (final e in mixed)
          AccessUi.card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _title('الكود ${e.key} مستخدم في أكتر من كنيسة', AccessUi.orange),
              Text('انقل الفصول اللي مش تبع الاجتماع ده لاجتماعها الصح.',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              for (final c in e.value) _classRow(c, note: c.churchName),
            ]),
          ),
        AccessUi.card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('الكنايس (${_churches.length})', AccessUi.purple),
            Text('لو نفس الكنيسة متسجلة بإسمين، اضغط «دمج» على واحدة منهم.',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
            for (final c in _churches)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.church_rounded, color: AppColors.fg(AccessUi.purple)),
                title: Text(c.name),
                subtitle: Text(
                    '${_meetings.where((m) => m.churchId == c.id).length} اجتماع • ${classCount[c.id] ?? 0} فصل'),
                trailing: TextButton(onPressed: () => _mergeChurch(c), child: const Text('دمج')),
              ),
          ]),
        ),
      ],
    );
  }

  Widget _title(String text, Color color) => Padding(
        padding: EdgeInsets.only(bottom: 4.h),
        child: Text(text, style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(color))),
      );

  Widget _classRow(ClassModel c, {required String note}) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.meeting_room_rounded, color: AppColors.fg(AccessUi.green)),
        title: Text(c.id, style: TextStyle(fontSize: 12.sp)),
        subtitle: Text(note, style: TextStyle(fontSize: 11.sp)),
        trailing: TextButton(onPressed: () => _moveClass(c), child: const Text('نقل')),
      );
}
