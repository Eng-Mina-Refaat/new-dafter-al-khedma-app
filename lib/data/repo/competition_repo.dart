import 'package:absence_management/data/models/competition_model.dart';
import 'package:absence_management/data/repo/notification_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class QuizRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<List<CompetitionModel>> fetchQuizzes(String classId) async {
    try {
      final snapshot = await _firestore
          .collection("classes")
          .doc(classId)
          .collection("competitions")
          .get();

      return snapshot.docs
          .map((doc) => CompetitionModel.fromMap(doc.data(), doc.id))
          .toList();
    } catch (e) {
      print("Error fetching quizzes: $e");
      return [];
    }
  }

  /// ✅ إضافة مسابقة جديدة للفصل
  Future<void> addCompetition(
    String classId,
    CompetitionModel competition,
  ) async {
    await _firestore
        .collection("classes")
        .doc(classId)
        .collection("competitions")
        .add(competition.toMap());

    // إشعار لكل مخدومين الفصل: في مسابقة جديدة
    await NotificationRepository().send(
      audience: NotificationAudience.classStudents(classId),
      type: 'competition_added',
      title: '🏆 مسابقة جديدة: ${competition.title}',
      body: 'خادم فصلك نزّل مسابقة جديدة فيها ${competition.questions.length} سؤال'
          '${competition.timer > 0 ? ' (الوقت ${competition.timer} دقيقة)' : ''}.\n'
          'ادخل على «المسابقات» وابدأ حلها — ممكن تكسب شارة أول واحد يحلها!',
      classId: classId,
    );
  }

  /// جلب مسابقة محددة بواسطة المعرف
  // Future<QuizModel?> fetchQuizById(String classId, String quizId) async {
  //   try {
  //     DocumentSnapshot doc = await _firestore
  //         .collection("classes")
  //         .doc(classId)
  //         .collection("competitions")
  //         .doc(quizId)
  //         .get();

  //     if (doc.exists) {
  //       return QuizModel.fromMap(doc.data() as Map<String, dynamic>);
  //     }
  //     return null;
  //   } catch (e) {
  //     print("Error fetching quiz by ID: $e");
  //     return null;
  //   }
  // }

  /// تحديث مسابقة موجودة
  Future<bool> updateQuiz(
      String classId, String quizId, CompetitionModel quiz) async {
    try {
      await _firestore
          .collection("classes")
          .doc(classId)
          .collection("competitions")
          .doc(quizId)
          .update({
        "title": quiz.title,
        "questions": quiz.questions
            .map((q) => {
                  "question": q.question,
                  "options": q.options,
                  "correctAnswer": q.correctAnswer,
                })
            .toList(),
      });
      return true;
    } catch (e) {
      print("Error updating quiz: $e");
      return false;
    }
  }

  /// حذف مسابقة
  Future<void> deleteCompetition(String classId, String competitionId) async {
    await FirebaseFirestore.instance
        .collection('classes') // المجموعة الرئيسية
        .doc(classId) // الوثيقة الخاصة بالفصل الدراسي
        .collection('competitions') // المجموعة الفرعية للمسابقات
        .doc(competitionId) // الوثيقة الخاصة بالمسابقة
        .delete();
  }
}
