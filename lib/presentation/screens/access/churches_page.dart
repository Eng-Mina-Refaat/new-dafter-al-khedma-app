import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:absence_management/presentation/screens/access/access_management_page.dart';
import 'package:absence_management/presentation/screens/access/access_requests_page.dart';
import 'package:absence_management/presentation/screens/access/access_review_page.dart';
import 'package:absence_management/presentation/screens/access/access_widgets.dart';
import 'package:absence_management/presentation/screens/page2/home_page.dart';
import 'package:absence_management/presentation/screens/page5/spacific_classes_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// الأدمن: الكنايس والاجتماعات وأمناءها وطلبات الانضمام.
class ChurchesPage extends StatefulWidget {
  /// جوه تبويبات الأدمن (من غير زرار رجوع، وبالقائمة والجرس).
  final bool embedded;
  const ChurchesPage({super.key, this.embedded = false});

  @override
  State<ChurchesPage> createState() => _ChurchesPageState();
}

class _ChurchesPageState extends State<ChurchesPage> {
  final AccessRepository _repo = AccessRepository();
  late final Stream<List<ChurchModel>> _churches = _repo.watchChurches();
  late final Stream<List<ChurchMeeting>> _meetings = _repo.watchMeetings();
  late final Stream<List<AccessRequest>> _pending = _repo.watchPendingRequests();
  bool _migrating = false;

  static const List<String> _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  static const List<String> _meetingNames = ['حضانة', 'ابتدائي', 'اعدادي', 'ثانوي', 'شباب', 'سيدات'];

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _runMigration() async {
    final ok = await AccessUi.confirm(
      context,
      title: 'تجهيز البيانات القديمة',
      message: 'هيتعمل سجل للكنايس والاجتماعات من الفصول الموجودة، '
          'وكل خادم عامل فصل هياخد صلاحية عليه، وأكواد الفصول هتتسجل، '
          'وكل مخدوم هيتعمله فهرس يوصّله لفصله وقت الدخول.\n\n'
          'مفيش أي بيانات هتتمسح أو تتغير — بيتضاف بس. '
          'تقدر تشغّله أكتر من مرة بأمان.',
      ok: 'ابدأ',
    );
    if (!ok) return;
    setState(() => _migrating = true);
    try {
      final r = await _repo.buildRegistryFromClasses();
      if (!mounted) return;
      final problems = r.problems.isEmpty
          ? 'مفيش مشاكل 👌'
          : 'محتاج تراجع (${r.problems.length}):\n• ${r.problems.join('\n• ')}';
      await AccessUi.info(
        context,
        'خلص التجهيز ✅',
        'كنايس جديدة: ${r.churchesCreated}\n'
            'اجتماعات جديدة: ${r.meetingsCreated}\n'
            'فصول اتربطت بكنيستها: ${r.classesUpdated}\n'
            'صلاحيات لعاملين الفصول: ${r.grantsCreated}\n'
            'أكواد فصول اتسجلت: ${r.codesRegistered}\n'
            'مخدومين اتعملهم فهرس دخول: ${r.lookupsCreated}\n\n$problems',
      );
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر التجهيز: $e');
    } finally {
      if (mounted) setState(() => _migrating = false);
    }
  }

