import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/presentation/screens/access/access_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// طلبات الانضمام بالكود: أمين الاجتماع بيشوف طلبات اجتماعه،
/// والأدمن بيشوف كل الطلبات.
class AccessRequestsPage extends StatefulWidget {
  /// null = كل الطلبات (للأدمن).
  final List<String>? adminCodes;
  final bool isAdmin;

  const AccessRequestsPage({super.key, this.adminCodes, required this.isAdmin});

  @override
  State<AccessRequestsPage> createState() => _AccessRequestsPageState();
}

class _AccessRequestsPageState extends State<AccessRequestsPage> {
  final AccessRepository _repo = AccessRepository();
  late final Stream<List<AccessRequest>> _stream =
      _repo.watchPendingRequests(adminCodes: widget.adminCodes);
  final Set<String> _busy = {};

  Future<void> _decide(AccessRequest r, bool approve) async {
    if (!approve) {
      final ok = await AccessUi.confirm(
        context,
        title: 'رفض الطلب',
        message: 'ترفض طلب ${r.servantName} على ${r.targetLabel}؟',
        ok: 'رفض',
        color: AccessUi.red,
      );
      if (!ok) return;
    }
    setState(() => _busy.add(r.id));
    try {
      if (approve) {
        await _repo.approveRequest(r);
      } else {
        await _repo.rejectRequest(r);
      }
      if (mounted) {
        AccessUi.snack(context, approve ? 'تمام، ${r.servantName} اتضاف ✅' : 'اترفض الطلب');
      }
    } catch (e) {
      if (mounted) AccessUi.snack(context, 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  String? _blockReason(AccessRequest r) {
    if (widget.isAdmin) return null;
    if (r.isMeeting) return 'طلب أمانة الاجتماع بيوافق عليه الأدمن بس.';
    if (r.isOtherChurch) return 'الخادم ده تبع كنيسة تانية — الموافقة عن طريق الأدمن.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(AccessUi.background),
      appBar: AppBar(
        backgroundColor: AppColors.bg(AccessUi.purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('طلبات الانضمام',
            style: TextStyle(fontSize: 19.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
      ),
      body: StreamBuilder<List<AccessRequest>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('تعذر تحميل الطلبات: ${snap.error}'));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.inbox_rounded, size: 46.sp, color: AppColors.fg(AccessUi.purple.withOpacity(.5))),
                SizedBox(height: 10.h),
                Text('مفيش طلبات مستنية', style: TextStyle(color: AppColors.fg(Colors.black54))),
              ]),
            );
          }
          return ListView(
            padding: EdgeInsets.all(14.r),
            children: [
              for (final r in list) _requestCard(r),
            ],
          );
        },
      ),
    );
  }

  Widget _requestCard(AccessRequest r) {
    final busy = _busy.contains(r.id);
    final block = _blockReason(r);
    return AccessUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(r.isMeeting ? Icons.account_tree_rounded : Icons.person_add_alt_1_rounded,
              color: AppColors.fg(AccessUi.purple)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(r.servantName.isEmpty ? 'خادم' : r.servantName,
                style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(AccessUi.ink))),
          ),
          if (r.createdAt != null)
            Text('${r.createdAt!.day}/${r.createdAt!.month}',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
        ]),
        if (r.servantPhone.isNotEmpty) ...[
          SizedBox(height: 4.h),
          Text('📞 ${r.servantPhone}', style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
        ],
        SizedBox(height: 6.h),
        Text(r.isMeeting ? 'عايز يبقى: ${r.targetLabel}' : 'عايز ينضم لفصل: ${r.targetLabel}',
            style: TextStyle(fontSize: 13.sp, height: 1.5, color: AppColors.fg(AccessUi.ink))),
        if (block != null) ...[
          SizedBox(height: 8.h),
          Text(block, style: TextStyle(fontSize: 12.sp, color: AppColors.fg(AccessUi.orange))),
        ] else ...[
          SizedBox(height: 10.h),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.bg(AccessUi.green)),
                onPressed: busy ? null : () => _decide(r, true),
                icon: const Icon(Icons.check_rounded),
                label: const Text('قبول'),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.fg(AccessUi.red)),
                onPressed: busy ? null : () => _decide(r, false),
                icon: const Icon(Icons.close_rounded),
                label: const Text('رفض'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
