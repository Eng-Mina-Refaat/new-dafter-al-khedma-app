import 'package:absence_management/data/models/makhdom_activity_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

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
  String _filter = 'all'; // all | active | inactive | blocked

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
      final items = await _repo.fetchMakhdomActivity();
      items.sort((a, b) {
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
        _ => _items.where((m) => m.blocked).length,
      };

  List<MakhdomActivity> get _visible {
    final q = _search.trim().toLowerCase();
    return _items.where((m) {
      final okFilter = switch (_filter) {
        'all' => true,
        'active' => !m.blocked && m.isRecentlyActive,
        'inactive' => !m.blocked && !m.isRecentlyActive,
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
      backgroundColor: AdminUi.background,
      appBar: AdminUi.appBar(context, 'المخدومين', actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AdminUi.purple))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: const TextStyle(color: Colors.black54)),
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
                            'blocked'
                          ]) ...[
                            AdminUi.filterChip(
                              switch (f) {
                                'all' => 'الكل',
                                'active' => 'نشطين (آخر 7 أيام)',
                                'inactive' => 'غير نشطين',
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
                        ...visible.map(_card),
                    ],
                  ),
                ),
    );
  }

  Widget _line(IconData icon, String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: 3.h),
      child: Row(children: [
        Icon(icon, size: 14.sp, color: Colors.black38),
        SizedBox(width: 5.w),
        Text('$label: ',
            style: TextStyle(fontSize: 11.5.sp, color: Colors.black45)),
        Expanded(
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w700,
                  color: AdminUi.ink)),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(
            color: m.blocked
                ? AdminUi.red.withOpacity(.35)
                : const Color(0xFFECE8F4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 20.r,
          backgroundColor: statusColor.withOpacity(.12),
          child: Text(m.name.trim().isEmpty ? '؟' : m.name.trim()[0],
              style: TextStyle(
                  color: statusColor,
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
                        color: AdminUi.ink)),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                    color: statusColor.withOpacity(.12),
                    borderRadius: BorderRadius.circular(9.r)),
                child: Text(statusText,
                    style: TextStyle(
                        color: statusColor,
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
                color: m.isRecentlyActive ? AdminUi.green : Colors.black45,
              ),
            ),
          ]),
        ),
        PopupMenuButton<String>(
          tooltip: 'خيارات',
          icon: const Icon(Icons.more_vert_rounded, color: Colors.black45),
          onSelected: (value) {
            switch (value) {
              case 'block':
                _setBlocked(m, true);
              case 'allow':
                _setBlocked(m, false);
              case 'delete':
                _delete(m);
            }
          },
          itemBuilder: (_) => [
            if (m.blocked)
              const PopupMenuItem(
                value: 'allow',
                child: ListTile(
                    leading: Icon(Icons.check_circle_outline_rounded,
                        color: AdminUi.green),
                    title: Text('سماح بالدخول'),
                    contentPadding: EdgeInsets.zero),
              )
            else
              const PopupMenuItem(
                value: 'block',
                child: ListTile(
                    leading: Icon(Icons.block_rounded, color: AdminUi.orange),
                    title: Text('إيقاف / رفض'),
                    contentPadding: EdgeInsets.zero),
              ),
            const PopupMenuItem(
              value: 'delete',
              child: ListTile(
                  leading: Icon(Icons.delete_outline_rounded, color: AdminUi.red),
                  title: Text('حذف'),
                  contentPadding: EdgeInsets.zero),
            ),
          ],
        ),
      ]),
    );
  }
}
