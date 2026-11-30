import 'dart:async';

import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/app_version_reporter.dart';
import 'package:absence_management/core/appearance.dart';
import 'package:absence_management/core/push_service.dart';
import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:absence_management/presentation/reusable_widget/notification_bell.dart';
import 'package:absence_management/presentation/screens/page1/login_page.dart';
import 'package:absence_management/presentation/screens/page2/preregistered_page.dart';
import 'package:absence_management/presentation/screens/page3/class_page.dart';
import 'package:absence_management/presentation/screens/page5/spacific_classes_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// الشاشة الرئيسية للخادم بعد تسجيل الدخول: «فصولي» و«اجتماعاتي».
///
/// الخادم بيشوف الفصول اللي ليه صلاحية عليها بس (أمين الاجتماع أو الأدمن
/// بيدّوه الصلاحية، أو بيطلبها بكود الفصل وأمين الاجتماع يوافق).
/// [autoOpen]: لو ليه فصل واحد بس، يفتحه علطول (أول ما التطبيق يفتح).
class SplashPage extends StatefulWidget {
  final bool autoOpen;
  const SplashPage({super.key, this.autoOpen = true});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _green = Color(0xFF82AD2E);

  final AccessRepository _access = AccessRepository();
  late final Stream<List<ClassGrant>> _classes = _access.watchMyClassGrants();
  late final Stream<List<MeetingGrant>> _meetings = _access.watchMyMeetingGrants();
  late final Stream<List<AccessRequest>> _requests = _access.watchMyRequests();
  StreamSubscription<List<ClassGrant>>? _pushSub;

