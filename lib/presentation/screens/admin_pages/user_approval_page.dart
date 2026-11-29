import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/user_model.dart';
import 'package:absence_management/data/repo/user_repo.dart';
import 'package:absence_management/presentation/screens/admin_pages/admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

/// مراجعة طلبات التسجيل الجديدة (قبول / رفض).
/// الصفحة بتشتغل على قائمة خاصة بيها علشان ماتتلخبطش مع صفحة المستخدمين.
class UserApprovalScreen extends StatefulWidget {
  const UserApprovalScreen({super.key});

  @override
  State<UserApprovalScreen> createState() => _UserApprovalScreenState();
}

class _UserApprovalScreenState extends State<UserApprovalScreen> {
  final UserRepo _repo = UserRepo();
  List<UserModel> _users = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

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
      final users = await _repo.fetchPendingUsers();
      users.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _users = users);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل الطلبات');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(UserModel user, String status) async {
    if (status == 'rejected') {
      final ok = await AdminUi.confirm(
        context,
        title: 'رفض الطلب',
        message: 'هل تريد رفض طلب ${user.name}؟',
        action: 'رفض',
      );
      if (!ok) return;
    }
    setState(() => _busy.add(user.id));
    try {
      await _repo.updateUserStatus(user.id, status);
      if (!mounted) return;
      setState(() => _users.removeWhere((u) => u.id == user.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status == 'approved'
            ? 'تم قبول ${user.name}'
            : 'تم رفض ${user.name}'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث الحالة: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(AdminUi.background),
      appBar: AdminUi.appBar(context, 'طلبات التسجيل', actions: [
        AdminUi.tool(Icons.refresh_rounded, 'تحديث الطلبات', _loading ? null : _load),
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
                        icon: Icons.how_to_reg_rounded,
                        title: 'طلبات في انتظار الموافقة',
                        metrics: [(label: 'طلب جديد', value: '${_users.length}')],
                      ),
                      SizedBox(height: 14.h),
                      if (_users.isEmpty)
                        Padding(
                          padding: EdgeInsets.only(top: 30.h),
                          child: AdminUi.emptyState(Icons.inbox_rounded, 'مفيش طلبات جديدة دلوقتي'),
                        )
                      else
                        ..._users.map(_userCard),
                    ],
                  ),
                ),
    );
  }

  Widget _userCard(UserModel user) {
    final busy = _busy.contains(user.id);
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 21.r,
            backgroundColor: AppColors.bg(const Color(0xFFEDE7FA)),
            child: Text(user.name.trim().isEmpty ? '؟' : user.name.trim()[0],
                style: TextStyle(color: AppColors.fg(const Color(0xFF6040AD)), fontWeight: FontWeight.bold, fontSize: 16.sp)),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.name,
                  style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AdminUi.ink))),
              Text('طلب بتاريخ ${AdminUi.formatDate(user.createdAt)}',
                  style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
            ]),
          ),
        ]),
        SizedBox(height: 10.h),
        _detail(Icons.email_outlined, user.email),
        if (user.phone.isNotEmpty)
          InkWell(
            onTap: () => launchUrl(Uri(scheme: 'tel', path: user.phone)),
            child: _detail(Icons.phone_outlined, user.phone),
          ),
        SizedBox(height: 10.h),
        if (busy)
          const Center(child: Padding(padding: EdgeInsets.all(6), child: CircularProgressIndicator()))
        else
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.bg(AdminUi.green),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                ),
                onPressed: () => _setStatus(user, 'approved'),
                icon: const Icon(Icons.check_rounded),
                label: const Text('قبول'),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.fg(AdminUi.red),
                  side: BorderSide(color: AppColors.line(AdminUi.red)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                ),
                onPressed: () => _setStatus(user, 'rejected'),
                icon: const Icon(Icons.close_rounded),
                label: const Text('رفض'),
              ),
            ),
          ]),
      ]),
    );
  }

  Widget _detail(IconData icon, String value) => Padding(
        padding: EdgeInsets.symmetric(vertical: 3.h),
        child: Row(children: [
          Icon(icon, size: 17.sp, color: AppColors.fg(AdminUi.purple)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.sp, color: AppColors.fg(Colors.black87))),
          ),
        ]),
      );
}
