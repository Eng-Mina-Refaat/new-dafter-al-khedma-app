import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/models/competition_result_model.dart';
import 'package:absence_management/data/repo/competition_repo.dart';
import 'package:absence_management/data/repo/notification_repo.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'competition_state.dart';

class CompetitionCubit extends Cubit<CompetitionState> {
  final QuizRepository _quizRepository;
  final NotificationRepository _notificationRepo = NotificationRepository();
  final StudentRepository _studentRepo = StudentRepository();

  CompetitionCubit(this._quizRepository) : super(CompetitionInitial());

  Future<void> loadQuizzes(String classId) async {
    emit(CompetitionLoading());
    try {
      final quizzes = await _quizRepository.fetchQuizzes(classId);
      emit(CompetitionLoaded(quizzes));
    } catch (e) {
      emit(CompetitionError('Failed to load quizzes: $e'));
    }
  }

  Future<void> addQuiz(String classId, CompetitionModel quiz) async {
    try {
      await _quizRepository.addCompetition(classId, quiz);

      // إرسال إشعار للمخدومين في هذا الفصل
      await _notifyMakhdomsAboutNewCompetition(classId, quiz);

      loadQuizzes(classId);
    } catch (e) {
      emit(CompetitionError('Failed to add quiz: $e'));
    }
  }

  /// إرسال إشعار لجميع المخدومين في الفصل عند إضافة مسابقة جديدة
  Future<void> _notifyMakhdomsAboutNewCompetition(String classId, CompetitionModel quiz) async {
    try {
      final students = await _studentRepo.getStudents(classId);
      for (final student in students) {
        await _notificationRepo.sendToUser(
          userId: student.id,
          title: 'مسابقة جديدة! 📝',
          body: 'تم إضافة مسابقة "${quiz.title}" لفصلك. افتح التطبيق لحلها.',
          type: 'competition',
          data: {
            'competitionId': quiz.id,
            'classId': classId,
            'title': quiz.title,
          },
        );
      }
    } catch (e) {
      print('فشل إرسال إشعار المسابقة: $e');
    }
  }

  void deleteCompetition(String classId, String competitionId) async {
    try {
      // حذف المسابقة
      await _quizRepository.deleteCompetition(classId, competitionId);
      loadQuizzes(classId);
    } catch (e) {
      emit(CompetitionError("خطأ أثناء حذف المسابقة"));
    }
  }

  Future<bool> checkUserSolveCompetitionBefore({
    required String classId,
    required String competitionId,
    required String userId,
  }) async {
    try {
      var result = await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .collection('competitions')
          .doc(competitionId)
          .collection('results')
          .where('userId', isEqualTo: userId)
          .where('competitionId', isEqualTo: competitionId)
          .get();

      return result.docs.isNotEmpty;
    } catch (e) {
      print('Error checking competition result: $e');
      return false; // Assume not solved in case of error
    }
  }

  /// بيرجّع نتيجة المخدوم لو حل المسابقة قبل كده، أو null لو لسه ما حلهاش.
  /// عمدًا بيرمي الخطأ لو الفحص فشل (نت وحش مثلًا) — علشان ما نسمحش بالدخول
  /// على سبيل الغلط، وصفحة المسابقات بتعرض رسالة "حاول تاني".
  Future<CompetitionResultModel?> getUserSolvedResult({
    required String classId,
    required String competitionId,
    required String userId,
  }) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('classes')
        .doc(classId)
        .collection('competitions')
        .doc(competitionId)
        .collection('results')
        .where('userId', isEqualTo: userId)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    try {
      return CompetitionResultModel.fromMap(snapshot.docs.first.data());
    } catch (_) {
      // مستند قديم ناقص بيانات: برضو معناه إنه حل المسابقة.
      return CompetitionResultModel(
        userId: userId,
        userName: '',
        competitionId: competitionId,
        completedAt: DateTime.now(),
        totalQuestions: 0,
        correctAnswers: 0,
        score: 0,
      );
    }
  }

  /// بيحفظ نتيجة المخدوم وإجاباته. بيرمي الخطأ لو الحفظ فشل.
  Future<void> saveCompetitionResult(
      {required String classId,
      required String competitionId,
      required int totalQuestions,
      required int correctAnswers,
      Map<String, int>? answers}) async {
    // الحصول على المستخدم الحالي
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('لا يوجد مستخدم مسجل');
    }

    // جلب اسم المستخدم
    final userDoc = await FirebaseFirestore.instance
        .collection('classes')
        .doc(classId)
        .collection('students')
        .doc(user.uid)
        .get();

    final userName =
        userDoc.data()?['name'] ?? user.email ?? 'مستخدم غير معروف';

    // حساب الدرجة
    final score =
        totalQuestions == 0 ? 0.0 : (correctAnswers / totalQuestions) * 100;

    final result = CompetitionResultModel(
      userId: user.uid,
      userName: userName,
      competitionId: competitionId,
      completedAt: DateTime.now(),
      totalQuestions: totalQuestions,
      correctAnswers: correctAnswers,
      score: score,
      answers: answers,
    );

    // معرّف المستند = uid المخدوم: يعني مستند واحد بس لكل مخدوم في كل مسابقة،
    // حتى لو اتبعت الطلب مرتين.
    await FirebaseFirestore.instance
        .collection('classes')
        .doc(classId)
        .collection('competitions')
        .doc(competitionId)
        .collection('results')
        .doc(user.uid)
        .set(result.toMap());
  }

  // دالة لاسترجاع نتائج المسابقة
  Future<List<CompetitionResultModel>> getCompetitionResults(
      {required String classId, required String competitionId}) async {
    try {
      final resultsSnapshot = await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .collection('competitions')
          .doc(competitionId)
          .collection('results')
          .orderBy('score', descending: true)
          .get();

      return resultsSnapshot.docs
          .map((doc) => CompetitionResultModel.fromMap(doc.data()))
          .toList();
    } catch (e) {
      print('خطأ في استرجاع نتائج المسابقة: $e');
      return [];
    }
  }
}