  bool _opening = true;
  SavedAccess? _saved;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    context.read<UserCubit>().monitorUserStatus();
    // الأدمن يعرف الخادم ده على أنهي نسخة من التطبيق
    AppVersionReporter.report();
    _start();
  }

  Future<void> _start() async {
    // الكود المحفوظ من النسخة القديمة -> طلب صلاحية تلقائي (مرة واحدة)
    unawaited(_access.submitLegacyClaimIfNeeded());
    _saved = await SavedAccess.load();
    _syncPush();
    if (!widget.autoOpen) {
      _stopOpening();
      return;
    }
    try {
      final results = await Future.wait([
        _access.myClassGrants(),
        _access.myMeetingGrants(),
      ]).timeout(const Duration(seconds: 6));
      final classes = results[0] as List<ClassGrant>;
      final meetings = results[1] as List<MeetingGrant>;
      if (!mounted) return;
      if (meetings.isEmpty && classes.length == 1) {
        _replaceWith(ClassPage(classId: classes.first.classId));
        return;
      }
      if (meetings.isEmpty && classes.isEmpty && _saved != null) {
        // فترة النقل: الصلاحية لسه ماتسجلتش -> نفتح بالكود القديم زي الأول
        if (await _openSaved(silent: true)) return;
      }
    } catch (_) {
      // مفيش نت: نعرض الشاشة والبيانات هتيجي لما النت يرجع
    }
    _stopOpening();
  }

  void _stopOpening() {
    if (mounted) setState(() => _opening = false);
  }

  void _replaceWith(Widget page) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => page));
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  /// كل فصول الخادم بتستقبل إشعارات على الموبايل (مش آخر فصل فتحه بس).
  void _syncPush() {
    final uid = _uid;
    if (uid == null) return;
    _pushSub?.cancel();
    _pushSub = _access.watchMyClassGrants().listen((grants) {
      PushService.instance.setAudiences('my_classes', [
        NotificationAudience.servant(uid),
        for (final g in grants) NotificationAudience.classServants(g.classId),
      ]);
    }, onError: (_) {});
  }

  /// فتح الفصل/الاجتماع بالكود المحفوظ من النسخة القديمة.
  Future<bool> _openSaved({bool silent = false}) async {
    final saved = _saved;
    if (saved == null) return false;
    try {
      final repo = ClassRepository();
      Widget? target;
      if (saved.type == SavedAccessType.adminCode) {
        final classes = await repo.fetchClassesByAdminCode(saved.code);
        if (classes.isNotEmpty) target = SpacificClassesPage(adminCode: saved.code);
      } else {
        final classId = await repo.getClassIdByCode(saved.code);
        if (classId != null) target = ClassPage(classId: classId);
      }
      if (!mounted) return false;
      if (target == null) {
        if (!silent) _snack('الكود القديم مابقاش شغال. استنى موافقة أمين الاجتماع.');
        return false;
      }
      if (silent) {
        _replaceWith(target);
      } else {
        _open(target);
      }
      return true;
    } catch (_) {
      if (!silent && mounted) {
        _snack('مش قادر يفتح بالكود القديم. استنى موافقة أمين الاجتماع على طلبك.');
      }
      return false;
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: AppColors.grad(const [Color(0xFFB892FF), Color(0xFFA97FFB), Color(0xFF7552C8)]),
          ),
        ),
        child: BlocListener<UserCubit, UserState>(
          listener: (context, state) {
            if (state is UserLoggedOut) {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
            }
          },
          child: _opening
              ? const Center(child: CircularProgressIndicator(color: Colors.white))
              : SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                        child: Row(
                          children: [
                            const AppearanceButton(),
                            if (uid != null)
                              NotificationBell(
                                audiences: [NotificationAudience.servant(uid)],
                                pushGroup: 'account',
                                color: Colors.white,
                              ),
                            const Spacer(),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                backgroundColor: AppColors.bg(Colors.white.withOpacity(.16)),
                                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                              ),
                              onPressed: () => context.read<UserCubit>().logoutUser(),
                              icon: Icon(Icons.logout_rounded, color: AppColors.fg(Colors.white)),
                              label: Text('تسجيل الخروج',
                                  style: TextStyle(color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                      Expanded(child: _body()),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _body() {
    return StreamBuilder<List<MeetingGrant>>(
      stream: _meetings,
      builder: (context, meetingSnap) {
        return StreamBuilder<List<ClassGrant>>(
          stream: _classes,
          builder: (context, classSnap) {
            final meetings = meetingSnap.data ?? const <MeetingGrant>[];
            final classes = classSnap.data ?? const <ClassGrant>[];
            final loading = !meetingSnap.hasData && !classSnap.hasData &&
                !meetingSnap.hasError && !classSnap.hasError;
            final nothing = meetings.isEmpty && classes.isEmpty;
            // Column مش ListView: علشان «طلباتي» (بيانات لحظية) ماتتشالش وانت بتعمل scroll
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(18.w, 8.h, 18.w, 28.h),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('دفتر الخدمة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 28.sp, color: AppColors.fg(Colors.white), fontWeight: FontWeight.w800)),
                SizedBox(height: 4.h),
                Text(
                  nothing ? 'أهلًا بيك 👋' : 'اختار الفصل اللي عايز تفتحه',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.sp, color: AppColors.fg(Colors.white.withOpacity(.9)), fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 18.h),
                if (loading)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 30.h),
                    child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                  ),
                if (meetings.isNotEmpty) ...[
                  _sectionTitle('اجتماعاتي', Icons.account_tree_rounded),
                  for (final m in meetings)
                    _tile(
                      title: 'اجتماع ${m.meetingName}',
                      subtitle: m.churchName.isEmpty ? 'أمين الاجتماع' : '${m.churchName} • أمين الاجتماع',
                      icon: Icons.account_tree_rounded,
                      color: _purple,
                      onTap: () => _open(SpacificClassesPage(adminCode: m.adminCode)),
                    ),
                  SizedBox(height: 10.h),
                ],
                if (classes.isNotEmpty) ...[
                  _sectionTitle('فصولي', Icons.meeting_room_rounded),
                  for (final g in classes)
                    _tile(
                      title: g.title,
                      subtitle: g.place.isEmpty ? 'خادم الفصل' : g.place,
                      icon: Icons.meeting_room_rounded,
                      color: _green,
                      onTap: () => _open(ClassPage(classId: g.classId)),
                    ),
                  SizedBox(height: 10.h),
                ],
                if (!loading && nothing) _emptyCard(),
                _requestsSection(),
                SizedBox(height: 10.h),
                _joinButton(),
              ]),
            );
          },
        );
      },
    );
  }

  Widget _sectionTitle(String text, IconData icon) => Padding(
        padding: EdgeInsets.only(bottom: 8.h, top: 4.h),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(Colors.white), size: 18.sp),
          SizedBox(width: 6.w),
          Text(text,
              style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 15.sp, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _tile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: Material(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
            child: Row(children: [
              Container(
                width: 44.r,
                height: 44.r,
                decoration: BoxDecoration(
                    color: AppColors.bg(color.withOpacity(.12)), borderRadius: BorderRadius.circular(13.r)),
                child: Icon(icon, color: AppColors.fg(color), size: 23.sp),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: AppColors.fg(const Color(0xFF302942)), fontSize: 15.sp, fontWeight: FontWeight.w800)),
                  SizedBox(height: 3.h),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 11.sp)),
                ]),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: AppColors.fg(color), size: 16.sp),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _emptyCard() {
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white.withOpacity(.95)),
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.info_outline_rounded, color: AppColors.fg(_purple)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text('لسه مالكش فصول',
                style: TextStyle(
                    fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(const Color(0xFF302942)))),
          ),
        ]),
        SizedBox(height: 8.h),
        Text(
          'اكتب كود فصلك من الزرار اللي تحت، وأمين الاجتماع هيوافق على طلبك. '
          'أو استنى أمين الاجتماع أو الأدمن يضيفك بنفسه — أول ما يحصل الفصل هيظهر هنا لوحده.',
          style: TextStyle(fontSize: 12.sp, height: 1.6, color: AppColors.fg(Colors.black54)),
        ),
        if (_saved != null) ...[
          SizedBox(height: 10.h),
          OutlinedButton.icon(
            onPressed: () => _openSaved(),
            icon: const Icon(Icons.history_rounded),
            label: const Text('افتح آخر فصل كنت فيه (بالكود القديم)'),
          ),
        ],
      ]),
    );
  }

  Widget _requestsSection() {
    return StreamBuilder<List<AccessRequest>>(
      stream: _requests,
      builder: (context, snap) {
        final list = (snap.data ?? const <AccessRequest>[])
            .where((r) => r.status != AccessRequestStatus.approved && !r.legacy)
            .toList();
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle('طلباتي', Icons.hourglass_top_rounded),
          for (final r in list)
            Container(
              margin: EdgeInsets.only(bottom: 8.h),
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: AppColors.bg(Colors.white.withOpacity(.92)),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Row(children: [
                Icon(_requestIcon(r.status), color: AppColors.fg(_requestColor(r.status)), size: 20.sp),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      r.status == AccessRequestStatus.invalid || r.status == AccessRequestStatus.checking
                          ? 'كود ${r.code}'
                          : r.targetLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.fg(const Color(0xFF302942))),
                    ),
                    Text(r.statusLabel,
                        style: TextStyle(fontSize: 11.sp, color: AppColors.fg(_requestColor(r.status)))),
                  ]),
                ),
                if (r.status != AccessRequestStatus.pending && r.status != AccessRequestStatus.checking)
                  IconButton(
                    tooltip: 'شيل',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _access.dismissMyRequest(r),
                    icon: Icon(Icons.close_rounded, color: AppColors.fg(Colors.black45), size: 18.sp),
                  ),
              ]),
            ),
        ]);
      },
    );
  }

  static IconData _requestIcon(String status) => switch (status) {
        AccessRequestStatus.pending || AccessRequestStatus.checking => Icons.hourglass_top_rounded,
        AccessRequestStatus.rejected || AccessRequestStatus.invalid => Icons.cancel_rounded,
        _ => Icons.check_circle_rounded,
      };

  static Color _requestColor(String status) => switch (status) {
        AccessRequestStatus.pending || AccessRequestStatus.checking => const Color(0xFFD08A1E),
        AccessRequestStatus.rejected || AccessRequestStatus.invalid => const Color(0xFFC94B55),
        _ => const Color(0xFF548B2A),
      };

  Widget _joinButton() {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.bg(_green),
          foregroundColor: AppColors.fg(Colors.white),
          padding: EdgeInsets.symmetric(vertical: 14.h),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        ),
        onPressed: () => _open(const PreregisteredPage()),
        icon: const Icon(Icons.vpn_key_rounded),
        label: Text('انضم لفصل بالكود', style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800)),
      ),
    );
  }
}
