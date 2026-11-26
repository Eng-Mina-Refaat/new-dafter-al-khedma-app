import 'package:cloud_firestore/cloud_firestore.dart';

class CompetitionResultModel {
  final String userId;
  final String userName;
  final String competitionId;
  final DateTime completedAt;
  final int totalQuestions;
  final int correctAnswers;
  final double score;

  /// إجابات المخدوم: رقم السؤال -> رقم الاختيار اللي اختاره (-1 = من غير إجابة).
  final Map<String, int>? answers;

  CompetitionResultModel({
    required this.userId,
    required this.userName,
    required this.competitionId,
    required this.completedAt,
    required this.totalQuestions,
    required this.correctAnswers,
    required this.score,
    this.answers,
  });

  // تحويل الكائن إلى خريطة (Map) لحفظه في Firestore
  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'competitionId': competitionId,
      'completedAt': completedAt,
      'totalQuestions': totalQuestions,
      'correctAnswers': correctAnswers,
      'score': score,
      if (answers != null) 'answers': answers,
    };
  }

  // إنشاء كائن من خريطة (Map) عند استرجاعه من Firestore
  factory CompetitionResultModel.fromMap(Map<String, dynamic> map) {
    return CompetitionResultModel(
      userId: map['userId'],
      userName: map['userName'],
      competitionId: map['competitionId'],
      completedAt: (map['completedAt'] as Timestamp).toDate(),
      totalQuestions: map['totalQuestions'],
      correctAnswers: map['correctAnswers'],
      score: (map['score'] as num).toDouble(),
      answers: (map['answers'] as Map?)
          ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
    );
  }
}
