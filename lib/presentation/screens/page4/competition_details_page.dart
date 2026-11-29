import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:absence_management/data/models/competition_result_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// تفاصيل المسابقة (الأسئلة والإجابات) + نتائج المخدومين.
class CompetitionDetailsPage extends StatelessWidget {
  final CompetitionModel competition;
  final String classId;

  const CompetitionDetailsPage(
      {super.key, required this.competition, required this.classId});

  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _green = Color(0xFF548B2A);

  Widget _competitionDetails() {
    return ListView(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 24.h),
      children: [
        Container(
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: AppColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
          ),
          child: Column(children: [
            _infoRow(Icons.person_outline_rounded, 'أنشأها', competition.createdBy),
            _infoRow(Icons.calendar_today_rounded, 'تاريخ الإنشاء',
                DateFormat('d MMMM yyyy', 'ar').format(competition.createdAt)),
            _infoRow(Icons.help_outline_rounded, 'عدد الأسئلة', '${competition.questions.length}'),
            if (competition.timer > 0)
              _infoRow(Icons.timer_outlined, 'الوقت', '${competition.timer} دقيقة'),
          ]),
        ),
        SizedBox(height: 16.h),
        Text('الأسئلة', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
        SizedBox(height: 10.h),
        ...List.generate(competition.questions.length, (index) {
          final question = competition.questions[index];
          return Container(
            margin: EdgeInsets.only(bottom: 10.h),
            padding: EdgeInsets.all(14.r),
            decoration: BoxDecoration(
              color: AppColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 13.r,
                  backgroundColor: AppColors.bg(_purple),
                  child: Text('${index + 1}',
                      style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 11.sp, fontWeight: FontWeight.bold)),
                ),
                SizedBox(width: 9.w),
                Expanded(
                  child: Text(question.question,
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink), height: 1.4)),
                ),
              ]),
              SizedBox(height: 10.h),
              ...List.generate(question.options.length, (i) {
                final correct = i == question.correctAnswer;
                return Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: 6.h),
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: AppColors.bg(correct ? const Color(0xFFEAF6E5) : const Color(0xFFF8F6FB)),
                    borderRadius: BorderRadius.circular(11.r),
                    border: Border.all(color: AppColors.line(correct ? const Color(0xFFB9DDA5) : Colors.transparent)),
                  ),
                  child: Row(children: [
                    Icon(correct ? Icons.check_circle_rounded : Icons.circle_outlined,
                        size: 17.sp, color: AppColors.fg(correct ? _green : Colors.black26)),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(question.options[i],
                          style: TextStyle(
                            fontSize: 13.sp,
                            color: AppColors.fg(correct ? _green : Colors.black87),
                            fontWeight: correct ? FontWeight.w800 : FontWeight.w500,
                          )),
                    ),
                    if (correct)
                      Text('الإجابة الصحيحة',
                          style: TextStyle(fontSize: 10.sp, color: AppColors.fg(_green), fontWeight: FontWeight.w700)),
                  ]),
                );
              }),
            ]),
          );
        }),
      ],
    );
  }

  Widget _infoRow(IconData icon, String label, String value) => Padding(
        padding: EdgeInsets.symmetric(vertical: 6.h),
        child: Row(children: [
          Icon(icon, size: 18.sp, color: AppColors.fg(_purple)),
          SizedBox(width: 9.w),
          SizedBox(
              width: 95.w,
              child: Text(label, style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54)))),
          Expanded(
            child: Text(value,
                style: TextStyle(fontSize: 13.sp, color: AppColors.fg(_ink), fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  Widget _competitionResultsPage(BuildContext context) {
    return FutureBuilder<List<CompetitionResultModel>>(
      future: context.read<CompetitionCubit>().getCompetitionResults(
          classId: classId, competitionId: competition.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _purple));
        }
        final results = snapshot.data ?? const <CompetitionResultModel>[];
        if (results.isEmpty) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.hourglass_empty_rounded, size: 48.sp, color: AppColors.fg(_purple.withOpacity(.4))),
              SizedBox(height: 10.h),
              Text('لسه محدش حل المسابقة',
                  style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 14.sp, fontWeight: FontWeight.w600)),
            ]),
          );
        }
        final average = results.fold<double>(0, (sum, r) => sum + r.score) / results.length;
        return ListView(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 24.h),
          children: [
            Row(children: [
              Expanded(child: _summaryBox('عدد المشاركين', '${results.length}', Icons.groups_rounded)),
              SizedBox(width: 10.w),
              Expanded(
                  child: _summaryBox('متوسط النتيجة', '${average.toStringAsFixed(0)}%', Icons.insights_rounded)),
            ]),
            SizedBox(height: 14.h),
            ...List.generate(results.length, (index) => _resultCard(index, results[index])),
          ],
        );
      },
    );
  }

  Widget _summaryBox(String label, String value, IconData icon) => Container(
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(color: AppColors.bg(Colors.white), borderRadius: BorderRadius.circular(16.r)),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(_purple), size: 22.sp),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w900, color: AppColors.fg(_ink))),
              Text(label, style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
            ]),
          ),
        ]),
      );

  Widget _resultCard(int index, CompetitionResultModel result) {
    const medals = [Color(0xFFE0B23B), Color(0xFFA9B2BC), Color(0xFFC98A5A)];
    final medal = index < 3 ? medals[index] : null;
    final scoreColor = result.score >= 75
        ? _green
        : result.score >= 50
            ? Colors.orange.shade700
            : Colors.red.shade600;
    return Container(
      margin: EdgeInsets.only(bottom: 9.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.line(medal?.withOpacity(.6) ?? const Color(0xFFECE8F4))),
      ),
      child: Column(children: [
        Row(children: [
          CircleAvatar(
            radius: 17.r,
            backgroundColor: AppColors.bg(medal ?? const Color(0xFFEDE7FA)),
            child: medal != null
                ? Icon(Icons.emoji_events_rounded, color: AppColors.fg(Colors.white), size: 18.sp)
                : Text('${index + 1}',
                    style: TextStyle(color: AppColors.fg(const Color(0xFF6040AD)), fontWeight: FontWeight.bold, fontSize: 12.sp)),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(result.userName,
                  style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
              Text(DateFormat('d MMMM yyyy - hh:mm a', 'ar').format(result.completedAt),
                  style: TextStyle(fontSize: 10.sp, color: AppColors.fg(Colors.black45))),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${result.score.toStringAsFixed(0)}%',
                style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w900, color: AppColors.fg(scoreColor))),
            Text('${result.correctAnswers}/${result.totalQuestions}',
                style: TextStyle(fontSize: 11.sp, color: AppColors.fg(Colors.black54))),
          ]),
        ]),
        SizedBox(height: 8.h),
        ClipRRect(
          borderRadius: BorderRadius.circular(10.r),
          child: LinearProgressIndicator(
            value: (result.score / 100).clamp(0.0, 1.0),
            minHeight: 6.h,
            backgroundColor: AppColors.bg(const Color(0xFFF0EDF5)),
            color: scoreColor,
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
        appBar: AppBar(
          backgroundColor: AppColors.bg(_purple),
          foregroundColor: AppColors.fg(Colors.white),
          centerTitle: true,
          title: Text(
            competition.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 17.sp, color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: AppColors.fg(Colors.white),
            unselectedLabelColor: AppColors.fg(Colors.white70),
            labelStyle: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
            unselectedLabelStyle: TextStyle(fontSize: 14.sp),
            tabs: const [
              Tab(icon: Icon(Icons.list_alt_rounded), text: 'الأسئلة'),
              Tab(icon: Icon(Icons.leaderboard_rounded), text: 'النتائج'),
            ],
          ),
        ),
        body: TabBarView(children: [
          _competitionDetails(),
          Builder(builder: _competitionResultsPage),
        ]),
      ),
    );
  }
}