  Future<void> _addChurch() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('كنيسة جديدة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'مثال: الاباء الرسل بقلوصنا'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('إضافة')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    try {
      await _repo.addChurch(name);
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  Future<void> _addMeeting(ChurchModel church) async {
    String code;
    try {
      code = await _repo.generateMeetingCode();
    } catch (e) {
      if (mounted) AccessUi.snack(context, '$e');
      return;
    }
    if (!mounted) return;
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController(text: code);
    String day = 'الجمعة';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('اجتماع جديد في ${church.name}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم الاجتماع', hintText: 'مثال: اعدادي'),
              ),
              SizedBox(height: 6.h),
              Wrap(spacing: 6.w, children: [
                for (final n in _meetingNames)
                  ActionChip(label: Text(n), onPressed: () => setLocal(() => nameCtrl.text = n)),
              ]),
              SizedBox(height: 10.h),
              DropdownButtonFormField<String>(
                value: day,
                decoration: const InputDecoration(labelText: 'يوم الاجتماع'),
                items: [for (final d in _days) DropdownMenuItem(value: d, child: Text(d))],
                onChanged: (v) => setLocal(() => day = v ?? day),
              ),
              SizedBox(height: 10.h),
              TextField(
                controller: codeCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'كود الاجتماع',
                  helperText: 'معرّف ثابت للاجتماع. الصلاحيات بقت بالحسابات مش بالكود.',
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    final finalCode = codeCtrl.text.trim();
    nameCtrl.dispose();
    codeCtrl.dispose();
    if (ok != true || name.isEmpty || finalCode.isEmpty) return;
    try {
      await _repo.addMeeting(church: church, name: name, meetingDay: day, adminCode: finalCode);
      if (mounted) AccessUi.snack(context, 'اتضاف اجتماع $name ✅ — عيّن أمينه من «الصلاحيات»');
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  Future<void> _editMeeting(ChurchMeeting m) async {
    final nameCtrl = TextEditingController(text: m.name);
    String day = _days.contains(m.meetingDay) ? m.meetingDay : 'الجمعة';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('تعديل الاجتماع'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم الاجتماع')),
            SizedBox(height: 10.h),
            DropdownButtonFormField<String>(
              value: day,
              decoration: const InputDecoration(labelText: 'يوم الاجتماع'),
              items: [for (final d in _days) DropdownMenuItem(value: d, child: Text(d))],
              onChanged: (v) => setLocal(() => day = v ?? day),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok != true || name.isEmpty) return;
    try {
      final n = await _repo.updateMeetingInfo(m, name: name, meetingDay: day);
      if (mounted) AccessUi.snack(context, 'اتعدّل الاجتماع في السجل و$n فصل ✅');
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  Future<void> _deleteMeeting(ChurchMeeting m) async {
    int classes;
    try {
      classes = await _repo.countMeetingClasses(m.adminCode);
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
      return;
    }
    if (!mounted) return;
    final ok = await AccessUi.confirmDelete(
      context,
      title: 'مسح اجتماع ${m.name}',
      message: classes == 0
          ? 'الاجتماع هيتمسح، وأمناءه وكل الصلاحيات والطلبات عليه هتتشال.'
          : 'هيتمسح الاجتماع و$classes فصل جواه بكل مخدومينهم وحضورهم وحساباتهم، '
              'وكل الخدام اللي ليهم صلاحية عليه هيطلعوا.\nمش هتقدر ترجّعه.',
    );
    if (!ok || !mounted) return;
    AccessUi.showBusy(context, 'جاري مسح الاجتماع...');
    try {
      final n = await _repo.deleteMeeting(m);
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'اتمسح اجتماع ${m.name}${n > 0 ? ' و$n فصل' : ''}');
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'تعذر المسح: $e');
    }
  }

  Future<void> _deleteChurch(ChurchModel church, List<ChurchMeeting> meetings) async {
    final ok = await AccessUi.confirmDelete(
      context,
      title: 'مسح كنيسة ${church.name}',
      message: meetings.isEmpty
          ? 'الكنيسة هتتمسح من السجل.'
          : 'هتتمسح الكنيسة و${meetings.length} اجتماع بكل فصولهم ومخدومينهم، '
              'وكل الخدام اللي ليهم صلاحية عليهم هيطلعوا.\nمش هتقدر ترجّعها.',
    );
    if (!ok || !mounted) return;
    AccessUi.showBusy(context, 'جاري مسح الكنيسة...');
    try {
      final n = await _repo.deleteChurch(church);
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'اتمسحت كنيسة ${church.name}${n > 0 ? ' و$n فصل' : ''}');
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'تعذر المسح: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(AccessUi.background),
      appBar: widget.embedded
          ? AdminUi.appBar(context, 'الكنايس والاجتماعات')
          : AppBar(
              backgroundColor: AppColors.bg(AccessUi.purple),
              foregroundColor: AppColors.fg(Colors.white),
              centerTitle: true,
              title: Text('الكنايس والاجتماعات',
                  style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addChurch,
        icon: const Icon(Icons.add_business_rounded),
        label: const Text('كنيسة جديدة'),
      ),
      body: StreamBuilder<List<ChurchModel>>(
        stream: _churches,
        builder: (context, churchSnap) => StreamBuilder<List<ChurchMeeting>>(
          stream: _meetings,
          builder: (context, meetingSnap) {
            final churches = List<ChurchModel>.from(churchSnap.data ?? const <ChurchModel>[]);
            final meetings = meetingSnap.data ?? const <ChurchMeeting>[];
            final known = churches.map((c) => c.id).toSet();
            for (final m in meetings) {
              if (m.churchId.isNotEmpty && !known.contains(m.churchId)) {
                known.add(m.churchId);
                churches.add(ChurchModel(id: m.churchId, name: m.churchName.isEmpty ? m.churchId : m.churchName));
              }
            }
            final orphanMeetings = meetings.where((m) => m.churchId.isEmpty).toList();
            // Column مش ListView: علشان الأجزاء اللي فيها بيانات لحظية ماتتشالش وانت بتعمل scroll
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 90.h),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _toolsCard(),
                if (churchSnap.hasData && churches.isEmpty)
                  AccessUi.card(
                    child: const Text(
                        'لسه مفيش كنايس متسجلة. لو عندك فصول قديمة اضغط «تجهيز البيانات القديمة» الأول.'),
                  ),
                for (final c in churches)
                  _churchCard(c, meetings.where((m) => m.churchId == c.id).toList()),
                if (orphanMeetings.isNotEmpty)
                  _churchCard(const ChurchModel(id: '', name: 'اجتماعات من غير كنيسة'), orphanMeetings),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _toolsCard() => AccessUi.card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          StreamBuilder<List<AccessRequest>>(
            stream: _pending,
            builder: (context, snap) {
              final count = snap.data?.length ?? 0;
              return FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.bg(count > 0 ? AccessUi.orange : AccessUi.purple)),
                onPressed: () => _push(const AccessRequestsPage(isAdmin: true)),
                icon: const Icon(Icons.how_to_reg_rounded),
                label: Text(count > 0 ? 'طلبات الانضمام ($count)' : 'طلبات الانضمام'),
              );
            },
          ),
          SizedBox(height: 8.h),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _migrating ? null : _runMigration,
                icon: _migrating
                    ? SizedBox(width: 16.r, height: 16.r, child: const CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_fix_high_rounded),
                label: const Text('تجهيز البيانات القديمة'),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _push(const AccessReviewPage()),
                icon: const Icon(Icons.rule_rounded),
                label: const Text('مراجعة البيانات'),
              ),
            ),
          ]),
        ]),
      );

  Widget _churchCard(ChurchModel church, List<ChurchMeeting> meetings) {
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          leading: Icon(Icons.church_rounded, color: AppColors.fg(AccessUi.purple)),
          title: Text(church.name,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.sp, color: AppColors.fg(AccessUi.ink))),
          subtitle: Text('${meetings.length} اجتماع',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
          childrenPadding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 10.h),
          children: [
            for (final m in meetings) _meetingTile(m),
            if (church.id.isNotEmpty)
              Row(children: [
                TextButton.icon(
                  onPressed: () => _addMeeting(church),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('اجتماع جديد'),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppColors.fg(AccessUi.red)),
                  onPressed: () => _deleteChurch(church, meetings),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('مسح الكنيسة'),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _meetingTile(ChurchMeeting m) {
    return Card(
      elevation: 0,
      color: AppColors.bg(const Color(0xFFF7F4FD)),
      margin: EdgeInsets.only(bottom: 8.h),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
      child: ListTile(
        leading: Icon(Icons.account_tree_rounded, color: AppColors.fg(AccessUi.green)),
        title: Text('اجتماع ${m.name}',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
        subtitle: Text('يوم ${m.meetingDay} • الكود ${m.adminCode}',
            style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
        onTap: () => _push(AccessManagementPage(meeting: m, isAdmin: true)),
        trailing: PopupMenuButton<String>(
          tooltip: 'خيارات',
          onSelected: (v) {
            switch (v) {
              case 'access':
                _push(AccessManagementPage(meeting: m, isAdmin: true));
              case 'open':
                _push(SpacificClassesPage(adminCode: m.adminCode));
              case 'class':
                _push(HomePage(meeting: m));
              case 'edit':
                _editMeeting(m);
              case 'delete':
                _deleteMeeting(m);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'access', child: Text('الصلاحيات والأمناء')),
            PopupMenuItem(value: 'open', child: Text('فتح الاجتماع')),
            PopupMenuItem(value: 'class', child: Text('فصل جديد')),
            PopupMenuItem(value: 'edit', child: Text('تعديل الاسم واليوم')),
            PopupMenuItem(
              value: 'delete',
              child: Text('مسح الاجتماع', style: TextStyle(color: AccessUi.red)),
            ),
          ],
        ),
      ),
    );
  }
}
