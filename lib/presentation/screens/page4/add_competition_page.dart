// import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
// import 'package:absence_management/data/models/competition_model.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'package:firebase_auth/firebase_auth.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_bloc/flutter_bloc.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';

// class AddCompetitionPage extends StatefulWidget {
//   final String classId;
//   final CompetitionModel? competition;
//   const AddCompetitionPage({
//     super.key,
//     required this.classId,
//     this.competition,
//   });

//   @override
//   State<AddCompetitionPage> createState() => _AddCompetitionPageState();
// }

// class _AddCompetitionPageState extends State<AddCompetitionPage> {
//   final _formKey = GlobalKey<FormState>();
//   final TextEditingController _quizTitleController = TextEditingController();
//   final List<QuestionModel> _questions = [];

//   final TextEditingController _questionTextController = TextEditingController();
//   final List<TextEditingController> _optionControllers =
//       List.generate(4, (_) => TextEditingController());
//   int _selectedCorrectOption = 0;

//   @override
//   void initState() {
//     super.initState();
//     // إذا كان هناك مسابقة موجودة، قم بتعبئة الحقول بالبيانات الموجودة
//     if (widget.competition != null) {
//       _quizTitleController.text = widget.competition!.title;
//       _questions.addAll(widget.competition!.questions);
//     }
//   }

//   @override
//   void dispose() {
//     _quizTitleController.dispose();
//     _questionTextController.dispose();
//     for (var controller in _optionControllers) {
//       controller.dispose();
//     }
//     super.dispose();
//   }

//   void _addQuestion() {
//     if (_questionTextController.text.isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(content: Text('يرجى إدخال نص السؤال')),
//       );
//       return;
//     }

//     // Check if at least two options are filled
//     int filledOptions = 0;
//     for (var controller in _optionControllers) {
//       if (controller.text.isNotEmpty) filledOptions++;
//     }

//     if (filledOptions < 2) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(content: Text('يرجى إدخال خيارين على الأقل')),
//       );
//       return;
//     }

//     // Create list of non-empty options
//     List<String> options = [];
//     for (var controller in _optionControllers) {
//       if (controller.text.isNotEmpty) {
//         options.add(controller.text);
//       }
//     }

//     // Ensure correct answer index is valid
//     int correctIndex = _selectedCorrectOption;
//     if (correctIndex >= options.length) {
//       correctIndex = 0;
//     }

//     // Add the question
//     setState(() {
//       _questions.add(
//         QuestionModel(
//           question: _questionTextController.text,
//           options: options,
//           correctAnswer: correctIndex,
//         ),
//       );

//       // Reset fields for next question
//       _questionTextController.clear();
//       for (var controller in _optionControllers) {
//         controller.clear();
//       }
//       _selectedCorrectOption = 0;
//     });

//     ScaffoldMessenger.of(context).showSnackBar(
//       const SnackBar(content: Text('تمت إضافة السؤال بنجاح')),
//     );
//   }

//   void _saveQuiz() async {
//     if (_formKey.currentState!.validate()) {
//       if (_quizTitleController.text.isEmpty) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           const SnackBar(content: Text('يرجى إدخال عنوان المسابقة')),
//         );
//         return;
//       }

//       if (_questions.isEmpty) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           const SnackBar(content: Text('يرجى إضافة سؤال واحد على الأقل')),
//         );
//         return;
//       }

//       final user = FirebaseAuth.instance.currentUser;
//       final userDoc = await FirebaseFirestore.instance
//           .collection('users')
//           .doc(user!.uid)
//           .get();

//       final userName =
//           userDoc.data()?['name'] ?? user.email ?? 'مستخدم غير معروف';
//       final quiz = CompetitionModel(
//         id: '',
//         classId: widget.classId,
//         createdAt: DateTime.now(),
//         createdBy: userName,
//         title: _quizTitleController.text,
//         questions: _questions,
//       );

//       context.read<CompetitionCubit>().addQuiz(widget.classId, quiz);

