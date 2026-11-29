import 'package:absence_management/core/app_colors.dart';
import 'dart:async';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';

class CompetitionQuestionsPage extends StatefulWidget {
  final CompetitionModel competition;
  final StudentModel studentModel;
  // final int totalTimeInSeconds; // وقت المسابقة بالثواني

  const CompetitionQuestionsPage({
    super.key,
    required this.competition,
    required this.studentModel,
    // this.totalTimeInSeconds = 5, // دقيقتين افتراضية
  });

  @override
  State<CompetitionQuestionsPage> createState() =>
      _CompetitionQuestionsPageState();
}

class _CompetitionQuestionsPageState extends State<CompetitionQuestionsPage> {
  Map<int, String?> userAnswers = {}; // تخزين إجابات المستخدم
  List<bool> correctAnswersStatus = [];
  bool isSubmitted = false;
  int score = 0;

  Timer? _timer;
  int remainingTime = 0;

  /// بيتم الإرسال دلوقتي (يمنع الضغط المتكرر).
  bool _sending = false;

  bool get _hasTimer => widget.competition.timer > 0;

  @override
  void initState() {
    super.initState();
    remainingTime = widget.competition.timer * 60;
    // لو المسابقة من غير وقت (0) منشغلش العداد خالص.
    if (_hasTimer) _startTimer();
    _notifyServants();
  }

