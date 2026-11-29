import 'package:absence_management/core/app_colors.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'منشئ المسابقات',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        fontFamily: 'Cairo',
      ),
      home: const QuizCreatorPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class Question {
  String questionText;
  List<String> options;
  int correctAnswerIndex;

  Question({
    required this.questionText,
    required this.options,
    required this.correctAnswerIndex,
  });
}

class Quiz {
  String title;
  List<Question> questions;

  Quiz({
    required this.title,
    required this.questions,
  });
}

class QuizCreatorPage extends StatefulWidget {
  const QuizCreatorPage({super.key});

  @override
  State<QuizCreatorPage> createState() => _QuizCreatorPageState();
}

class _QuizCreatorPageState extends State<QuizCreatorPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _quizTitleController = TextEditingController();
  final List<Question> _questions = [];

  // Controllers for current question being added
  final TextEditingController _questionTextController = TextEditingController();
  final List<TextEditingController> _optionControllers =
      List.generate(4, (_) => TextEditingController());
  int _selectedCorrectOption = 0;

  @override
  void dispose() {
    _quizTitleController.dispose();
    _questionTextController.dispose();
    for (var controller in _optionControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addQuestion() {
    if (_questionTextController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال نص السؤال')),
      );
      return;
    }

    // Check if at least two options are filled
    int filledOptions = 0;
    for (var controller in _optionControllers) {
      if (controller.text.isNotEmpty) filledOptions++;
    }

    if (filledOptions < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال خيارين على الأقل')),
      );
      return;
    }

    // Create list of non-empty options
    List<String> options = [];
    for (var controller in _optionControllers) {
      if (controller.text.isNotEmpty) {
        options.add(controller.text);
      }
    }

    // Ensure correct answer index is valid
    int correctIndex = _selectedCorrectOption;
    if (correctIndex >= options.length) {
      correctIndex = 0;
    }

    // Add the question
    setState(() {
      _questions.add(
        Question(
          questionText: _questionTextController.text,
          options: options,
          correctAnswerIndex: correctIndex,
        ),
      );

      // Reset fields for next question
      _questionTextController.clear();
      for (var controller in _optionControllers) {
        controller.clear();
      }
      _selectedCorrectOption = 0;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت إضافة السؤال بنجاح')),
    );
  }

  void _saveQuiz() {
    if (_formKey.currentState!.validate()) {
      if (_quizTitleController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى إدخال عنوان المسابقة')),
        );
        return;
      }

      if (_questions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى إضافة سؤال واحد على الأقل')),
        );
        return;
      }

      // Create the quiz
      final quiz = Quiz(
        title: _quizTitleController.text,
        questions: _questions,
      );

      // Here you would typically save the quiz to your database or state management
      // For now we'll just show a success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'تم حفظ المسابقة "${quiz.title}" بنجاح مع ${quiz.questions.length} أسئلة'),
          backgroundColor: AppColors.bg(Colors.green),
        ),
      );

      // Reset the form
      setState(() {
        _quizTitleController.clear();
        _questions.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إنشاء مسابقة جديدة'),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            // Quiz Title
            TextFormField(
              controller: _quizTitleController,
              decoration: const InputDecoration(
                labelText: 'عنوان المسابقة',
                border: OutlineInputBorder(),
                hintText: 'أدخل عنوان المسابقة هنا',
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'يرجى إدخال عنوان المسابقة';
                }
                return null;
              },
              textAlign: TextAlign.right,
            ),

            const SizedBox(height: 20),

            // Questions List
            if (_questions.isNotEmpty) ...[
              const Text(
                'الأسئلة المضافة:',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.right,
              ),
              const SizedBox(height: 10),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _questions.length,
                itemBuilder: (context, index) {
                  final question = _questions[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'السؤال ${index + 1}: ${question.questionText}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            textAlign: TextAlign.right,
                          ),
                          const SizedBox(height: 5),
                          ...List.generate(
                            question.options.length,
                            (optionIndex) => Padding(
                              padding: const EdgeInsets.only(left: 16.0),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    question.options[optionIndex],
                                    textAlign: TextAlign.right,
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    optionIndex == question.correctAnswerIndex
                                        ? Icons.check_circle
                                        : Icons.circle_outlined,
                                    color: AppColors.fg(optionIndex ==
                                            question.correctAnswerIndex
                                        ? Colors.green
                                        : Colors.grey),
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          OverflowBar(
                            children: [
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _questions.removeAt(index);
                                  });
                                },
                                child: const Text('حذف السؤال'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Divider(thickness: 2),
            ],

            const SizedBox(height: 10),

            // Add New Question
            const Text(
              'إضافة سؤال جديد:',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.right,
            ),

            const SizedBox(height: 10),

            // Question Text
            TextFormField(
              controller: _questionTextController,
              decoration: const InputDecoration(
                labelText: 'نص السؤال',
                border: OutlineInputBorder(),
                hintText: 'أدخل نص السؤال هنا',
              ),
              maxLines: 2,
              textAlign: TextAlign.right,
            ),

            const SizedBox(height: 20),

            // Options
            const Text(
              'خيارات الإجابة:',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.right,
            ),

            const SizedBox(height: 10),

            ...List.generate(
              4,
              (index) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Radio<int>(
                      value: index,
                      groupValue: _selectedCorrectOption,
                      onChanged: (value) {
                        setState(() {
                          _selectedCorrectOption = value!;
                        });
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _optionControllers[index],
                        decoration: InputDecoration(
                          labelText: 'الخيار ${index + 1}',
                          border: const OutlineInputBorder(),
                          hintText: 'أدخل الخيار ${index + 1}',
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ElevatedButton.icon(
                  onPressed: _addQuestion,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة السؤال'),
                ),
                ElevatedButton.icon(
                  onPressed: _saveQuiz,
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ المسابقة'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.bg(Colors.green),
                    foregroundColor: AppColors.fg(Colors.white),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
