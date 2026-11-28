class CompetitionModel {
  final String id;
  final String title;
  final List<QuestionModel> questions;
  final String classId;
  final String createdBy;
  final int timer;
  final DateTime createdAt;

  /// UID الخادم اللي عمل المسابقة (علشان يوصله إشعار لما مخدوم يخلّصها).
  /// المسابقات القديمة مفيهاش الحقل ده.
  final String createdByUid;

  CompetitionModel({
    required this.id,
    required this.title,
    required this.timer,
    required this.classId,
    required this.questions,
    required this.createdBy,
    required this.createdAt,
    this.createdByUid = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'title': title,
      'timer': timer,
      'questions': questions.map((q) => q.toMap()).toList(),
      'createdBy': createdBy,
      'createdAt': createdAt.toIso8601String(),
      if (createdByUid.isNotEmpty) 'createdByUid': createdByUid,
    };
  }

  factory CompetitionModel.fromMap(
    Map<String, dynamic> map,
    String docId,
  ) {
    return CompetitionModel(
      id: docId,
      classId: map['classId'],
      title: map['title'],
      timer: (map['timer'] is int)
          ? map['timer']
          : int.tryParse(map['timer']?.toString() ?? '0') ?? 0,
      questions: (map['questions'] as List<dynamic>?)
              ?.map((q) => QuestionModel.fromMap(q))
              .toList() ??
          [],
      createdBy: map['createdBy'],
      createdAt: DateTime.parse(map['createdAt']), // Changed this line
      createdByUid: map['createdByUid']?.toString() ?? '',
    );
  }

  //copyWith method
  CompetitionModel copyWith({
    String? id,
    String? classId,
    String? title,
    List<QuestionModel>? questions,
    String? createdBy,
    int? timer,
    DateTime? createdAt,
  }) {
    return CompetitionModel(
      id: id ?? this.id,
      classId: classId ?? this.classId,
      timer: timer ?? this.timer,
      title: title ?? this.title,
      questions: questions ?? this.questions,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      createdByUid: createdByUid,
    );
  }
}

class QuestionModel {
  final String question;
  final List<String> options;
  final int correctAnswer;

  QuestionModel({
    required this.question,
    required this.options,
    required this.correctAnswer,
  });

  factory QuestionModel.fromMap(Map<String, dynamic> map) {
    return QuestionModel(
      question: map['question'] ?? '',
      options: map['options'] != null ? List<String>.from(map['options']) : [],
      correctAnswer: _parseCorrectAnswer(map['correctAnswer']),
    );
  }

// دالة لمعالجة correctAnswer
  static int _parseCorrectAnswer(dynamic value) {
    if (value == null) return 0; // في حالة null
    if (value is int) return value; // إذا كان بالفعل int
    if (value is String) {
      return int.tryParse(value) ?? 0; // تحويل من String إلى int
    }
    if (value is double) return value.toInt(); // إذا كان double نحوله إلى int

    return 0; // في حالة غير متوقعة
  }

  Map<String, dynamic> toMap() {
    return {
      'question': question,
      'options': options,
      'correctAnswer': correctAnswer,
    };
  }

  QuestionModel copyWith({
    String? question,
    List<String>? options,
    int? correctAnswer,
  }) {
    return QuestionModel(
      question: question ?? this.question,
      options: options ?? this.options,
      correctAnswer: correctAnswer ?? this.correctAnswer,
    );
  }
}
