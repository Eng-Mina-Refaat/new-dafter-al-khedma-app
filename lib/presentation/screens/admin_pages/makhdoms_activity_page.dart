import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/makhdom_activity_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// المخدومين اللي سجّلوا دخول في التطبيق (للأدمن): الكود والاسم والفصل والاجتماع
/// والكنيسة وآخر دخول، مع إيقاف/رفض الحساب وحذفه.
class MakhdomsActivityPage extends StatefulWidget {
  const MakhdomsActivityPage({super.key});

  @override
  State<MakhdomsActivityPage> createState() => _MakhdomsActivityPageState();
}

class _MakhdomsActivityPageState extends State<MakhdomsActivityPage> {
  final StudentRepository _repo = StudentRepository();
  final TextEditingController _searchController = TextEditingController();
  List<MakhdomActivity> _items = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _filter = 'all'; // all | active | inactive | blocked | updated | outdated

  /// رقم أحدث نسخة (من «إصدار التطبيق») علشان نعرف مين حدّث.
  int _latestBuild = 0;

  bool _isUpdated(MakhdomActivity m) =>
      _latestBuild > 0 ? m.appBuild >= _latestBuild : m.appBuild > 0;

  /// مسح تلقائي لتسجيلات المخدومين اللي مدخلوش من أكتر من 24 ساعة.
  static const String _autoCleanKey = 'makhdom_activity_auto_clean';
  static const Duration _staleAfter = Duration(hours: 24);
  bool _autoClean = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoClean = prefs.getBool(_autoCleanKey) ?? false;
    } catch (_) {}
    await _load();
  }

  Future<void> _setAutoClean(bool value) async {
    setState(() => _autoClean = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoCleanKey, value);
    } catch (_) {}
    if (value) await _load();
  }

  /// التسجيلات اللي ينفع تتمسح تلقائيًا: آخر دخول من أكتر من 24 ساعة
  /// (الموقوفين مبنمسحهمش علشان الإيقاف ميتشالش بالغلط).
  List<MakhdomActivity> get _stale =>
      _items.where((m) => !m.blocked && m.lastLoginOlderThan(_staleAfter)).toList();

  Future<void> _cleanStaleNow() async {
    final stale = _stale;
    if (stale.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('مفيش تسجيلات قديمة (أكتر من 24 ساعة) للمسح')));
      return;
    }
    final ok = await AdminUi.confirm(
      context,
      title: 'مسح التسجيلات القديمة',
      message:
          'هيتم مسح ${stale.length} تسجيل لمخدومين مدخلوش من أكتر من 24 ساعة. '
          'ده بيمسح التسجيل من القائمة بس، وحساب المخدوم وبياناته وكروته مش هتتأثر، '
          'وهيظهر تاني أول ما يدخل.',
      action: 'مسح',
      color: AdminUi.orange,
    );
    if (!ok) return;
    try {
      await _repo.deleteMakhdomActivities(stale.map((m) => m.id));
      if (!mounted) return;
      final ids = stale.map((m) => m.id).toSet();
      setState(() => _items.removeWhere((m) => ids.contains(m.id)));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم مسح ${ids.length} تسجيل')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر المسح: $e')));
    }
  }

  Future<void> _removeRecord(MakhdomActivity m) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'مسح التسجيل',
      message: m.blocked
          ? 'ده مخدوم موقوف، ومسح تسجيله هيشيل الإيقاف ويرجّعله إمكانية الدخول. متأكد؟'
          : 'هيتم مسح تسجيل ${m.name} من القائمة بس. حسابه وبياناته وكروته مش هتتأثر، وهيظهر تاني أول ما يدخل.',
      action: 'مسح',
      color: AdminUi.orange,
    );
    if (!ok) return;
    try {
      await _repo.deleteMakhdomActivity(m.id);
      if (!mounted) return;
      setState(() => _items.removeWhere((x) => x.id == m.id));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم مسح تسجيل ${m.name}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر المسح: $e')));
    }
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
      var items = await _repo.fetchMakhdomActivity();
      try {
        _latestBuild = (await AppUpdate.load())?.latestBuild ?? 0;
      } catch (_) {}
      if (_autoClean) {
        // مسح تلقائي: اللي مدخلوش من أكتر من 24 ساعة (غير الموقوفين).
        final stale = items
            .where((m) => !m.blocked && m.lastLoginOlderThan(_staleAfter))
            .toList();
        if (stale.isNotEmpty) {
          try {
            await _repo.deleteMakhdomActivities(stale.map((m) => m.id));
            final gone = stale.map((m) => m.id).toSet();
            items = items.where((m) => !gone.contains(m.id)).toList();
          } catch (_) {}
        }
      }
      // الترتيب: الكنيسة ← الاجتماع ← الفصل ← الأحدث دخولًا.
      int byText(String a, String b) =>
          a.trim().toLowerCase().compareTo(b.trim().toLowerCase());
      items.sort((a, b) {
        final c = byText(a.churchName, b.churchName);
        if (c != 0) return c;
        final m = byText(a.meetingName, b.meetingName);
        if (m != 0) return m;
        final k = byText(a.classDisplay, b.classDisplay);
        if (k != 0) return k;
        final aa = a.lastLoginAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bb = b.lastLoginAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bb.compareTo(aa);
      });
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل المخدومين');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _count(String filter) => switch (filter) {
        'all' => _items.length,
        'active' => _items.where((m) => !m.blocked && m.isRecentlyActive).length,
        'inactive' =>
          _items.where((m) => !m.blocked && !m.isRecentlyActive).length,
        'updated' => _items.where(_isUpdated).length,
        'outdated' => _items.where((m) => !_isUpdated(m)).length,
        _ => _items.where((m) => m.blocked).length,
      };

  List<MakhdomActivity> get _visible {
    final q = _search.trim().toLowerCase();
    return _items.where((m) {
      final okFilter = switch (_filter) {
        'all' => true,
        'active' => !m.blocked && m.isRecentlyActive,
        'inactive' => !m.blocked && !m.isRecentlyActive,
        'updated' => _isUpdated(m),
        'outdated' => !_isUpdated(m),
        _ => m.blocked,
      };
      final okQuery = q.isEmpty ||
          m.name.toLowerCase().contains(q) ||
          m.code.toLowerCase().contains(q) ||
          m.churchName.toLowerCase().contains(q) ||
          m.meetingName.toLowerCase().contains(q) ||
          m.classDisplay.toLowerCase().contains(q);
      return okFilter && okQuery;
    }).toList();
  }

  Future<void> _setBlocked(MakhdomActivity m, bool blocked) async {
    final ok = await AdminUi.confirm(
      context,
      title: blocked ? 'إيقاف / رفض المخدوم' : 'السماح بالدخول',
      message: blocked
          ? '${m.name} مش هيقدر يدخل التطبيق لحد ما تسمحله تاني. بياناته وكروته مش هتتأثر.'
          : 'هيرجع ${m.name} يقدر يدخل التطبيق.',
      action: blocked ? 'إيقاف' : 'سماح',
      color: blocked ? AdminUi.orange : AdminUi.green,
    );
    if (!ok) return;
    try {
      await _repo.setMakhdomBlocked(m.id, blocked);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(blocked
              ? 'تم إيقاف ${m.name}'
              : 'تم السماح لـ ${m.name} بالدخول')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر تنفيذ العملية: $e')));
    }
  }

  Future<void> _delete(MakhdomActivity m) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'حذف المخدوم',
      message:
          'هيتم حذف ${m.name} نهائيًا من فصله (بكل كروته ونقاطه) وحساب الدخول بتاعه. لا يمكن التراجع.',
      action: 'حذف نهائيًا',
    );
    if (!ok) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(
      content: Text('جارٍ حذف ${m.name}...'),
      duration: const Duration(seconds: 20),
    ));
    try {
      final student = StudentModel(
        id: m.id,
        name: m.name,
        phone: '',
        classId: m.classId,
        details: '',
        attendance: {},
        code: m.code,
        points: 0,
        birthDate: DateTime.now(),
      );
      await _repo.deleteStudentCompletely(m.classId, student);
      await _repo.deleteMakhdomActivity(m.id);
      if (!mounted) return;
      setState(() => _items.removeWhere((x) => x.id == m.id));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('تم حذف ${m.name}')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('تعذر الحذف: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: AppColors.bg(AdminUi.background),
      appBar: AdminUi.appBar(context, 'المخدومين', actions: [
        AdminUi.tool(Icons.refresh_rounded, 'تحديث', _loading ? null : _load),
        PopupMenuButton<String>(
          tooltip: 'مسح التسجيلات',
          child: Material(
            color: AppColors.bg(Colors.white.withOpacity(.16)),
            borderRadius: BorderRadius.circular(20),
            child: AdminUi.toolLabel(Icons.cleaning_services_rounded,
                _autoClean ? 'مسح التسجيلات (تلقائي ✓)' : 'مسح التسجيلات'),
          ),
          onSelected: (value) {
            if (value == 'auto') _setAutoClean(!_autoClean);
            if (value == 'now') _cleanStaleNow();
          },
          itemBuilder: (_) => [
            CheckedPopupMenuItem(
              value: 'auto',
              checked: _autoClean,
              child: const Text('مسح تلقائي (أكتر من 24 ساعة)'),
            ),
            const PopupMenuItem(
              value: 'now',
              child: Text('مسح القديمة دلوقتي'),
            ),
          ],
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AdminUi.purple))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: TextStyle(color: AppColors.fg(Colors.black54))),
                    const SizedBox(height: 10),
                    ElevatedButton(
                        onPressed: _load, child: const Text('إعادة المحاولة')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 24.h),
                    children: [
                      AdminUi.headerCard(
                        icon: Icons.groups_rounded,
                        title: 'المخدومين اللي سجّلوا دخول',
                        metrics: [
                          (label: 'الكل', value: '${_count('all')}'),
                          (label: 'نشط', value: '${_count('active')}'),
                          (label: 'غير نشط', value: '${_count('inactive')}'),
                          (label: 'موقوف', value: '${_count('blocked')}'),
                          (label: 'محدّثين', value: '${_count('updated')}'),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      AdminUi.searchField(
                        controller: _searchController,
                        hint: 'ابحث بالاسم أو الكود أو الفصل أو الكنيسة',
                        onChanged: (v) => setState(() => _search = v),
                      ),
                      SizedBox(height: 10.h),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final f in const [
                            'all',
                            'active',
                            'inactive',
                            'blocked',
                            'updated',
                            'outdated',
                          ]) ...[
                            AdminUi.filterChip(
                              switch (f) {
                                'all' => 'الكل',
                                'active' => 'نشطين (آخر 7 أيام)',
                                'inactive' => 'غير نشطين',
                                'updated' => 'حدّثوا التطبيق',
                                'outdated' => 'محتاجين يحدّثوا (${_count('outdated')})',
                                _ => 'موقوفين',
                              },
                              _filter == f,
                              () => setState(() => _filter = f),
                            ),
                            SizedBox(width: 6.w),
                          ],
                        ]),
                      ),
                      SizedBox(height: 10.h),
                      if (visible.isEmpty)
                        AdminUi.emptyState(
                          Icons.person_search_rounded,
                          _items.isEmpty
                              ? 'لسه محدش من المخدومين سجّل دخول'
                              : 'لا يوجد مخدومين مطابقين',
                        )
                      else
                        ..._grouped(visible),
                    ],
                  ),
                ),
    );
  }

  /// المخدومين متقسمين: عنوان للكنيسة، وتحته عنوان للاجتماع، وتحته المخدومين.
  List<Widget> _grouped(List<MakhdomActivity> list) {
    String churchOf(MakhdomActivity m) =>
        m.churchName.trim().isEmpty ? 'بدون كنيسة' : m.churchName.trim();
    String meetingOf(MakhdomActivity m) =>
        m.meetingName.trim().isEmpty ? 'بدون اجتماع' : m.meetingName.trim();

    final widgets = <Widget>[];
    String? lastChurch;
    String? lastMeeting;
    for (final m in list) {
      final church = churchOf(m);
      final meeting = meetingOf(m);
      if (church != lastChurch) {
        final count = list.where((x) => churchOf(x) == church).length;
        widgets.add(Padding(
          padding: EdgeInsets.only(top: 8.h, bottom: 6.h),
          child: Row(children: [
            Icon(Icons.church_rounded, size: 18.sp, color: AppColors.fg(AdminUi.purple)),
            SizedBox(width: 6.w),
            Expanded(
              child: Text(church,
                  style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w900,
                      color: AppColors.fg(AdminUi.purple))),
            ),
            Text('$count',
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
          ]),
        ));
        lastChurch = church;
        lastMeeting = null;
      }
      if (meeting != lastMeeting) {
        final count = list
            .where((x) => churchOf(x) == church && meetingOf(x) == meeting)
            .length;
        widgets.add(Padding(
          padding: EdgeInsets.only(bottom: 6.h, right: 6.w),
          child: Row(children: [
            Icon(Icons.school_rounded, size: 15.sp, color: AppColors.fg(Colors.black45)),
            SizedBox(width: 5.w),
            Expanded(
              child: Text('اجتماع: $meeting',
                  style: TextStyle(
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.w800,
                      color: AppColors.fg(AdminUi.ink))),
            ),
            Text('$count',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
          ]),
        ));
        lastMeeting = meeting;
      }
      widgets.add(_card(m));
    }
    return widgets;
  }

  Widget _line(IconData icon, String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: 3.h),
      child: Row(children: [
        Icon(icon, size: 14.sp, color: AppColors.fg(Colors.black38)),
        SizedBox(width: 5.w),
        Text('$label: ',
            style: TextStyle(fontSize: 11.5.sp, color: AppColors.fg(Colors.black45))),
        Expanded(
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColors.fg(AdminUi.ink))),
        ),
      ]),
    );
  }

  Widget _card(MakhdomActivity m) {
    final statusColor = m.blocked
        ? AdminUi.red
        : (m.isRecentlyActive ? AdminUi.green : Colors.black45);
    final statusText =
        m.blocked ? 'موقوف' : (m.isRecentlyActive ? 'نشط' : 'غير نشط');
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      padding: EdgeInsets.fromLTRB(12.w, 12.h, 4.w, 12.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(
            color: AppColors.line(m.blocked
                ? AdminUi.red.withOpacity(.35)
                : const Color(0xFFECE8F4))),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 20.r,
          backgroundColor: AppColors.bg(statusColor.withOpacity(.12)),
          child: Text(m.name.trim().isEmpty ? '؟' : m.name.trim()[0],
              style: TextStyle(
                  color: AppColors.fg(statusColor),
                  fontWeight: FontWeight.bold,
                  fontSize: 15.sp)),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(AdminUi.ink))),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                    color: AppColors.bg(statusColor.withOpacity(.12)),
                    borderRadius: BorderRadius.circular(9.r)),
                child: Text(statusText,
                    style: TextStyle(
                        color: AppColors.fg(statusColor),
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w800)),
              ),
            ]),
            _line(Icons.key_rounded, 'الكود', m.code),
            _line(Icons.groups_rounded, 'الفصل', m.classDisplay),
            _line(Icons.school_rounded, 'الاجتماع', m.meetingName),
            _line(Icons.church_rounded, 'الكنيسة', m.churchName),
            SizedBox(height: 4.h),
            Text(
              '${m.activityLabel}${m.loginCount > 0 ? '  •  ${m.loginCount} مرة دخول' : ''}',
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                color: AppColors.fg(m.isRecentlyActive ? AdminUi.green : Colors.black45),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: 5.h),
              child: AppVersionChip(
                appBuild: m.appBuild,
                version: m.appVersion,
                latestBuild: _latestBuild,
              ),
            ),
          ]),
        ),
        PopupMenuButton<String>(
          tooltip: 'خيارات',
          icon: Icon(Icons.more_vert_rounded, color: AppColors.fg(Colors.black45)),
          onSelected: (value) {
            switch (value) {
              case 'block':
                _setBlocked(m, true);
              case 'allow':
                _setBlocked(m, false);
              case 'remove':
                _removeRecord(m);
              case 'delete':
                _delete(m);
            }
          },
          itemBuilder: (_) => [
            if (m.blocked)
              PopupMenuItem(
                value: 'allow',
                child: ListTile(
                    leading: Icon(Icons.check_circle_outline_rounded,
                        color: AppColors.fg(AdminUi.green)),
                    title: Text('سماح بالدخول'),
                    contentPadding: EdgeInsets.zero),
              )
            else
              PopupMenuItem(
                value: 'block',
                child: ListTile(
                    leading: Icon(Icons.block_rounded, color: AppColors.fg(AdminUi.orange)),
                    title: Text('إيقاف / رفض'),
                    contentPadding: EdgeInsets.zero),
              ),
            PopupMenuItem(
              value: 'remove',
              child: ListTile(
                  leading: Icon(Icons.playlist_remove_rounded,
                      color: AppColors.fg(AdminUi.orange)),
                  title: Text('مسح التسجيل'),
                  contentPadding: EdgeInsets.zero),
            ),
            PopupMenuItem(
              value: 'delete',
              child: ListTile(
                  leading: Icon(Icons.delete_outline_rounded, color: AppColors.fg(AdminUi.red)),
                  title: Text('حذف المخدوم نهائيًا'),
                  contentPadding: EdgeInsets.zero),
            ),
          ],
        ),
      ]),
    );
  }
}
