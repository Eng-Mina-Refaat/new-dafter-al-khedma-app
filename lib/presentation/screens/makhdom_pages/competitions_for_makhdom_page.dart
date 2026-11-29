// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/models/competition_result_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/presentation/screens/makhdom_pages/competition_questions_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

class CompetitionsForMakhdomPage extends StatefulWidget {
  final StudentModel studentModel;
  const CompetitionsForMakhdomPage({
    super.key,
    required this.studentModel,
  });

  @override
  State<CompetitionsForMakhdomPage> createState() =>
      _CompetitionsForMakhdomPageState();
}

class _CompetitionsForMakhdomPageState
    extends State<CompetitionsForMakhdomPage> {
  @override
  void initState() {
    context.read<CompetitionCubit>().loadQuizzes(widget.studentModel.classId);
    super.initState();
  }

  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);

  /// بيمنع الضغط المتكرر أثناء فحص "هل حل المسابقة قبل كده؟".
  bool _checking = false;

  /// بيفتح المسابقة بس لو المخدوم ما حلهاش قبل كده، وإلا بيعرض رسالة.
  Future<void> _openCompetition(CompetitionModel competition) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw Exception('المستخدم غير مسجل دخول');

      final previous = await context
          .read<CompetitionCubit>()
          .getUserSolvedResult(
            classId: competition.classId,
            competitionId: competition.id,
            userId: uid,
          );
      if (!mounted) return;

      if (previous != null) {
        await _showAlreadySolvedDialog(competition, previous);
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CompetitionQuestionsPage(
            competition: competition,
            studentModel: widget.studentModel,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تعذر التحقق من حالة المسابقة، تأكد من الإنترنت وحاول تاني')),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _showAlreadySolvedDialog(
      CompetitionModel competition, CompetitionResultModel previous) {
    final hasScore = previous.totalQuestions > 0;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22.r)),
        icon: Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
              color: AppColors.bg(Color(0xFFEAF4DD)), shape: BoxShape.circle),
          child: Icon(Icons.verified_rounded,
              color: AppColors.fg(const Color(0xFF548B2A)), size: 34.sp),
        ),
        title: const Text('تم الحل من قبل', textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            'انت دخلت وحليت مسابقة "${competition.title}" قبل كده، وإجاباتك اتبعتت.\nمينفعش تدخلها تاني.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.sp, height: 1.6),
          ),
          if (hasScore) ...[
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: AppColors.bg(const Color(0xFFF1ECFA)),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Text(
                'درجتك: ${previous.correctAnswers} من ${previous.totalQuestions}',
                style: TextStyle(
                    color: AppColors.fg(_purple),
                    fontWeight: FontWeight.w900,
                    fontSize: 14.sp),
              ),
            ),
          ],
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(_purple),
        foregroundColor: AppColors.fg(Colors.white),
        centerTitle: true,
        title: Text(
          'المسابقات',
          style: TextStyle(
              fontSize: 20.sp,
              fontWeight: FontWeight.bold,
              color: AppColors.fg(Colors.white)),
        ),
      ),
      body: BlocBuilder<CompetitionCubit, CompetitionState>(
        builder: (context, state) {
          if (state is CompetitionLoading) {
            return const Center(child: CircularProgressIndicator(color: _purple));
          }
          if (state is CompetitionError) {
            return _message(Icons.error_outline_rounded, state.message);
          }
          if (state is CompetitionLoaded) {
            final competitions = List.of(state.quizzes)
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            if (competitions.isEmpty) {
              return _message(Icons.emoji_events_outlined,
                  'لا توجد مسابقات مضافة حتى الآن');
            }
            return ListView(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 24.h),
              children: [
                if (_checking)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10.h),
                    child: const LinearProgressIndicator(
                        color: _purple, minHeight: 3),
                  ),
                Container(
                  padding: EdgeInsets.all(18.r),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: AppColors.grad([Color(0xFF7552C8), Color(0xFF9679D5)]),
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
                          borderRadius: BorderRadius.circular(14.r)),
                      child: Icon(Icons.emoji_events_rounded, color: AppColors.fg(Colors.white), size: 26.sp),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('مسابقات الفصل',
                            style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 17.sp, fontWeight: FontWeight.w800)),
                        SizedBox(height: 3.h),
                        Text('عدد المسابقات المتاحة: ${competitions.length}',
                            style: TextStyle(color: AppColors.fg(Colors.white70), fontSize: 12.sp)),
                      ]),
                    ),
                  ]),
                ),
                SizedBox(height: 14.h),
                ...competitions.map((competition) => _competitionCard(context, competition)),
              ],
            );
          }
          return _message(Icons.emoji_events_outlined, 'لا توجد مسابقات');
        },
      ),
    );
  }

  Widget _message(IconData icon, String text) => Center(
        child: Padding(
          padding: EdgeInsets.all(28.r),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52.sp, color: AppColors.fg(_purple.withOpacity(.45))),
            SizedBox(height: 12.h),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 15.sp, fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  Widget _competitionCard(BuildContext context, CompetitionModel competition) {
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
          onTap: _checking ? null : () => _openCompetition(competition),
          child: Padding(
            padding: EdgeInsets.all(14.r),
            child: Row(
              children: [
                Container(
                  width: 48.r,
                  height: 48.r,
                  decoration: BoxDecoration(
                    color: AppColors.bg(const Color(0xFFFFF3E2)),
                    borderRadius: BorderRadius.circular(15.r),
                  ),
                  child: Icon(Icons.quiz_rounded, color: AppColors.fg(const Color(0xFFDE8B32)), size: 25.sp),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(competition.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
                      SizedBox(height: 7.h),
                      Wrap(spacing: 6.w, runSpacing: 6.h, children: [
                        _pill(Icons.help_outline_rounded, '${competition.questions.length} سؤال', _purple),
                        if (competition.timer > 0)
                          _pill(Icons.timer_outlined, '${competition.timer} دقيقة', const Color(0xFF548B2A)),
                        _pill(Icons.calendar_today_rounded,
                            DateFormat('d MMMM yyyy', 'ar').format(competition.createdAt),
                            const Color(0xFF536477)),
                      ]),
                    ],
                  ),
                ),
                SizedBox(width: 6.w),
                Icon(Icons.arrow_forward_ios_rounded, size: 16.sp, color: AppColors.fg(_purple)),
              ],
            ),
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

// import 'package:absence_management/data/models/student_model.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_bloc/flutter_bloc.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';
// import 'package:intl/intl.dart';
// import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
// import 'package:absence_management/data/models/competition_model.dart';

// class CompetitionsForMakhdomPage extends StatefulWidget {
//   final StudentModel userData;

//   const CompetitionsForMakhdomPage({
//     super.key,
//     required this.userData,
//   });

//   @override
//   State<CompetitionsForMakhdomPage> createState() =>
//       _CompetitionsForMakhdomPageState();
// }

// class _CompetitionsForMakhdomPageState
//     extends State<CompetitionsForMakhdomPage> {
//   @override
//   void initState() {
//     super.initState();
//     _loadCompetitions();
//   }

//   void _loadCompetitions() {
//     if (widget.userData.classId.isNotEmpty) {
//       context.read<CompetitionCubit>().loadQuizzes(widget.userData.classId);
//     } else {
//       debugPrint('Class ID is empty');
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xFF7552C8),
//       appBar: AppBar(
//         backgroundColor: const Color(0xFF7552C8),
//         title: const Text('المسابقات'),
//         centerTitle: true,
//       ),
//       body: BlocBuilder<CompetitionCubit, CompetitionState>(
//         builder: (context, state) {
//           if (state is CompetitionLoading) {
//             return const Center(child: CircularProgressIndicator());
//           } else if (state is CompetitionError) {
//             return Center(child: Text(state.message));
//           } else if (state is CompetitionLoaded) {
//             return _buildCompetitionsList(state.quizzes);
//           }
//           return const Center(child: Text('لا توجد مسابقات متاحة'));
//         },
//       ),
//     );
//   }

//   Widget _buildCompetitionsList(List<CompetitionModel> competitions) {
//     if (competitions.isEmpty) {
//       return const Center(child: Text('لا توجد مسابقات متاحة حالياً'));
//     }

//     return ListView.builder(
//       padding: EdgeInsets.all(16.r),
//       itemCount: competitions.length,
//       itemBuilder: (context, index) {
//         final competition = competitions[index];
//         return Card(
//           margin: EdgeInsets.only(bottom: 16.r),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12.r),
//           ),
//           child: ListTile(
//             contentPadding: EdgeInsets.all(16.r),
//             title: Text(
//               competition.title,
//               style: TextStyle(
//                 fontSize: 18.sp,
//                 fontWeight: FontWeight.bold,
//               ),
//             ),
//             subtitle: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 SizedBox(height: 8.h),
//                 Text(
//                   'تاريخ الإنشاء: ${DateFormat('yyyy/MM/dd').format(competition.createdAt)}',
//                   style: TextStyle(fontSize: 14.sp),
//                 ),
//                 Text(
//                   'عدد الأسئلة: ${competition.questions.length}',
//                   style: TextStyle(fontSize: 14.sp),
//                 ),
//               ],
//             ),
//             onTap: () {
//               // الانتقال لصفحة حل المسابقة
//               // _navigateToCompetitionDetails(competition);
//             },
//           ),
//         );
//       },
//     );
//   }
// }
