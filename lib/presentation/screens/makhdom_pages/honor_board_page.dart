import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/core/honor_board.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// لوحة الشرف للمخدوم: أعلى 5 في الفصل الشهر ده + شاراته.
class HonorBoardPage extends StatefulWidget {
  final StudentModel student;
  const HonorBoardPage({super.key, required this.student});

  @override
  State<HonorBoardPage> createState() => _HonorBoardPageState();
}

class _HonorBoardPageState extends State<HonorBoardPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const List<String> _months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  HonorBoard? _board;
  bool _loading = true;
  String? _error;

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
      final board = await HonorService.load(widget.student.classId);
      if (!mounted) return;
      setState(() {
        _board = board;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل لوحة الشرف. اتأكد من النت وحاول تاني.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final board = _board;
    final HonorBoard? current =
        board != null && board.isCurrentMonth ? board : null;
    final top = current?.top ?? const <HonorEntry>[];
    final myBadges =
        current?.badgesOf(widget.student.id) ?? const <String>[];

    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: const Text('لوحة الشرف'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : RefreshIndicator(
              color: _purple,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 28.h),
                children: [
                  Container(
                    padding: EdgeInsets.all(18.r),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: AppColors.grad([Color(0xFFD4A017), Color(0xFFF2C94C)]),
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(22.r),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('أبطال شهر ${_months[now.month - 1]}',
                                style: TextStyle(
                                    color: AppColors.fg(Colors.white),
                                    fontSize: 20.sp,
                                    fontWeight: FontWeight.w900)),
                            SizedBox(height: 4.h),
                            Text('أعلى 5 نقاط في الفصل الشهر ده',
                                style: TextStyle(
                                    color: AppColors.fg(Colors.white.withOpacity(.92)),
                                    fontSize: 12.sp)),
                          ],
                        ),
                      ),
                      Icon(Icons.emoji_events_rounded,
                          color: AppColors.fg(Colors.white), size: 46.sp),
                    ]),
                  ),
                  SizedBox(height: 16.h),
                  if (_error != null)
                    _note(_error!)
                  else if (top.isEmpty)
                    _note('لسه مفيش ترتيب للشهر ده — الترتيب بيظهر بعد أول اجتماع يتسجّل فيه الحضور. احضر واجمع نقاط! 💪')
                  else
                    ...top.map(_entryTile),
                  if ((current?.competitionWinners ?? const []).isNotEmpty) ...[
                    SizedBox(height: 20.h),
                    Text('أبطال المسابقات ⚡',
                        style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w900,
                            color: AppColors.fg(_ink))),
                    SizedBox(height: 4.h),
                    Text('أول واحد خلّص كل مسابقة الشهر ده بياخد شارة «أول واحد حل المسابقة».',
                        style: TextStyle(fontSize: 11.5.sp, color: AppColors.fg(Colors.black54))),
                    SizedBox(height: 8.h),
                    for (final w in current!.competitionWinners)
                      Container(
                        margin: EdgeInsets.only(bottom: 7.h),
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                        decoration: BoxDecoration(
                          color: AppColors.bg(w.studentId == widget.student.id
                              ? const Color(0xFFE8F0FC)
                              : Colors.white),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
                        ),
                        child: Row(children: [
                          Icon(Icons.bolt_rounded,
                              color: AppColors.fg(const Color(0xFF3D7BD9)), size: 22.sp),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text('«${w.title}»',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5.sp,
                                    color: AppColors.fg(_ink))),
                          ),
                          Text(
                              w.studentId == widget.student.id
                                  ? 'إنت 🎉'
                                  : w.name,
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5.sp,
                                  color: AppColors.fg(const Color(0xFF3D7BD9)))),
                        ]),
                      ),
                  ],
                  SizedBox(height: 20.h),
                  Text('شاراتك',
                      style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w900,
                          color: AppColors.fg(_ink))),
                  SizedBox(height: 4.h),
                  Text('الشارات اللي حصلت عليها منوّرة، والباقي لسه قدامك تكسبه.',
                      style: TextStyle(fontSize: 11.5.sp, color: AppColors.fg(Colors.black54))),
                  SizedBox(height: 10.h),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10.h,
                    crossAxisSpacing: 10.w,
                    childAspectRatio: 1.15,
                    children: [
                      for (final b in HonorBadge.all)
                        _badgeCard(b, earned: myBadges.contains(b.key)),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _note(String text) => Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.fg(Colors.black54), fontSize: 13.sp, height: 1.6)),
      );

  Widget _entryTile(HonorEntry e) {
    final isMe = e.id == widget.student.id;
    final medal = switch (e.rank) {
      1 => const Color(0xFFD4A017),
      2 => const Color(0xFF9AA5B1),
      3 => const Color(0xFFCD7F32),
      _ => const Color(0xFFB9A9DE),
    };
    final badges = _board?.badgesOf(e.id) ?? const <String>[];
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
      decoration: BoxDecoration(
        color: AppColors.bg(isMe ? const Color(0xFFF1EBFF) : Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
            color: AppColors.line(isMe ? const Color(0xFFB79EF0) : const Color(0xFFECE8F4)),
            width: isMe ? 1.6 : 1),
      ),
      child: Row(children: [
        Container(
          width: 40.r,
          height: 40.r,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.bg(medal), shape: BoxShape.circle),
          child: Text('${e.rank}',
              style: TextStyle(
                  color: AppColors.fg(Colors.white),
                  fontWeight: FontWeight.w900,
                  fontSize: 17.sp)),
        ),
        SizedBox(width: 11.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isMe ? '${e.name} (إنت) 🎉' : e.name,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.sp,
                      color: AppColors.fg(_ink))),
              if (badges.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 3.h),
                  child: Wrap(spacing: 4.w, children: [
                    for (final k in badges)
                      if (HonorBadge.byKey(k) case final b?)
                        Icon(b.icon, size: 16.sp, color: AppColors.fg(b.color)),
                  ]),
                ),
            ],
          ),
        ),
        Text('${e.points}',
            style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18.sp,
                color: AppColors.fg(_purple))),
        SizedBox(width: 3.w),
        Text('نقطة', style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black45))),
      ]),
    );
  }

  Widget _badgeCard(HonorBadge b, {required bool earned}) => Container(
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: AppColors.bg(earned ? b.color.withOpacity(.12) : Colors.white),
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(
              color: AppColors.line(earned ? b.color : const Color(0xFFECE8F4)),
              width: earned ? 1.6 : 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(earned ? b.icon : Icons.lock_outline_rounded,
                size: 30.sp, color: AppColors.fg(earned ? b.color : Colors.black26)),
            SizedBox(height: 6.h),
            Text(b.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.sp,
                    color: AppColors.fg(earned ? _ink : Colors.black45))),
            SizedBox(height: 3.h),
            Text(b.description,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black45))),
          ],
        ),
      );
}
