import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/presentation/screens/page4/add_competition_page.dart';
import 'package:absence_management/presentation/screens/page4/competition_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// قائمة مسابقات الفصل (للخادم): عرض، فتح التفاصيل والنتائج، وحذف.
class CompetitionPage extends StatefulWidget {
  final String classId;
  const CompetitionPage({super.key, required this.classId});

  @override
  State<CompetitionPage> createState() => _CompetitionPageState();
}

class _CompetitionPageState extends State<CompetitionPage> {
  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _orange = Color(0xFFDE8B32);

  @override
  void initState() {
    super.initState();
    context.read<CompetitionCubit>().loadQuizzes(widget.classId);
  }

  Future<void> _delete(CompetitionModel competition) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
        title: const Text('حذف المسابقة'),
        content: Text('هل أنت متأكد من حذف مسابقة "${competition.title}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bg(Colors.red)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      context.read<CompetitionCubit>().deleteCompetition(widget.classId, competition.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.bg(const Color(0xFF82AD2E)),
        foregroundColor: AppColors.fg(Colors.white),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => AddCompetitionPage(classId: widget.classId),
            ),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: Text('مسابقة جديدة', style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold)),
      ),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text('المسابقات',
            style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.white))),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: () => context.read<CompetitionCubit>().loadQuizzes(widget.classId),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: BlocBuilder<CompetitionCubit, CompetitionState>(
        builder: (context, state) {
          if (state is CompetitionLoading) {
            return const Center(child: CircularProgressIndicator(color: _purple));
          }
          if (state is CompetitionError) {
            return _message(Icons.error_outline_rounded, 'حدث خطأ أثناء تحميل المسابقات');
          }
          if (state is! CompetitionLoaded) {
            return _message(Icons.emoji_events_outlined, 'لا توجد مسابقات');
          }
          final competitions = List<CompetitionModel>.from(state.quizzes)
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return RefreshIndicator(
            onRefresh: () => context.read<CompetitionCubit>().loadQuizzes(widget.classId),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 90.h),
              children: [
                _header(competitions),
                SizedBox(height: 14.h),
                if (competitions.isEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: 40.h),
                    child: _message(Icons.emoji_events_outlined,
                        'لسه مفيش مسابقات.\nاضغط "مسابقة جديدة" علشان تضيف أول مسابقة.'),
                  )
                else
                  ...competitions.map(_card),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _header(List<CompetitionModel> competitions) {
    final questions = competitions.fold<int>(0, (sum, c) => sum + c.questions.length);
    return Container(
      padding: EdgeInsets.all(18.r),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.grad([_purple, Color(0xFF9679D5)]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22.r),
      ),
      child: Row(children: [
        Container(
          padding: EdgeInsets.all(10.r),
          decoration: BoxDecoration(
            color: AppColors.bg(Colors.white.withOpacity(.16)),
            borderRadius: BorderRadius.circular(14.r),
          ),
          child: Icon(Icons.emoji_events_rounded, color: AppColors.fg(Colors.white), size: 26.sp),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مسابقات الفصل',
                style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 17.sp, fontWeight: FontWeight.w800)),
            SizedBox(height: 3.h),
            Text('${competitions.length} مسابقة • $questions سؤال',
                style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
          ]),
        ),
      ]),
    );
  }

  Widget _message(IconData icon, String text) => Center(
        child: Padding(
          padding: EdgeInsets.all(24.r),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52.sp, color: AppColors.fg(_purple.withOpacity(.4))),
            SizedBox(height: 12.h),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 14.sp, height: 1.6, fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  Widget _card(CompetitionModel competition) {
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18.r),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => CompetitionDetailsPage(
                competition: competition,
                classId: widget.classId,
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14.w, 12.h, 4.w, 12.h),
            child: Row(children: [
              Container(
                width: 48.r,
                height: 48.r,
                decoration: BoxDecoration(
                  color: AppColors.bg(const Color(0xFFFFF3E2)),
                  borderRadius: BorderRadius.circular(15.r),
                ),
                child: Icon(Icons.quiz_rounded, color: AppColors.fg(_orange), size: 25.sp),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(competition.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                  SizedBox(height: 7.h),
                  Wrap(spacing: 6.w, runSpacing: 6.h, children: [
                    _pill(Icons.help_outline_rounded, '${competition.questions.length} سؤال', _purple),
                    if (competition.timer > 0)
                      _pill(Icons.timer_outlined, '${competition.timer} دقيقة', const Color(0xFF548B2A)),
                    _pill(Icons.calendar_today_rounded,
                        DateFormat('d MMMM yyyy', 'ar').format(competition.createdAt),
                        const Color(0xFF536477)),
                  ]),
                ]),
              ),
              IconButton(
                tooltip: 'حذف المسابقة',
                onPressed: () => _delete(competition),
                icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
        decoration: BoxDecoration(
          color: AppColors.bg(color.withOpacity(.09)),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13.sp, color: AppColors.fg(color)),
          SizedBox(width: 4.w),
          Text(label, style: TextStyle(fontSize: 11.sp, color: AppColors.fg(color), fontWeight: FontWeight.w700)),
        ]),
      );
}
