import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/current_servant.dart';
import 'package:absence_management/core/push_service.dart';
import 'package:absence_management/data/models/app_notification_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// جرس الإشعارات مع عداد غير المقروء. بيفتح صفحة الإشعارات.
///
/// [audiences]: الجماهير اللي المستخدم يشوف إشعاراتها.
/// [extra]: إشعارات محسوبة محليًا (زي تذكير الغياب) بتتدمج مع المخزّنة.
class NotificationBell extends StatefulWidget {
  final List<String> audiences;
  final List<AppNotification> extra;
  final Color color;

  /// اسم مجموعة اشتراكات الموبايل (Topics). لو فاضي بيتحدد من الجمهور.
  final String? pushGroup;

  const NotificationBell({
    super.key,
    required this.audiences,
    this.extra = const [],
    this.color = const Color(0xFF302942),
    this.pushGroup,
  });

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final NotificationRepository _repo = NotificationRepository();
  Set<String> _read = {};
  Set<String> _hidden = {};
  late Stream<List<AppNotification>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _repo.watch(widget.audiences);
    _loadLocal();
    _syncPush();
  }

  /// نفس جماهير الجرس بتتسجّل كـ Topics علشان الإشعارات توصل
  /// على الموبايل حتى والتطبيق مقفول.
  void _syncPush() {
    final audiences = widget.audiences;
    final String group;
    if (widget.pushGroup != null) {
      group = widget.pushGroup!;
    } else if (audiences.contains(NotificationAudience.admins)) {
      group = 'admin';
    } else if (audiences.any((a) => a.startsWith('class:'))) {
      group = 'class';
    } else {
      group = 'makhdom';
    }
    PushService.instance.setAudiences(group, audiences);
  }

  @override
  void didUpdateWidget(covariant NotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audiences.join('|') != widget.audiences.join('|')) {
      _stream = _repo.watch(widget.audiences);
      _syncPush();
    }
  }

  Future<void> _loadLocal() async {
    final read = await _repo.readIds();
    final hidden = await _repo.hiddenIds();
    if (mounted) {
      setState(() {
        _read = read;
        _hidden = hidden;
      });
    }
  }

  List<AppNotification> _merge(List<AppNotification> stored) {
    final all = <AppNotification>[...widget.extra, ...stored]
        .where((n) => !_hidden.contains(NotificationRepository.keyOf(n)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  Future<void> _open(List<AppNotification> items) async {
    // جمهور خاص بالمستخدم ده بس (لإشعار التجربة)
    String? personal;
    for (final a in widget.audiences) {
      if (a.startsWith('student:') || a.startsWith('servant:')) personal = a;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NotificationsPage(items: items, testAudience: personal),
    ));
    await _loadLocal();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppNotification>>(
      stream: _stream,
      builder: (context, snapshot) {
        final items = _merge(snapshot.data ?? const <AppNotification>[]);
        // غير مقروء = ماتفتحش من الموبايل ده، ولا حد تاني من خدام الفصل/الأدمنز فتحه
        final unread = items
            .where((n) =>
                !_read.contains(NotificationRepository.keyOf(n)) &&
                n.seenAt == null)
            .length;
        return IconButton(
          tooltip: 'الإشعارات',
          onPressed: () => _open(items),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                unread > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: AppColors.fg(widget.color),
              ),
              if (unread > 0)
                Positioned(
                  top: -5,
                  right: -5,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    constraints:
                        const BoxConstraints(minWidth: 16, minHeight: 16),
                    decoration: BoxDecoration(
                      color: AppColors.bg(const Color(0xFFD32F2F)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.line(Colors.white), width: 1.2),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.fg(Colors.white),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// صفحة الإشعارات: متقسمة حسب اليوم، وكل إشعار ليه زرار حذف (أو اسحبه للجنب).
/// بمجرد فتحها كل الإشعارات بتتعلّم كمقروءة (الجديدة بتفضل مميّزة وإنت جوه الصفحة).
class NotificationsPage extends StatefulWidget {
  final List<AppNotification> items;

  /// جمهور المستخدم نفسه (student:uid أو servant:uid) لإشعار التجربة.
  final String? testAudience;

  const NotificationsPage({super.key, required this.items, this.testAudience});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);

  final NotificationRepository _repo = NotificationRepository();
  late final List<AppNotification> _items = [...widget.items];
  Set<String> _readAtOpen = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final read = await _repo.readIds();
    if (!mounted) return;
    setState(() {
      _readAtOpen = read;
      _loaded = true;
    });
    await _repo.markRead(widget.items.map(NotificationRepository.keyOf));
    // الإشعارات المشتركة بتتعلّم "اتشافت" عند كل خدام الفصل/الأدمنز
    if (widget.items.any((n) => n.isShared && n.seenAt == null && !n.isVirtual)) {
      final name = await CurrentServant.name();
      await _repo.markSeenShared(widget.items, name);
    }
  }

  static (IconData, Color) _style(String type) => switch (type) {
        NotificationTypes.competitionAdded =>
          (Icons.emoji_events_rounded, const Color(0xFFDE8B32)),
        NotificationTypes.competitionStarted =>
          (Icons.play_circle_fill_rounded, const Color(0xFF3D7BD9)),
        NotificationTypes.cardsRecorded =>
          (Icons.style_rounded, const Color(0xFF7552C8)),
        NotificationTypes.absenceReminder =>
          (Icons.person_search_rounded, const Color(0xFFD9558B)),
        NotificationTypes.newServant =>
          (Icons.person_add_alt_1_rounded, const Color(0xFF548B2A)),
        NotificationTypes.birthdays =>
          (Icons.cake_rounded, const Color(0xFFE0663B)),
        NotificationTypes.competitionFinished =>
          (Icons.task_alt_rounded, const Color(0xFF548B2A)),
        NotificationTypes.accountApproved =>
          (Icons.verified_user_rounded, const Color(0xFF548B2A)),
        NotificationTypes.meetingReminder =>
          (Icons.church_rounded, const Color(0xFF7552C8)),
        NotificationTypes.absenceFollowup =>
          (Icons.favorite_rounded, const Color(0xFFD9558B)),
        NotificationTypes.birthdayGreeting =>
          (Icons.celebration_rounded, const Color(0xFFE0663B)),
        NotificationTypes.accessRequest =>
          (Icons.how_to_reg_rounded, const Color(0xFF3D7BD9)),
        NotificationTypes.accessUpdate =>
          (Icons.key_rounded, const Color(0xFF548B2A)),
        _ => (Icons.notifications_rounded, const Color(0xFF7552C8)),
      };

  static const List<String> _weekDays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'ص' : 'م'}';
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'دلوقتي';
    if (d.inMinutes < 60) return 'من ${d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'من ${d.inHours} ساعة';
    return _time(t);
  }

  /// عنوان المجموعة: النهارده / امبارح / اسم اليوم / التاريخ.
  static String _groupOf(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'النهارده';
    if (diff == 1) return 'امبارح';
    if (diff < 7) return _weekDays[t.weekday - 1];
    return '${t.day}/${t.month}/${t.year}';
  }

  static String? _expiryHint(AppNotification n) {
    final e = n.expiresAt;
    if (e == null) return null;
    final left = e.difference(DateTime.now());
    if (left.inHours < 1) return 'هيتمسح خلال ساعة';
    if (left.inHours < 48) return 'هيتمسح بعد ${left.inHours} ساعة';
    return 'هيتمسح بعد ${left.inDays} يوم';
  }

  Future<void> _delete(AppNotification n) async {
    setState(() => _items.removeWhere((x) => x.id == n.id && x.createdAt == n.createdAt));
    await _repo.delete(n);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(n.isVirtual
            ? 'اتخفى التذكير ده (هيظهر تاني لو الغياب استمر)'
            : 'اتمسح الإشعار'),
        duration: const Duration(seconds: 2),
      ));
  }

  /// اختبار الإشعارات: الإذن + إشعار تجربة بيوصل بعد 15 ثانية (اقفل التطبيق وشوف).
  Future<void> _testSheet() async {
    final status = await PushService.instance.status();
    if (!mounted) return;
    var allowed = status.allowed;
    var sent = false;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('اختبار الإشعارات',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 17.sp,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg(_ink))),
                SizedBox(height: 12.h),
                _statusRow(
                  allowed,
                  allowed
                      ? 'الإشعارات مسموحة على الموبايل ده'
                      : 'الإشعارات مقفولة — اسمح بيها',
                  action: allowed
                      ? null
                      : TextButton(
                          onPressed: () async {
                            final ok =
                                await PushService.instance.requestPermissionAgain();
                            setSheet(() => allowed = ok);
                          },
                          child: const Text('اسمح'),
                        ),
                ),
                _statusRow(status.topics > 0,
                    status.topics > 0
                        ? 'الموبايل مشترك في ${status.topics} قناة إشعارات'
                        : 'لسه مش مشترك — افتح صفحتك الرئيسية مرة'),
                SizedBox(height: 12.h),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.bg(_purple),
                    minimumSize: Size.fromHeight(46.h),
                  ),
                  onPressed: widget.testAudience == null || sent
                      ? null
                      : () async {
                          await _repo.send(
                            audience: widget.testAudience!,
                            type: NotificationTypes.test,
                            title: '🔔 تجربة الإشعارات',
                            body: 'لو الإشعار ده ظهرلك والتطبيق مقفول، يبقى كله شغال تمام ✅',
                            id: 'test_${widget.testAudience!.replaceAll(':', '_')}_${DateTime.now().millisecondsSinceEpoch}',
                          );
                          setSheet(() => sent = true);
                        },
                  icon: const Icon(Icons.send_rounded),
                  label: Text(sent
                      ? 'اتبعت — اقفل التطبيق دلوقتي واستنى 15 ثانية'
                      : 'ابعتلي إشعار تجربة'),
                ),
                SizedBox(height: 12.h),
                Container(
                  padding: EdgeInsets.all(12.r),
                  decoration: BoxDecoration(
                    color: AppColors.bg(const Color(0xFFFFF4E0)),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Text(
                    'لو الإشعار مابيوصلش والتطبيق مقفول (خصوصًا موبايلات شاومي/ريلمي/أوبو/فيفو/هواوي):\n'
                    '• إعدادات الموبايل ← التطبيقات ← دفتر الخدمة ← فعّل «التشغيل التلقائي / Autostart».\n'
                    '• البطارية ← خليها «بدون قيود / No restrictions».\n'
                    '• ماتقفلش التطبيق بالسحب من قائمة التطبيقات المفتوحة.',
                    style: TextStyle(fontSize: 11.5.sp, height: 1.6, color: AppColors.fg(const Color(0xFF6B4A00))),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusRow(bool ok, String text, {Widget? action}) => Padding(
        padding: EdgeInsets.symmetric(vertical: 4.h),
        child: Row(children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.error_rounded,
              color: AppColors.fg(ok ? const Color(0xFF548B2A) : const Color(0xFFC94B55))),
          SizedBox(width: 8.w),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.sp, color: AppColors.fg(_ink)))),
          if (action != null) action,
        ]),
      );

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.delete_sweep_rounded,
            color: AppColors.fg(Color(0xFFC94B55)), size: 34),
        title: const Text('مسح كل الإشعارات؟', textAlign: TextAlign.center),
        content: const Text(
          'كل الإشعارات اللي قدامك هتتمسح. مش هتقدر ترجّعها.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.bg(const Color(0xFFC94B55))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح الكل'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final all = [..._items];
    setState(_items.clear);
    await _repo.deleteMany(all);
  }

  @override
  Widget build(BuildContext context) {
    // تجميع حسب اليوم مع الحفاظ على الترتيب (الأحدث أولًا)
    final groups = <String, List<AppNotification>>{};
    for (final n in _items) {
      groups.putIfAbsent(_groupOf(n.createdAt), () => []).add(n);
    }

    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text(_items.isEmpty ? 'الإشعارات' : 'الإشعارات (${_items.length})'),
        actions: [
          IconButton(
            tooltip: 'اختبار الإشعارات',
            onPressed: _testSheet,
            icon: const Icon(Icons.settings_suggest_rounded),
          ),
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'مسح الكل',
              onPressed: _deleteAll,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : _items.isEmpty
              ? _empty()
              : ListView(
                  padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 24.h),
                  children: [
                    _hint(),
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: EdgeInsets.fromLTRB(4.w, 14.h, 4.w, 8.h),
                        child: Text(entry.key,
                            style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w800,
                                color: AppColors.fg(Colors.black54))),
                      ),
                      for (final n in entry.value) _tile(n),
                    ],
                  ],
                ),
    );
  }

  Widget _hint() => Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
        decoration: BoxDecoration(
          color: AppColors.bg(const Color(0xFFF1ECFA)),
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Row(children: [
          Icon(Icons.info_outline_rounded, size: 17.sp, color: AppColors.fg(_purple)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              'اسحب الإشعار للجنب أو دوس 🗑 علشان تمسحه. إشعارات الكروت والمسابقات بتتمسح لوحدها بعد 48 ساعة.',
              style: TextStyle(fontSize: 11.sp, color: AppColors.fg(_ink), height: 1.45),
            ),
          ),
        ]),
      );

  Widget _empty() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(18.r),
              decoration: BoxDecoration(
                color: AppColors.bg(Color(0xFFF1ECFA)),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.notifications_off_outlined,
                  size: 40.sp, color: AppColors.fg(_purple)),
            ),
            SizedBox(height: 12.h),
            Text('مفيش إشعارات دلوقتي',
                style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg(_ink))),
            SizedBox(height: 4.h),
            Text('أول ما يجيلك جديد هيظهر هنا',
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
          ],
        ),
      );

  Widget _tile(AppNotification n) {
    final isNew =
        !_readAtOpen.contains(NotificationRepository.keyOf(n)) && n.seenAt == null;
    final (icon, color) = _style(n.type);
    final expiry = _expiryHint(n);
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Dismissible(
        key: ValueKey(NotificationRepository.keyOf(n)),
        direction: DismissDirection.horizontal,
        onDismissed: (_) => _delete(n),
        background: _swipeBackground(Alignment.centerRight),
        secondaryBackground: _swipeBackground(Alignment.centerLeft),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.bg(isNew ? const Color(0xFFF7F3FF) : Colors.white),
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(
              color: AppColors.line(isNew ? const Color(0xFFD9CBF6) : const Color(0xFFECE8F4)),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: AppColors.bg(color)), // شريط لون النوع
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(12.w, 11.h, 4.w, 11.h),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42.r,
                          height: 42.r,
                          decoration: BoxDecoration(
                            color: AppColors.bg(color.withOpacity(.12)),
                            borderRadius: BorderRadius.circular(13.r),
                          ),
                          child: Icon(icon, color: AppColors.fg(color), size: 22.sp),
                        ),
                        SizedBox(width: 11.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 7.w, vertical: 2.h),
                                  decoration: BoxDecoration(
                                    color: AppColors.bg(color.withOpacity(.12)),
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                  child: Text(NotificationTypes.label(n.type),
                                      style: TextStyle(
                                          fontSize: 10.sp,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.fg(color))),
                                ),
                                const Spacer(),
                                if (isNew) ...[
                                  Container(
                                    width: 8.r,
                                    height: 8.r,
                                    decoration: BoxDecoration(
                                      color: AppColors.bg(Color(0xFFD32F2F)),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  SizedBox(width: 5.w),
                                ],
                                Text(_ago(n.createdAt),
                                    style: TextStyle(
                                        fontSize: 10.5.sp,
                                        color: AppColors.fg(Colors.black45))),
                              ]),
                              SizedBox(height: 6.h),
                              Text(n.title,
                                  style: TextStyle(
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.fg(_ink))),
                              SizedBox(height: 4.h),
                              Text(n.body,
                                  style: TextStyle(
                                      fontSize: 12.5.sp,
                                      height: 1.55,
                                      color: AppColors.fg(Colors.black87))),
                              if (n.isShared && n.seenAt != null && n.seenBy.isNotEmpty) ...[
                                SizedBox(height: 6.h),
                                Row(children: [
                                  Icon(Icons.done_all_rounded,
                                      size: 13.sp, color: AppColors.fg(const Color(0xFF3D7BD9))),
                                  SizedBox(width: 3.w),
                                  Text('شافه ${n.seenBy}',
                                      style: TextStyle(
                                          fontSize: 10.sp,
                                          color: AppColors.fg(const Color(0xFF3D7BD9)))),
                                ]),
                              ],
                              if (expiry != null) ...[
                                SizedBox(height: 6.h),
                                Row(children: [
                                  Icon(Icons.timer_outlined,
                                      size: 12.sp, color: AppColors.fg(Colors.black38)),
                                  SizedBox(width: 3.w),
                                  Text(expiry,
                                      style: TextStyle(
                                          fontSize: 10.sp,
                                          color: AppColors.fg(Colors.black38))),
                                ]),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: n.isVirtual ? 'إخفاء' : 'حذف',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _delete(n),
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 20.sp, color: AppColors.fg(Colors.black38)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _swipeBackground(Alignment alignment) => Container(
        alignment: alignment,
        padding: EdgeInsets.symmetric(horizontal: 20.w),
        decoration: BoxDecoration(
          color: AppColors.bg(const Color(0xFFFDECEC)),
          borderRadius: BorderRadius.circular(18.r),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_rounded,
                color: AppColors.fg(const Color(0xFFC94B55)), size: 22.sp),
            SizedBox(width: 6.w),
            Text('حذف',
                style: TextStyle(
                    color: AppColors.fg(const Color(0xFFC94B55)),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.sp)),
          ],
        ),
      );
}
