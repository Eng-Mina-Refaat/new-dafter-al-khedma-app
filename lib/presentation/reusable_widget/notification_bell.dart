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

  const NotificationBell({
    super.key,
    required this.audiences,
    this.extra = const [],
    this.color = const Color(0xFF302942),
  });

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final NotificationRepository _repo = NotificationRepository();
  Set<String> _read = {};
  late Stream<List<AppNotification>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _repo.watch(widget.audiences);
    _loadRead();
    _syncPush();
  }

  /// نفس جماهير الجرس بتتسجّل كـ Topics علشان الإشعارات توصل
  /// على الموبايل حتى والتطبيق مقفول.
  void _syncPush() {
    final audiences = widget.audiences;
    final String group;
    if (audiences.contains(NotificationAudience.admins)) {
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

  Future<void> _loadRead() async {
    final ids = await _repo.readIds();
    if (mounted) setState(() => _read = ids);
  }

  List<AppNotification> _merge(List<AppNotification> stored) {
    final all = <AppNotification>[...widget.extra, ...stored]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  Future<void> _open(List<AppNotification> items) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NotificationsPage(items: items),
    ));
    await _loadRead();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppNotification>>(
      stream: _stream,
      builder: (context, snapshot) {
        final items = _merge(snapshot.data ?? const <AppNotification>[]);
        final unread = items
            .where((n) => !_read.contains(NotificationRepository.keyOf(n)))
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
                color: widget.color,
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
                      color: const Color(0xFFD32F2F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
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

/// صفحة الإشعارات. بمجرد فتحها كل الإشعارات بتتعلّم كمقروءة
/// (الجديدة بتفضل مميّزة وإنت جوه الصفحة).
class NotificationsPage extends StatefulWidget {
  final List<AppNotification> items;

  const NotificationsPage({super.key, required this.items});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final NotificationRepository _repo = NotificationRepository();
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
  }

  static (IconData, Color) _style(String type) => switch (type) {
        'competition_added' => (Icons.emoji_events_rounded, const Color(0xFFDE8B32)),
        'competition_started' => (Icons.play_circle_rounded, const Color(0xFF3D7BD9)),
        'cards_recorded' => (Icons.style_rounded, const Color(0xFF7552C8)),
        'absence_reminder' => (Icons.person_off_rounded, const Color(0xFFD32F2F)),
        'new_servant' => (Icons.person_add_alt_1_rounded, const Color(0xFF548B2A)),
        _ => (Icons.notifications_rounded, const Color(0xFF7552C8)),
      };

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'الآن';
    if (d.inMinutes < 60) return 'من ${d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'من ${d.inHours} ساعة';
    if (d.inDays < 30) return 'من ${d.inDays} يوم';
    return '${t.day}/${t.month}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF7552C8),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text('الإشعارات'),
      ),
      body: !_loaded
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF7552C8)))
          : widget.items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_off_outlined,
                          size: 46.sp, color: Colors.black26),
                      SizedBox(height: 10.h),
                      Text('مفيش إشعارات دلوقتي',
                          style:
                              TextStyle(fontSize: 14.sp, color: Colors.black45)),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.all(14.r),
                  itemCount: widget.items.length,
                  separatorBuilder: (_, __) => SizedBox(height: 8.h),
                  itemBuilder: (_, i) {
                    final n = widget.items[i];
                    final isNew =
                        !_readAtOpen.contains(NotificationRepository.keyOf(n));
                    final (icon, color) = _style(n.type);
                    return Container(
                      padding: EdgeInsets.all(12.r),
                      decoration: BoxDecoration(
                        color: isNew ? const Color(0xFFF1EBFF) : Colors.white,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: isNew
                              ? const Color(0xFFCDBBF3)
                              : const Color(0xFFECE8F4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38.r,
                            height: 38.r,
                            decoration: BoxDecoration(
                              color: color.withOpacity(.12),
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                            child: Icon(icon, color: color, size: 21.sp),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n.title,
                                    style: TextStyle(
                                        fontSize: 13.sp,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF302942))),
                                SizedBox(height: 3.h),
                                Text(n.body,
                                    style: TextStyle(
                                        fontSize: 12.sp,
                                        height: 1.4,
                                        color: Colors.black87)),
                                SizedBox(height: 5.h),
                                Text(_ago(n.createdAt),
                                    style: TextStyle(
                                        fontSize: 10.5.sp,
                                        color: Colors.black45)),
                              ],
                            ),
                          ),
                          if (isNew)
                            Container(
                              width: 9.r,
                              height: 9.r,
                              margin: EdgeInsets.only(top: 4.h),
                              decoration: const BoxDecoration(
                                color: Color(0xFFD32F2F),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
