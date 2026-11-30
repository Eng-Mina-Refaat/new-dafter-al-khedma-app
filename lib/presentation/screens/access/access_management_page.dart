import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/core/contact_actions.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/access/access_requests_page.dart';
import 'package:absence_management/presentation/screens/access/access_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// صلاحيات الخدام في اجتماع: مين خادم على أنهي فصل، وأمناء الاجتماع.
/// أمين الاجتماع بيضيف ويشيل خدام فصول اجتماعه، والأدمن كمان بيعيّن الأمناء.
class AccessManagementPage extends StatefulWidget {
  final ChurchMeeting meeting;
  final bool isAdmin;

  const AccessManagementPage({super.key, required this.meeting, required this.isAdmin});

  @override
  State<AccessManagementPage> createState() => _AccessManagementPageState();
}

class _AccessManagementPageState extends State<AccessManagementPage> {
  final AccessRepository _repo = AccessRepository();
  late final Stream<List<ClassGrant>> _grants =
      _repo.watchClassGrantsOfMeeting(widget.meeting.adminCode);
  late final Stream<List<MeetingGrant>> _admins = _repo.watchMeetingAdmins(widget.meeting.adminCode);
  late final Stream<List<AccessRequest>> _pending =
      _repo.watchPendingRequests(adminCodes: [widget.meeting.adminCode]);

  List<ClassModel>? _classes;
  String? _error;