  /// إشعار لخدام الفصل: المخدوم ده بدأ يحل المسابقة.
  /// نفس المعرّف لكل (مسابقة + مخدوم) علشان ماتتكررش لو دخل أكتر من مرة.
  void _notifyServants() {
    final student = widget.studentModel;
    NotificationRepository().send(
      audience: NotificationAudience.classServants(student.classId),
      type: 'competition_started',
      title: '${student.name} بدأ يحل مسابقة',
      body: 'بدأ دلوقتي في مسابقة «${widget.competition.title}».\n'
          'النتيجة هتظهرلك في صفحة المسابقات أول ما يخلص.',
      id: 'comp_started_${widget.competition.id}_${student.id}',
      classId: student.classId,
      studentId: student.id,
    );
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingTime > 0) {
        setState(() {
          remainingTime--;
        });
      } else {
        _submitAnswers(); // إرسال الإجابات وعرض النتيجة مباشرة عند انتهاء الوقت
      }
    });
  }

  Future<void> _submitAnswers() async {
    if (isSubmitted || _sending) return;
    _sending = true;
    _timer?.cancel();
    if (mounted) setState(() {});

    try {
      int correctCount = 0;
      final statuses = <bool>[];
      final answers = <String, int>{};

      for (int i = 0; i < widget.competition.questions.length; i++) {
        final question = widget.competition.questions[i];

        String? selectedAnswer = userAnswers[i];
        final selectedIndex =
            selectedAnswer == null ? -1 : question.options.indexOf(selectedAnswer);
        bool isCorrect = selectedIndex == question.correctAnswer;

        statuses.add(isCorrect);
        answers['$i'] = selectedIndex;
        if (isCorrect) correctCount++;
      }

      final cubit = context.read<CompetitionCubit>();
      final userId = FirebaseAuth.instance.currentUser!.uid;

      // أمان إضافي: لو اتحلت من جهاز تاني أثناء ما كان بيحل.
      final previous = await cubit.getUserSolvedResult(
        classId: widget.competition.classId,
        competitionId: widget.competition.id,
        userId: userId,
      );
      if (!mounted) return;
      if (previous != null) {
        _showAlreadySubmittedDialog();
        return;
      }

      // حفظ النتيجة والإجابات (بيرمي خطأ لو فشل).
      await cubit.saveCompetitionResult(
        classId: widget.competition.classId,
        competitionId: widget.competition.id,
        totalQuestions: widget.competition.questions.length,
        correctAnswers: correctCount,
        answers: answers,
      );
      // إشعار للخادم اللي عمل المسابقة (أو لخدام الفصل لو مسابقة قديمة)
      _notifyFinished(correctCount);
      if (!mounted) return;

      // منكشفش الصح والغلط غير بعد ما الإجابات تتحفظ فعلًا.
      setState(() {
        correctAnswersStatus = statuses;
        score = correctCount;
        isSubmitted = true;
      });
      _showResultDialog();
    } catch (e) {
      debugPrint('Error submitting competition: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تعذر إرسال الإجابات، تأكد من الإنترنت وحاول تاني')),
      );
      // لو لسه فيه وقت نكمل العداد، ولو خلص يدوس إرسال تاني.
      if (_hasTimer && remainingTime > 0) _startTimer();
    } finally {
      _sending = false;
      if (mounted) setState(() {});
    }
  }

  /// "فلان خلّص مسابقة كذا — النتيجة 8 من 10" — بيوصل حتى لو موبايل الخادم مقفول.
  void _notifyFinished(int correct) {
    final student = widget.studentModel;
    final comp = widget.competition;
    final total = comp.questions.length;
    final percent = total == 0 ? 0 : (correct * 100 / total).round();
    final creatorUid = comp.createdByUid;
    NotificationRepository().send(
      audience: creatorUid.isNotEmpty
          ? NotificationAudience.servant(creatorUid)
          : NotificationAudience.classServants(student.classId),
      type: NotificationTypes.competitionFinished,
      title: '✅ ${student.name} خلّص مسابقة «${comp.title}»',
      body: 'النتيجة: $correct من $total ($percent%)\n'
          'تقدر تشوف إجاباته من صفحة المسابقة.',
      id: 'comp_done_${comp.id}_${student.id}',
      classId: student.classId,
      studentId: student.id,
    );
  }

  void _showAlreadySubmittedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("تم الحل من قبل"),
        content: const Text(
            "انت دخلت وحليت المسابقة دي قبل كده وإجاباتك اتبعتت، ومينفعش تشارك فيها تاني."),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text("حسناً"),
          ),
        ],
      ),
    );
  }

  void _showResultDialog() {
    Future.delayed(Duration.zero, () {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text("تم إرسال إجاباتك"),
          content: Text(
            "لقد حصلت على $score من ${widget.competition.questions.length}",
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
              child: const Text("حسناً"),
            ),
          ],
        ),
      );
    });
  }

  String _formatTime(int seconds) {
    int minutes = seconds ~/ 60;
    int secs = seconds % 60;
    return "$minutes:${secs.toString().padLeft(2, '0')}";
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.competition.title,
                style: TextStyle(color: AppColors.fg(Colors.white))),
            if (_hasTimer)
              Text(_formatTime(remainingTime),
                  style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 18)),
          ],
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: EdgeInsets.all(16.0.r),
        child: ListView.builder(
          itemCount: widget.competition.questions.length,
          itemBuilder: (context, index) {
            final question = widget.competition.questions[index];

            return Card(
              margin: EdgeInsets.only(bottom: 10.r),
              child: Padding(
                padding: EdgeInsets.all(10.r),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            "السؤال ${index + 1}: ${question.question}",
                            style: TextStyle(
                                fontSize: 16.sp, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (isSubmitted)
                          Icon(
                            correctAnswersStatus[index]
                                ? Icons.check_circle
                                : Icons.cancel,
                            color: AppColors.fg(correctAnswersStatus[index]
                                ? Colors.green
                                : Colors.red),
                          ),
                      ],
                    ),
                    Column(
                      children: question.options.map((option) {
                        return RadioListTile<String>(
                          title: Text(option),
                          value: option,
                          groupValue: userAnswers[index],
                          onChanged: (isSubmitted || _sending)
                              ? null
                              : (value) {
                                  setState(() {
                                    userAnswers[index] = value;
                                  });
                                },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      floatingActionButton: isSubmitted
          ? null
          : FloatingActionButton.extended(
              onPressed: _sending ? null : _submitAnswers,
              label: Text(_sending ? "جارٍ الإرسال..." : "إرسال الإجابات"),
              icon: _sending
                  ? SizedBox(
                      width: 18.r,
                      height: 18.r,
                      child: const CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check),
            ),
    );
  }
}