//       // عرض رسالة نجاح
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(
//               'تم حفظ المسابقة "${quiz.title}" بنجاح مع ${quiz.questions.length} أسئلة'),
//           backgroundColor: Colors.green,
//         ),
//       );

//       Navigator.pop(context);

//       // العودة إلى الصفحة السابقة
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xFF7552C8),
//       appBar: AppBar(
//         backgroundColor: const Color(0xFF7552C8),
//         title: Text(
//           widget.competition != null ? 'تعديل المسابقة' : 'إنشاء مسابقة جديدة',
//           style: const TextStyle(color: Colors.white),
//         ),
//         centerTitle: true,
//         iconTheme: const IconThemeData(color: Colors.white),
//       ),
//       body: Container(
//         decoration: const BoxDecoration(
//           borderRadius: BorderRadius.only(
//             topLeft: Radius.circular(30),
//             topRight: Radius.circular(30),
//           ),
//         ),
//         child: Form(
//           key: _formKey,
//           child: ListView(
//             padding: const EdgeInsets.all(16.0),
//             children: [
//               // Quiz Title
//               Padding(
//                 padding: const EdgeInsets.all(12.0),
//                 child: TextFormField(
//                   controller: _quizTitleController,
//                   decoration: const InputDecoration(
//                     fillColor: Colors.white,
//                     filled: true,
//                     labelText: 'عنوان المسابقة',
//                     border: OutlineInputBorder(
//                         borderRadius: BorderRadius.all(Radius.circular(15))),
//                     hintText: 'أدخل عنوان المسابقة هنا',
//                     prefixIcon: Icon(Icons.title),
//                   ),
//                   validator: (value) {
//                     if (value == null || value.isEmpty) {
//                       return 'يرجى إدخال عنوان المسابقة';
//                     }
//                     return null;
//                   },
//                   textAlign: TextAlign.right,
//                 ),
//               ),

//               const SizedBox(height: 20),

//               // Questions List
//               if (_questions.isNotEmpty) ...[
//                 Card(
//                   elevation: 2,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(15),
//                   ),
//                   child: Padding(
//                     padding: const EdgeInsets.all(16.0),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.end,
//                       children: [
//                         const Text(
//                           'الأسئلة المضافة:',
//                           style: TextStyle(
//                             fontSize: 18,
//                             fontWeight: FontWeight.bold,
//                           ),
//                           textAlign: TextAlign.right,
//                         ),
//                         const SizedBox(height: 10),
//                         ListView.builder(
//                           shrinkWrap: true,
//                           physics: const NeverScrollableScrollPhysics(),
//                           itemCount: _questions.length,
//                           itemBuilder: (context, index) {
//                             final question = _questions[index];
//                             return Card(
//                               margin: const EdgeInsets.only(bottom: 10),
//                               color: Colors.grey[50],
//                               child: Padding(
//                                 padding: const EdgeInsets.all(8.0),
//                                 child: Column(
//                                   crossAxisAlignment: CrossAxisAlignment.end,
//                                   children: [
//                                     Row(
//                                       mainAxisAlignment:
//                                           MainAxisAlignment.spaceBetween,
//                                       children: [
//                                         IconButton(
//                                           icon: const Icon(Icons.delete,
//                                               color: Colors.red),
//                                           onPressed: () {
//                                             setState(() {
//                                               _questions.removeAt(index);
//                                             });
//                                           },
//                                         ),
//                                         Expanded(
//                                           child: Text(
//                                             'السؤال ${index + 1}: ${question.question}',
//                                             style: const TextStyle(
//                                                 fontWeight: FontWeight.bold),
//                                             textAlign: TextAlign.right,
//                                           ),
//                                         ),
//                                       ],
//                                     ),
//                                     const Divider(),
//                                     ...List.generate(
//                                       question.options.length,
//                                       (optionIndex) => Padding(
//                                         padding:
//                                             const EdgeInsets.only(bottom: 5.0),
//                                         child: Row(
//                                           mainAxisAlignment:
//                                               MainAxisAlignment.end,
//                                           children: [
//                                             Text(
//                                               question.options[optionIndex],
//                                               textAlign: TextAlign.right,
//                                             ),
//                                             const SizedBox(width: 8),
//                                             Icon(
//                                               optionIndex ==
//                                                       question.correctAnswer
//                                                   ? Icons.check_circle
//                                                   : Icons.circle_outlined,
//                                               color: optionIndex ==
//                                                       question.correctAnswer
//                                                   ? Colors.green
//                                                   : Colors.grey,
//                                               size: 16,
//                                             ),
//                                           ],
//                                         ),
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                             );
//                           },
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//                 const Divider(thickness: 2),
//               ],

//               const SizedBox(height: 10),

//               // Add New Question
//               Card(
//                 elevation: 3,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(15),
//                 ),
//                 child: Padding(
//                   padding: const EdgeInsets.all(16.0),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.end,
//                     children: [
//                       const Text(
//                         'إضافة سؤال جديد:',
//                         style: TextStyle(
//                           fontSize: 18,
//                           fontWeight: FontWeight.bold,
//                         ),
//                         textAlign: TextAlign.right,
//                       ),

//                       const SizedBox(height: 15),