  ChurchMeeting get _m => widget.meeting;

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    try {
      final list = await ClassRepository().fetchClassesByAdminCode(_m.adminCode);
      list.sort((a, b) => a.shortName.compareTo(b.shortName));
      if (mounted) setState(() => _classes = list);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  bool _otherChurch(ServantLookup s) =>
      s.homeChurchId.isNotEmpty && _m.churchId.isNotEmpty && s.homeChurchId != _m.churchId;

  Future<void> _addToClass(ClassModel c, List<ClassGrant> grants) async {
    final s = await showServantPicker(
      context,
      title: 'إضافة خادم لفصل ${c.shortName}',
      churchId: _m.churchId,
      adminCode: _m.adminCode,
      isAdmin: widget.isAdmin,
      existing: grants.where((g) => g.classId == c.id).map((g) => g.uid).toSet(),
    );
    if (s == null || !mounted) return;
    if (grants.any((g) => g.classId == c.id && g.uid == s.uid)) {
      AccessUi.snack(context, '${s.name} خادم على الفصل ده بالفعل');
      return;
    }
    if (!widget.isAdmin && _otherChurch(s)) {
      await AccessUi.info(context, 'خادم من كنيسة تانية',
          'الخادم ده تبع كنيسة تانية. إضافته لفصل في كنيستك بتتم عن طريق الأدمن بس.');
      return;
    }
    try {
      await _repo.grantClass(
        uid: s.uid,
        servantName: s.name,
        servantPhone: s.phone,
        classId: c.id,
        classLabel: c.shortName,
        adminCode: _m.adminCode,
        churchId: _m.churchId,
        meetingName: _m.name,
        churchName: _m.churchName,
        source: AccessSource.manual,
      );
      if (mounted) AccessUi.snack(context, 'اتضاف ${s.name} على فصل ${c.shortName} ✅');
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر الإضافة: $e');
    }
  }

  Future<void> _removeGrant(ClassGrant g) async {
    final ok = await AccessUi.confirm(
      context,
      title: 'شيل الصلاحية',
      message: 'تشيل ${g.servantName} من فصل ${g.title}؟ مش هيقدر يفتح الفصل تاني لحد ما يتضاف من جديد.',
      ok: 'شيل',
      color: AccessUi.red,
    );
    if (!ok) return;
    try {
      await _repo.revokeClass(g);
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  /// رسالة جاهزة للخادم: الكود وخطوات الانضمام ولينك تحميل التطبيق.
  Future<void> _shareCode(ClassModel c) async {
    final code = c.classCode.trim();
    String apk = '';
    try {
      apk = (await AppUpdate.load(fromServer: false))?.apkUrl.trim() ?? '';
    } catch (_) {}
    final place = [
      if (_m.name.isNotEmpty) 'اجتماع ${_m.name}',
      if (_m.churchName.isNotEmpty) _m.churchName,
    ].join(' — ');
    final message = 'سلام ونعمة 🙏\n'
        'علشان تبقى خادم في فصل ${c.shortName}${place.isEmpty ? '' : ' ($place)'} على تطبيق «دفتر الخدمة»:\n\n'
        '1️⃣ افتح التطبيق وسجّل دخول بحسابك '
        '(لو مالكش حساب اعمل «حساب جديد» واستنى موافقة الأدمن).\n'
        '2️⃣ من الشاشة الرئيسية اضغط «انضم لفصل بالكود».\n'
        '3️⃣ اكتب كود الفصل: $code\n\n'
        'وأنا هوافق على طلبك أول ما يوصلني ✅'
        '${apk.isEmpty ? '' : '\n\n📲 لو التطبيق مش عندك نزّله من هنا:\n$apk'}';
    final ok = await ContactActions.whatsApp('', message);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) AccessUi.snack(context, 'واتساب مافتحش — الرسالة اتنسخت، الزقها في أي شات');
    }
  }

  Widget _codeRow(ClassModel c) {
    final code = c.classCode.trim();
    if (code.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: 6.h),
        child: Text('الفصل ده مالوش كود — اعمله كود من زرار «كود الفصل» في صفحة الاجتماع.',
            style: TextStyle(fontSize: 11.sp, color: AppColors.fg(AccessUi.orange))),
      );
    }
    return Container(
      margin: EdgeInsets.only(top: 8.h, bottom: 4.h),
      padding: EdgeInsets.fromLTRB(10.w, 6.h, 6.w, 6.h),
      decoration: BoxDecoration(
        color: AppColors.bg(AccessUi.purple.withOpacity(.07)),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(children: [
        Icon(Icons.vpn_key_rounded, size: 18.sp, color: AppColors.fg(AccessUi.purple)),
        SizedBox(width: 6.w),
        Text('كود الفصل: ', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
        Expanded(
          child: Text(code,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
        ),
        IconButton(
          tooltip: 'نسخ الكود',
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) AccessUi.snack(context, 'اتنسخ الكود $code');
          },
          icon: Icon(Icons.copy_rounded, size: 18.sp, color: AppColors.fg(AccessUi.purple)),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.bg(const Color(0xFF25A35A)),
            padding: EdgeInsets.symmetric(horizontal: 10.w),
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => _shareCode(c),
          icon: Icon(Icons.send_rounded, size: 16.sp),
          label: Text('ابعته واتساب', style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Future<void> _deleteClass(ClassModel c, int servants) async {
    final ok = await AccessUi.confirmDelete(
      context,
      title: 'مسح فصل ${c.shortName}',
      message: 'هيتمسح الفصل بكل مخدومينه وحضورهم وحساباتهم، '
          '${servants > 0 ? 'و$servants خادم ليهم صلاحية عليه هيطلعوا. ' : ''}'
          'مش هتقدر ترجّعه.',
    );
    if (!ok || !mounted) return;
    AccessUi.showBusy(context, 'جاري مسح الفصل...');
    try {
      await StudentRepository().deleteClassWithStudents(c.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'اتمسح فصل ${c.shortName}');
      await _loadClasses();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      AccessUi.snack(context, 'تعذر المسح: $e');
    }
  }

  Future<void> _addAdmin(List<MeetingGrant> admins) async {
    final s = await showServantPicker(
      context,
      title: 'تعيين أمين لاجتماع ${_m.name}',
      churchId: _m.churchId,
      adminCode: _m.adminCode,
      isAdmin: widget.isAdmin,
      existing: admins.map((a) => a.uid).toSet(),
    );
    if (s == null || !mounted) return;
    if (admins.any((a) => a.uid == s.uid)) {
      AccessUi.snack(context, '${s.name} أمين الاجتماع بالفعل');
      return;
    }
    try {
      await _repo.grantMeeting(
        uid: s.uid,
        servantName: s.name,
        servantPhone: s.phone,
        meeting: _m,
        source: AccessSource.manual,
      );
      if (mounted) AccessUi.snack(context, '${s.name} بقى أمين الاجتماع ✅');
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر: $e');
    }
  }

  Future<void> _removeAdmin(MeetingGrant g) async {
    final ok = await AccessUi.confirm(
      context,
      title: 'شيل أمين الاجتماع',
      message: 'تشيل ${g.servantName} من أمانة اجتماع ${_m.name}؟',
      ok: 'شيل',
      color: AccessUi.red,
    );
    if (!ok) return;
    try {
      await _repo.revokeMeeting(g);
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
        title: Text('صلاحيات الخدام',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
      ),
      // Column جوه SingleChildScrollView (مش ListView): الأجزاء اللي فيها
      // بيانات لحظية لازم تفضل موجودة وانت بتعمل scroll، وإلا الصفحة بتقلب رمادي.
      body: RefreshIndicator(
        onRefresh: _loadClasses,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(14.r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              _pendingBanner(),
              _adminsCard(),
              _classesSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => AccessUi.card(
        child: Row(children: [
          Icon(Icons.account_tree_rounded, color: AppColors.fg(AccessUi.purple), size: 28.sp),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('اجتماع ${_m.name}',
                  style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
              Text('${_m.churchName} • كود الاجتماع ${_m.adminCode}',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
              SizedBox(height: 4.h),
              Text(
                'كل خادم بيشوف الفصول اللي متضاف عليها بس. ضيف أو شيل الخدام من تحت كل فصل.',
                style: TextStyle(fontSize: 11.sp, height: 1.5, color: AppColors.fg(Colors.black54)),
              ),
            ]),
          ),
        ]),
      );

  Widget _pendingBanner() => StreamBuilder<List<AccessRequest>>(
        stream: _pending,
        builder: (context, snap) {
          final count = snap.data?.length ?? 0;
          if (count == 0) return const SizedBox.shrink();
          return Padding(
            padding: EdgeInsets.only(bottom: 12.h),
            child: Material(
              color: AppColors.bg(AccessUi.orange.withOpacity(.12)),
              borderRadius: BorderRadius.circular(16.r),
              child: ListTile(
                leading: Icon(Icons.how_to_reg_rounded, color: AppColors.fg(AccessUi.orange)),
                title: Text('فيه $count طلب انضمام مستني موافقتك',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AccessRequestsPage(
                    adminCodes: [_m.adminCode],
                    isAdmin: widget.isAdmin,
                  ),
                )),
              ),
            ),
          );
        },
      );

  Widget _adminsCard() => StreamBuilder<List<MeetingGrant>>(
        stream: _admins,
        builder: (context, snap) {
          final admins = snap.data ?? const <MeetingGrant>[];
          return AccessUi.card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.admin_panel_settings_rounded, color: AppColors.fg(AccessUi.purple)),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text('أمناء الاجتماع',
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
                ),
                if (widget.isAdmin)
                  TextButton.icon(
                    onPressed: () => _addAdmin(admins),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('تعيين أمين'),
                  ),
              ]),
              if (snap.hasError)
                Text('تعذر التحميل', style: TextStyle(color: AppColors.fg(AccessUi.red)))
              else if (admins.isEmpty)
                Text(
                  widget.isAdmin
                      ? 'لسه مفيش أمين. طلبات الانضمام بتروحلك إنت لحد ما تعيّن أمين.'
                      : 'مفيش أمناء متسجلين.',
                  style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54)),
                )
              else
                for (final a in admins)
                  AccessUi.servantRow(
                    name: a.servantName,
                    phone: a.servantPhone,
                    source: a.source,
                    onRemove: widget.isAdmin ? () => _removeAdmin(a) : null,
                  ),
            ]),
          );
        },
      );

