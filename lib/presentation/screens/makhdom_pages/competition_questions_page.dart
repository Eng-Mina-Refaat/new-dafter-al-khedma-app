import 'dart:async';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/models/student_model.dart';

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

  late Timer _timer;
  int remainingTime = 0;

  @override
  void initState() {
    super.initState();
    remainingTime = widget.competition.timer * 60;
    _startTimer();
  }

  void _startTimer() {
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

  void _submitAnswers() async {
    if (isSubmitted) return;

    try {
      _timer.cancel();
      int correctCount = 0;
      correctAnswersStatus.clear();

      for (int i = 0; i < widget.competition.questions.length; i++) {
        final question = widget.competition.questions[i];

        String? selectedAnswer = userAnswers[i];
        bool isCorrect = selectedAnswer != null &&
            question.options.indexOf(selectedAnswer) == question.correctAnswer;

        correctAnswersStatus.add(isCorrect);
        if (isCorrect) correctCount++;
      }

      setState(() {
        score = correctCount;
        isSubmitted = true;
      });

      // Check if user has solved before
      bool hasSolvedBefore = await context
          .read<CompetitionCubit>()
          .checkUserSolveCompetitionBefore(
            classId: widget.competition.classId,
            competitionId: widget.competition.id,
            userId: FirebaseAuth.instance.currentUser!.uid,
          );

      if (hasSolvedBefore) {
        _showAlreadySubmittedDialog();
        return;
      }

      // Save competition result
      await context.read<CompetitionCubit>().saveCompetitionResult(
            classId: widget.competition.classId,
            competitionId: widget.competition.id,
            totalQuestions: widget.competition.questions.length,
            correctAnswers: correctCount,
          );

      // Show result dialog
      _showResultDialog();
    } catch (e) {
      // Handle any unexpected errors
      print('Error submitting competition: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ أثناء تقديم المسابقة')),
      );
    }
  }

  void _showAlreadySubmittedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("المشاركة في المسابقة"),
        content: const Text(
            "لقد شاركت في المسابقة سابقًا، لا يمكنك المشاركة مرة أخرى."),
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
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text("النتيجة النهائية"),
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
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F5FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF7552C8),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.competition.title,
                style: const TextStyle(color: Colors.white)),
            Text(_formatTime(remainingTime),
                style: const TextStyle(color: Colors.white, fontSize: 18)),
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
                            color: correctAnswersStatus[index]
                                ? Colors.green
                                : Colors.red,
                          ),
                      ],
                    ),
                    Column(
                      children: question.options.map((option) {
                        return RadioListTile<String>(
                          title: Text(option),
                          value: option,
                          groupValue: userAnswers[index],
                          onChanged: isSubmitted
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
              onPressed: _submitAnswers,
              label: const Text("إرسال الإجابات"),
              icon: const Icon(Icons.check),
            ),
    );
  }
}