//                       // Question Text
//                       TextFormField(
//                         controller: _questionTextController,
//                         decoration: const InputDecoration(
//                           labelText: 'نص السؤال',
//                           border: OutlineInputBorder(
//                               borderRadius:
//                                   BorderRadius.all(Radius.circular(15))),
//                           hintText: 'أدخل نص السؤال هنا',
//                           prefixIcon: Icon(Icons.help_outline),
//                         ),
//                         maxLines: 2,
//                         textAlign: TextAlign.right,
//                       ),

//                       const SizedBox(height: 20),

//                       // Options
//                       const Text(
//                         'خيارات الإجابة:',
//                         style: TextStyle(
//                           fontSize: 16,
//                           fontWeight: FontWeight.bold,
//                         ),
//                         textAlign: TextAlign.right,
//                       ),

//                       const SizedBox(height: 10),

//                       ...List.generate(
//                         4,
//                         (index) => Padding(
//                           padding: const EdgeInsets.only(bottom: 10),
//                           child: Row(
//                             children: [
//                               Radio<int>(
//                                 value: index,
//                                 groupValue: _selectedCorrectOption,
//                                 activeColor: Colors.purple,
//                                 onChanged: (value) {
//                                   setState(() {
//                                     _selectedCorrectOption = value!;
//                                   });
//                                 },
//                               ),
//                               const SizedBox(width: 10),
//                               Expanded(
//                                 child: TextFormField(
//                                   controller: _optionControllers[index],
//                                   decoration: InputDecoration(
//                                     labelText: 'الخيار ${index + 1}',
//                                     border: const OutlineInputBorder(
//                                         borderRadius: BorderRadius.all(
//                                             Radius.circular(15))),
//                                     hintText: 'أدخل الخيار ${index + 1}',
//                                     prefixIcon: Icon(
//                                       _selectedCorrectOption == index
//                                           ? Icons.check_circle
//                                           : Icons.radio_button_unchecked,
//                                       color: _selectedCorrectOption == index
//                                           ? Colors.green
//                                           : Colors.grey,
//                                     ),
//                                   ),
//                                   textAlign: TextAlign.right,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ),

//                       const SizedBox(height: 15),

//                       Center(
//                         child: ElevatedButton(
//                           onPressed: _addQuestion,
//                           style: ElevatedButton.styleFrom(
//                             backgroundColor: Colors.blueAccent,
//                             textStyle: TextStyle(
//                                 fontSize: 14.sp, fontWeight: FontWeight.bold),
//                             foregroundColor: Colors.white,
//                             padding: const EdgeInsets.symmetric(
//                                 horizontal: 20, vertical: 12),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(10),
//                             ),
//                           ),
//                           child: Text('إضافة السؤال'),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ),

//               const SizedBox(height: 20),

//               Padding(
//                 padding: EdgeInsets.symmetric(horizontal: 15.r),
//                 child: ElevatedButton(
//                   onPressed: _saveQuiz,
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: Colors.white,
//                     foregroundColor: Colors.black,
//                     textStyle:
//                         TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
//                     padding: EdgeInsets.symmetric(vertical: 10.r),
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(10.r),
//                     ),
//                   ),
//                   child: const Text('حفظ المسابقة'),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }

// ignore_for_file: use_build_context_synchronously

import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/business_logic/competition_cubit/competition_cubit.dart';
import 'package:absence_management/data/models/competition_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class AddCompetitionPage extends StatefulWidget {
  final String classId;
  final CompetitionModel? competition;
  const AddCompetitionPage({
    super.key,
    required this.classId,
    this.competition,
  });

  @override
  State<AddCompetitionPage> createState() => _AddCompetitionPageState();
}

