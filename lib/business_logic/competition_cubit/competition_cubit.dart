import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/models/competition_result_model.dart';
import 'package:absence_management/data/repo/competition_repo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'competition_state.dart';

class CompetitionCubit extends Cubit<CompetitionState> {
  final QuizRepository _quizRepository;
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
      loadQuizzes(classId);
    } catch (e) {
      emit(CompetitionError('Failed to add quiz: $e'));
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

  Future<void> saveCompetitionResult(
      {required String classId,
      required String competitionId,
      required int totalQuestions,
      required int correctAnswers}) async {
    try {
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
      final score = (correctAnswers / totalQuestions) * 100;

      // إنشاء نموذج النتيجة
      final result = CompetitionResultModel(
        userId: user.uid,
        userName: userName,
        competitionId: competitionId,
        completedAt: DateTime.now(),
        totalQuestions: totalQuestions,
        correctAnswers: correctAnswers,
        score: score,
      );

      // حفظ النتيجة في Firestore
      await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .collection('competitions')
          .doc(competitionId)
          .collection('results')
          .add(result.toMap());
    } catch (e) {
      // التعامل مع الأخطاء
      print('خطأ في حفظ نتيجة المسابقة: $e');
    }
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