  Widget _classesSection() {
    final classes = _classes;
    if (_error != null) {
      return AccessUi.card(child: Text('تعذر تحميل الفصول: $_error'));
    }
    if (classes == null) {
      return Padding(
        padding: EdgeInsets.all(30.r),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return StreamBuilder<List<ClassGrant>>(
      stream: _grants,
      builder: (context, snap) {
        final grants = snap.data ?? const <ClassGrant>[];
        final classIds = classes.map((c) => c.id).toSet();
        final orphans = grants.where((g) => !classIds.contains(g.classId)).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (classes.isEmpty)
            AccessUi.card(child: const Text('لسه مفيش فصول في الاجتماع ده.')),
          for (final c in classes) _classCard(c, grants),
          if (orphans.isNotEmpty)
            AccessUi.card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('صلاحيات على فصول اتنقلت أو اتمسحت',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.orange))),
                for (final g in orphans)
                  AccessUi.servantRow(
                    name: '${g.servantName} — ${g.title}',
                    phone: g.servantPhone,
                    source: g.source,
                    onRemove: () => _removeGrant(g),
                  ),
              ]),
            ),
        ]);
      },
    );
  }

  Widget _classCard(ClassModel c, List<ClassGrant> grants) {
    final mine = grants.where((g) => g.classId == c.id).toList();
    return AccessUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.meeting_room_rounded, color: AppColors.fg(AccessUi.green)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(c.shortName.isEmpty ? c.id : c.shortName,
                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
          ),
          Text('${mine.length} خادم', style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
          IconButton(
            tooltip: 'مسح الفصل',
            visualDensity: VisualDensity.compact,
            onPressed: () => _deleteClass(c, mine.length),
            icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(AccessUi.red), size: 20.sp),
          ),
        ]),
        _codeRow(c),
        if (mine.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 6.h),
            child: Text('مفيش خدام متضافين على الفصل ده.',
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
          ),
        for (final g in mine)
          AccessUi.servantRow(
            name: g.servantName,
            phone: g.servantPhone,
            source: g.source,
            onRemove: () => _removeGrant(g),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _addToClass(c, grants),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('إضافة خادم'),
          ),
        ),
      ]),
    );
  }
}