class _AddCompetitionPageState extends State<AddCompetitionPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _quizTitleController = TextEditingController();
  final TextEditingController _quizTimerController = TextEditingController();
  final List<QuestionModel> _questions = [];

  final TextEditingController _questionTextController = TextEditingController();
  final List<TextEditingController> _optionControllers =
      List.generate(4, (_) => TextEditingController());
  int _selectedCorrectOption = 0;

  @override
  void initState() {
    super.initState();
    // إذا كان هناك مسابقة موجودة، قم بتعبئة الحقول بالبيانات الموجودة
    if (widget.competition != null) {
      _quizTitleController.text = widget.competition!.title;
      if (widget.competition!.timer > 0) {
        _quizTimerController.text = widget.competition!.timer.toString();
      }
      _questions.addAll(widget.competition!.questions);
    }
  }

  @override
  void dispose() {
    _quizTitleController.dispose();
    _quizTimerController.dispose();
    _questionTextController.dispose();
    for (var controller in _optionControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  // دالة بناء الخيارات مع التحسينات الجديدة
  Widget _buildOptionInput(int index) {
    return Container(
      margin: EdgeInsets.only(bottom: 8.r),
      decoration: BoxDecoration(
        color: AppColors.bg(_selectedCorrectOption == index
            ? const Color.fromARGB(31, 76, 175, 79)
            : Colors.white),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: AppColors.line(_selectedCorrectOption == index
              ? Colors.green
              : Colors.grey.shade300),
          width: 1.5.r,
        ),
        boxShadow: _selectedCorrectOption == index
            ? [
                BoxShadow(
                  color: const Color.fromARGB(20, 76, 175, 79),
                  blurRadius: 7.r,
                  offset: const Offset(0, 4),
                )
              ]
            : null,
      ),
      child: Row(
        children: [
          Radio<int>(
            value: index,
            groupValue: _selectedCorrectOption,
            activeColor: Colors.green,
            onChanged: (value) {
              setState(() {
                _selectedCorrectOption = value!;
              });
            },
          ),
          Expanded(
            child: TextFormField(
              controller: _optionControllers[index],
              decoration: InputDecoration(
                labelText: 'الخيار ${index + 1}',
                labelStyle: TextStyle(
                  color: AppColors.fg(_selectedCorrectOption == index
                      ? Colors.green
                      : Colors.grey),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'أدخل الخيار ${index + 1}',
                hintStyle: TextStyle(color: AppColors.fg(Colors.grey)),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 9.r, vertical: 13.r),
              ),
              style: TextStyle(
                color: AppColors.fg(_selectedCorrectOption == index
                    ? Colors.green.shade700
                    : Colors.black87),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 9.r),
            child: Icon(
              _selectedCorrectOption == index
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color:
                  AppColors.fg(_selectedCorrectOption == index ? Colors.green : Colors.grey),
              size: 22.sp,
            ),
          ),
        ],
      ),
    );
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
        QuestionModel(
          question: _questionTextController.text,
          options: options,
          correctAnswer: correctIndex,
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

  void _saveQuiz() async {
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

      final user = FirebaseAuth.instance.currentUser;
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .get();

      final userName =
          userDoc.data()?['name'] ?? user.email ?? 'مستخدم غير معروف';
      int quizTimer = 0;
      if (_quizTimerController.text.trim().isNotEmpty) {
        quizTimer = int.tryParse(_quizTimerController.text.trim()) ?? 0;
      }
      // (قبل كده المسابقة كانت بتتحفظ بس لو الوقت مكتوب)
      {
        final quiz = CompetitionModel(
          id: '',
          timer: quizTimer,
          classId: widget.classId,
          createdAt: DateTime.now(),
          createdBy: userName,
          createdByUid: user!.uid,
          title: _quizTitleController.text,
          questions: _questions,
        );

        context.read<CompetitionCubit>().addQuiz(widget.classId, quiz);

        // عرض رسالة نجاح
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'تم حفظ المسابقة "${quiz.title}" بنجاح مع ${quiz.questions.length} أسئلة'),
            backgroundColor: AppColors.bg(Colors.green),
          ),
        );

        Navigator.pop(context);
      }
    }
  }

  static const Color _purple = Color(0xFF7552C8);
  static const Color _ink = Color(0xFF302942);
  static const Color _green = Color(0xFF548B2A);

  InputDecoration _fieldDecoration(String label, String hint, IconData icon) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: AppColors.fg(Colors.black54)),
      hintStyle: TextStyle(color: AppColors.fg(Colors.black38)),
      prefixIcon: Icon(icon, color: AppColors.fg(_purple)),
      filled: true,
      fillColor: AppColors.bg(const Color(0xFFF8F7FB)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: AppColors.line(Color(0xFFE8E3F0))),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: AppColors.line(Color(0xFFE8E3F0))),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: AppColors.line(_purple), width: 1.5),
      ),
    );
  }

  Widget _section({required IconData icon, required String title, required Widget child, String? trailing}) {
    return Container(
      margin: EdgeInsets.only(bottom: 14.h),
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: AppColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: AppColors.line(const Color(0xFFECE8F4))),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.03), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: EdgeInsets.all(7.r),
              decoration: BoxDecoration(
                color: AppColors.bg(_purple.withOpacity(.10)),
                borderRadius: BorderRadius.circular(11.r),
              ),
              child: Icon(icon, color: AppColors.fg(_purple), size: 18.sp),
            ),
            SizedBox(width: 9.w),
            Expanded(
              child: Text(title,
                  style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.fg(_ink))),
            ),
            if (trailing != null)
              Text(trailing, style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black45))),
          ]),
          SizedBox(height: 14.h),
          child,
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
        title: Text(
          widget.competition != null ? 'تعديل المسابقة' : 'إنشاء مسابقة جديدة',
          style: TextStyle(color: AppColors.fg(Colors.white), fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 28.h),
          children: [
            _section(
              icon: Icons.emoji_events_rounded,
              title: 'بيانات المسابقة',
              child: Column(
                children: [
                  TextFormField(
                    controller: _quizTitleController,
                    style: TextStyle(color: AppColors.fg(_ink), fontWeight: FontWeight.w600),
                    decoration: _fieldDecoration('عنوان المسابقة', 'أدخل عنوان المسابقة هنا', Icons.title_rounded),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'يرجى إدخال عنوان المسابقة';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 12.h),
                  TextFormField(
                    controller: _quizTimerController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: AppColors.fg(_ink), fontWeight: FontWeight.w600),
                    decoration: _fieldDecoration('وقت المسابقة بالدقيقة', 'مثال: 10', Icons.timer_outlined),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'يرجى إدخال وقت المسابقة';
                      }
                      final int? minutes = int.tryParse(value);
                      if (minutes == null || minutes <= 0) {
                        return 'يرجى إدخال رقم صحيح أكبر من 0';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
            if (_questions.isNotEmpty)
              _section(
                icon: Icons.list_alt_rounded,
                title: 'الأسئلة المضافة',
                trailing: '${_questions.length} سؤال',
                child: Column(
                  children: List.generate(_questions.length, (index) {
                    final question = _questions[index];
                    return Container(
                      margin: EdgeInsets.only(bottom: 10.h),
                      padding: EdgeInsets.all(12.r),
                      decoration: BoxDecoration(
                        color: AppColors.bg(const Color(0xFFF8F6FB)),
                        borderRadius: BorderRadius.circular(15.r),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 13.r,
                                backgroundColor: AppColors.bg(_purple),
                                child: Text('${index + 1}',
                                    style: TextStyle(color: AppColors.fg(Colors.white), fontSize: 11.sp, fontWeight: FontWeight.bold)),
                              ),
                              SizedBox(width: 9.w),
                              Expanded(
                                child: Text(question.question,
                                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(_ink), fontSize: 14.sp)),
                              ),
                              IconButton(
                                tooltip: 'حذف السؤال',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
                                onPressed: () => setState(() => _questions.removeAt(index)),
                              ),
                            ],
                          ),
                          SizedBox(height: 6.h),
                          ...List.generate(question.options.length, (optionIndex) {
                            final correct = optionIndex == question.correctAnswer;
                            return Padding(
                              padding: EdgeInsets.only(bottom: 4.h),
                              child: Row(children: [
                                Icon(correct ? Icons.check_circle_rounded : Icons.circle_outlined,
                                    color: AppColors.fg(correct ? _green : Colors.black26), size: 16.sp),
                                SizedBox(width: 7.w),
                                Expanded(
                                  child: Text(question.options[optionIndex],
                                      style: TextStyle(
                                        color: AppColors.fg(correct ? _green : Colors.black87),
                                        fontWeight: correct ? FontWeight.bold : FontWeight.normal,
                                        fontSize: 13.sp,
                                      )),
                                ),
                              ]),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            _section(
              icon: Icons.add_comment_rounded,
              title: 'إضافة سؤال جديد',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _questionTextController,
                    style: TextStyle(color: AppColors.fg(_ink), fontWeight: FontWeight.w600),
                    decoration: _fieldDecoration('نص السؤال', 'أدخل نص السؤال هنا', Icons.help_outline_rounded),
                    maxLines: 2,
                    minLines: 1,
                  ),
                  SizedBox(height: 16.h),
                  Text('خيارات الإجابة (اختار الإجابة الصحيحة)',
                      style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold, color: AppColors.fg(Colors.black54))),
                  SizedBox(height: 9.h),
                  ...List.generate(4, _buildOptionInput),
                  SizedBox(height: 8.h),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _addQuestion,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('إضافة السؤال'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.fg(_purple),
                        side: BorderSide(color: AppColors.line(_purple), width: 1.3),
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        textStyle: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 52.h,
              child: ElevatedButton.icon(
                onPressed: _saveQuiz,
                icon: const Icon(Icons.save_rounded),
                label: const Text('حفظ المسابقة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.bg(const Color(0xFF82AD2E)),
                  foregroundColor: AppColors.fg(Colors.white),
                  textStyle: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15.r)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
