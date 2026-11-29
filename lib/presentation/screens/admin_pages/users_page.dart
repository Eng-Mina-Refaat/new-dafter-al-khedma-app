import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/app_update.dart';
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/user_model.dart';
import 'package:absence_management/data/repo/user_repo.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

/// كل المستخدمين (الخدام): بحث، فلترة بالحالة، تغيير الحالة، وحذف.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final UserRepo _repo = UserRepo();
  final TextEditingController _searchController = TextEditingController();
  List<UserModel> _users = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _filter = 'all'; // all | approved | pending | rejected | updated | outdated

  /// رقم أحدث نسخة (من «إصدار التطبيق») علشان نعرف مين حدّث.
  int _latestBuild = 0;

  bool _isUpdated(UserModel u) =>
      _latestBuild > 0 ? u.appBuild >= _latestBuild : u.appBuild > 0;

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
      final users = await _repo.fetchUsers();
      try {
        _latestBuild = (await AppUpdate.load())?.latestBuild ?? 0;
      } catch (_) {}
      users.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _users = users);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل المستخدمين');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<UserModel> get _visible {
    final query = _search.trim().toLowerCase();
    final list = _users.where((u) {
      final matchesFilter = switch (_filter) {
        'all' => true,
        'active' => u.isRecentlyActive,
        'inactive' => !u.isRecentlyActive,
        'pending' => u.status != 'approved' && u.status != 'rejected',
        'updated' => u.status == 'approved' && _isUpdated(u),
        'outdated' => u.status == 'approved' && !_isUpdated(u),
        _ => u.status == _filter,
      };
      final matchesQuery = query.isEmpty ||
          u.name.toLowerCase().contains(query) ||
          u.email.toLowerCase().contains(query) ||
          u.phone.contains(query);
      return matchesFilter && matchesQuery;
    }).toList();
    if (_filter == 'active' || _filter == 'inactive') {
      list.sort((a, b) {
        final aa = a.lastActiveAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bb = b.lastActiveAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bb.compareTo(aa);
      });
    }
    return list;
  }

  int _count(String status) => switch (status) {
        'all' => _users.length,
        'active' => _users.where((u) => u.isRecentlyActive).length,
        'inactive' => _users.where((u) => !u.isRecentlyActive).length,
        'pending' => _users
            .where((u) => u.status != 'approved' && u.status != 'rejected')
            .length,
        'updated' =>
          _users.where((u) => u.status == 'approved' && _isUpdated(u)).length,
        'outdated' =>
          _users.where((u) => u.status == 'approved' && !_isUpdated(u)).length,
        _ => _users.where((u) => u.status == status).length,
      };

  Future<void> _changeStatus(UserModel user, String status) async {
    try {
      await _repo.updateUserStatus(user.id, status);
      if (!mounted) return;
      setState(() {
        final i = _users.indexWhere((u) => u.id == user.id);
        if (i != -1) _users[i] = user.copyWith(status: status);
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تم تغيير حالة ${user.name} إلى ${AdminUi.statusLabel(status)}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر تغيير الحالة: $e')));
    }
  }

  Future<void> _delete(UserModel user) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'حذف المستخدم',
      message: 'هل أنت متأكد من حذف ${user.name}؟ مش هيقدر يدخل التطبيق تاني.',
      action: 'حذف',
    );
    if (!ok) return;
    try {
      await _repo.deleteUser(user.id);
      if (!mounted) return;
      setState(() => _users.removeWhere((u) => u.id == user.id));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم حذف ${user.name}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر حذف المستخدم: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: AppColors.bg(AdminUi.background),
      appBar: AdminUi.appBar(context, 'المستخدمين', actions: [
        AdminUi.tool(Icons.refresh_rounded, 'تحديث القائمة', _loading ? null : _load),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AdminUi.purple))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: TextStyle(color: AppColors.fg(Colors.black54))),
                    const SizedBox(height: 10),
                    ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 24.h),
                    children: [
                      AdminUi.headerCard(
                        icon: Icons.people_alt_rounded,
                        title: 'حسابات الخدام',
                        metrics: [
                          (label: 'الكل', value: '${_count('all')}'),
                          (label: 'نشط', value: '${_count('active')}'),
                          (label: 'غير نشط', value: '${_count('inactive')}'),
                          (label: 'انتظار', value: '${_count('pending')}'),
                          (label: 'محدّثين', value: '${_count('updated')}'),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      AdminUi.searchField(
                        controller: _searchController,
                        hint: 'ابحث بالاسم أو البريد أو الهاتف',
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
                            'approved',
                            'pending',
                            'rejected',
                            'updated',
                            'outdated',
                          ]) ...[
                            AdminUi.filterChip(
                              switch (f) {
                                'all' => 'الكل',
                                'active' => 'نشطين',
                                'inactive' => 'غير نشطين',
                                'updated' => 'حدّثوا التطبيق',
                                'outdated' => 'محتاجين يحدّثوا (${_count('outdated')})',
                                _ => AdminUi.statusLabel(f),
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
                        AdminUi.emptyState(Icons.person_search_rounded, 'لا يوجد مستخدمين مطابقين')
                      else
                        ...visible.map(_userCard),
                    ],
                  ),
                ),
    );
  }

  Widget _userCard(UserModel user) {
    final color = AdminUi.statusColor(user.status);
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      padding: EdgeInsets.fromLTRB(12.w, 12.h, 4.w, 12.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 20.r,
          backgroundColor: AppColors.bg(color.withOpacity(.12)),
          child: Text(user.name.trim().isEmpty ? '؟' : user.name.trim()[0],
              style: TextStyle(color: AppColors.fg(color), fontWeight: FontWeight.bold, fontSize: 15.sp)),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AdminUi.ink))),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(color: AppColors.bg(color.withOpacity(.12)), borderRadius: BorderRadius.circular(9.r)),
                child: Text(AdminUi.statusLabel(user.status),
                    style: TextStyle(color: AppColors.fg(color), fontSize: 10.5.sp, fontWeight: FontWeight.w800)),
              ),
            ]),
            SizedBox(height: 4.h),
            Text(user.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
            if (user.phone.isNotEmpty)
              Text(user.phone, style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
            Text('انضم ${AdminUi.formatDate(user.createdAt)}',
                style: TextStyle(fontSize: 10.5.sp, color: AppColors.fg(Colors.black38))),
            Text(
              user.activityLabel,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                color: AppColors.fg(user.isRecentlyActive
                    ? const Color(0xFF2E7D32)
                    : Colors.black45),
              ),
            ),
            if (user.status == 'approved')
              Padding(
                padding: EdgeInsets.only(top: 5.h),
                child: AppVersionChip(
                  appBuild: user.appBuild,
                  version: user.appVersion,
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
              case 'call':
                launchUrl(Uri(scheme: 'tel', path: user.phone));
              case 'delete':
                _delete(user);
              default:
                _changeStatus(user, value);
            }
          },
          itemBuilder: (_) => [
            if (user.status != 'approved')
              PopupMenuItem(
                value: 'approved',
                child: ListTile(
                    leading: Icon(Icons.check_circle_outline_rounded, color: AppColors.fg(AdminUi.green)),
                    title: Text('قبول'),
                    contentPadding: EdgeInsets.zero),
              ),
            if (user.status != 'rejected')
              PopupMenuItem(
                value: 'rejected',
                child: ListTile(
                    leading: Icon(Icons.block_rounded, color: AppColors.fg(AdminUi.orange)),
                    title: Text('إيقاف / رفض'),
                    contentPadding: EdgeInsets.zero),
              ),
            if (user.phone.isNotEmpty)
              const PopupMenuItem(
                value: 'call',
                child: ListTile(
                    leading: Icon(Icons.call_rounded),
                    title: Text('اتصال'),
                    contentPadding: EdgeInsets.zero),
              ),
            PopupMenuItem(
              value: 'delete',
              child: ListTile(
                  leading: Icon(Icons.delete_outline_rounded, color: AppColors.fg(AdminUi.red)),
                  title: Text('حذف'),
                  contentPadding: EdgeInsets.zero),
            ),
          ],
        ),
      ]),
    );
  }
}
