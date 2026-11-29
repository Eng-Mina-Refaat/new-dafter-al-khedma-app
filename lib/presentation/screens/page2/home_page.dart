import 'package:absence_management/core/app_colors.dart';
import 'package:absence_management/data/models/access_models.dart';
import 'package:absence_management/data/repo/access_repository.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/business_logic/user_cubit/user_cubit.dart';
import 'package:absence_management/business_logic/user_cubit/user_state.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:absence_management/business_logic/Class_cubit/class_cubit.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// إضافة فصل جديد جوه اجتماع (أمين الاجتماع أو الأدمن).
/// الكنيسة والاجتماع بيتملوا لوحدهم من [meeting] ومابيتغيروش.
class HomePage extends StatefulWidget {
  final ChurchMeeting meeting;
  const HomePage({super.key, required this.meeting});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController classCodeController = TextEditingController();
  final TextEditingController adminCodeController = TextEditingController();
  final TextEditingController churchNameController = TextEditingController();
  final TextEditingController customMeetingController = TextEditingController();

  /// اختيار "اسم تاني" في قائمة الاجتماعات بيفتح خانة لكتابة اسم مش موجود في القائمة.
  static const String otherMeetingOption = 'اسم تاني (اكتبه بنفسك)';

  final List<String> classNames = [
    'حضانة',
    'ابتدائي',
    'اعدادي',
    'ثانوي',
    'شباب',
    'سيدات',
  ];
  final List<String> classYears = [
    'سنة اولي ',
    'سنة تانية',
    'سنة تالتة',
    'سنة رابعة',
    'سنة خامسة',
    'سنة سادسة'
  ];
  final List<String> classGender = ['اولاد', 'بنات', 'مجمع'];
  final List<String> daysOfWeek = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  String normalizeChurchName(String name) {
    name = name.trim();
    name = name.replaceAll(RegExp(r'[إأآ]'), 'ا');
    name = name.replaceAll(RegExp(r'[ؤ]'), 'و');
    name = name.replaceAll(RegExp(r'[يى]'), 'ي');
    name = name.replaceAll(RegExp(r'[ه]'), 'ة');
    name = name.replaceAll(RegExp(r'[_\-]'), ' ');
    name = name.replaceAll(RegExp(r'\s+'), ' ');
    name = name.toLowerCase();
    return name;
  }

  String? selectedDay;
  String? selectedChurchName;
  String? selectedClassName;
  String? selectedClassYear;
  String? selectedClassGender;
  List<String> userInputs = [];

  /// نقاط كل كارت (اسم الكارت -> النقاط)
  final Map<String, int> cardPoints = {};

  @override
  void dispose() {
    classCodeController.dispose();
    adminCodeController.dispose();
    churchNameController.dispose();
    customMeetingController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    context.read<UserCubit>().loadCurrentUser();
    final m = widget.meeting;
    churchNameController.text = m.churchName;
    adminCodeController.text = m.adminCode;
    if (classNames.contains(m.name.trim())) {
      selectedClassName = m.name.trim();
    } else {
      selectedClassName = otherMeetingOption;
      customMeetingController.text = m.name.trim();
    }
    if (daysOfWeek.contains(m.meetingDay)) selectedDay = m.meetingDay;
  }

  void clearFields() {
    if (!mounted) return;
    setState(() {
      selectedClassName = null;
      customMeetingController.clear();
      selectedClassYear = null;
      selectedDay = null;
      selectedClassGender = null;
      churchNameController.clear();
      classCodeController.clear();
      adminCodeController.clear();
      userInputs.clear();
      cardPoints.clear();
    });
  }

  /// إضافة كارت جديد أو تعديل كارت موجود (الاسم + عدد النقاط).
  Future<void> _showInputDialog({int? editIndex}) async {
    if (!mounted) return;
    final isEdit = editIndex != null;
    final nameController =
        TextEditingController(text: isEdit ? userInputs[editIndex] : '');
    final initialPoints = isEdit
        ? (cardPoints[userInputs[editIndex]] ?? 1).abs()
        : 1;
    final pointsController =
        TextEditingController(text: initialPoints.toString());

    await showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final isWarning =
                StudentModel.isWarningOption(nameController.text.trim());
            return AlertDialog(
              title: Text(isEdit ? 'تعديل الكارت' : 'إضافة كرت جديد'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: !isEdit,
                    onChanged: (_) => setDialogState(() {}),
                    style: TextStyle(color: AppColors.fg(Colors.black87)),
                    decoration: const InputDecoration(
                      labelText: 'اسم الكارت',
                      hintText: 'مثال: حضور، قداس، تحذير',
                      prefixIcon: Icon(Icons.style_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pointsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: AppColors.fg(Colors.black87)),
                    decoration: InputDecoration(
                      labelText: isWarning ? 'عدد النقاط المخصومة' : 'عدد النقاط',
                      helperText: isWarning
                          ? 'كارت التحذير بيخصم النقاط دي من المخدوم'
                          : 'النقاط اللي المخدوم بياخدها لما ياخد الكارت ده',
                      helperStyle: TextStyle(color: AppColors.fg(Colors.black54)),
                      helperMaxLines: 2,
                      prefixIcon: Icon(
                        isWarning ? Icons.remove_circle_outline : Icons.stars_rounded,
                        color: AppColors.fg(isWarning ? Colors.red : const Color(0xFFB7791F)),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    final points = int.tryParse(pointsController.text.trim()) ?? 1;
                    if (name.isEmpty) return;
                    final duplicate = userInputs.asMap().entries.any(
                        (e) => e.value == name && e.key != editIndex);
                    if (duplicate) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('الكارت ده موجود بالفعل')),
                      );
                      return;
                    }
                    if (mounted) {
                      setState(() {
                        if (isEdit) {
                          cardPoints.remove(userInputs[editIndex]);
                          userInputs[editIndex] = name;
                        } else {
                          userInputs.add(name);
                        }
                        cardPoints[name] = StudentModel.isWarningOption(name)
                            ? -points.abs()
                            : points;
                      });
                    }
                    Navigator.pop(dialogContext);
                  },
                  child: Text(isEdit ? 'حفظ' : 'إضافة'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _removeItem(int index) {
    if (!mounted) return;
    setState(() {
      cardPoints.remove(userInputs[index]);
      userInputs.removeAt(index);
    });
  }

  void addClass() async {
    final userCubit = context.read<UserCubit>();
    final currentState = userCubit.state;

    if (currentState is UserLoggedIn) {
      final user = currentState.user;
      String createdByValue = user.id;

      if (churchNameController.text.isNotEmpty &&
          _meetingName.isNotEmpty &&
          classCodeController.text.isNotEmpty) {
        // Class year is optional; set to empty if not selected
        String classYearValue = selectedClassYear ?? '';
        final classGenderValue = selectedClassGender ?? '';
        final meetingName = _meetingName;
        final idParts = [
          normalizeChurchName(churchNameController.text),
          meetingName,
          if (classYearValue.isNotEmpty) classYearValue,
        ];
        final classId =
            '${idParts.join(' - ')}${classGenderValue.isNotEmpty ? ' ($classGenderValue)' : ''}';
        final churchName = normalizeChurchName(churchNameController.text);
        final classModel = ClassModel(
          studentsCount: 0,
          id: classId,
          churchName: churchName,
          className: meetingName,
          classYear: classYearValue,
          classCode: classCodeController.text.trim(),
          adminCode: widget.meeting.adminCode,
          churchId: widget.meeting.churchId,
          createdBy: createdByValue,
          meetingDay: selectedDay ?? 'الجمعة',
          attendanceOptions: List<String>.from(userInputs),
          classGender: classGenderValue,
          cardPoints: {
            for (final option in userInputs)
              option: cardPoints[option] ??
                  StudentModel.optionValue(option),
          },
        );

        final classCubit = context.read<ClassCubit>();
        final access = AccessRepository();
        final exists = await classCubit.checkClassExists(classModel.id);
        final codeExists = await access.isClassCodeTaken(classModel.classCode);

        if (!mounted) return;

        if (exists) {
          _showErrorDialog(
              'الفصل موجود', 'الفصل (${classModel.id}) موجود بالفعل.');
        } else if (codeExists) {
          _showErrorDialog('الكود مستخدم', 'الكود مستخدم مسبقًا يجب تغييره.');
        } else {
          await ClassRepository().addClass(classModel);
          try {
            await access.registerClassCode(
                classModel.classCode, classModel.id, classModel.adminCode);
          } catch (_) {}
          clearFields();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('تمت إضافة الفصل ✅ — ضيف خدامه من «الصلاحيات»')),
            );
            Navigator.of(context).pop(true);
          }
        }
      } else {
        _showErrorMessage(
            'من فضلك املأ الحقول الإجبارية: اسم الكنيسة، اسم الاجتماع، وكود الفصل');
      }
    } else {
      _showErrorMessage('المستخدم غير مسجل الدخول');
    }
  }

  void _showErrorMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void _showErrorDialog(String title, String content) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تم'),
            ),
          ],
        );
      },
    );
  }

  /// اسم الاجتماع النهائي (من القائمة أو المكتوب يدوي).
  String get _meetingName => selectedClassName == otherMeetingOption
      ? customMeetingController.text.trim()
      : (selectedClassName ?? '').trim();

  List<String> _getFilteredYears() {
    if (selectedClassName == 'ابتدائي') {
      return classYears;
    } else if (selectedClassName == 'اعدادي' || selectedClassName == 'ثانوي') {
      return classYears.take(3).toList();
    }
    return classYears;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
        centerTitle: true,
        title: Text('إضافة فصل',
            style: TextStyle(fontSize: 22.sp, color: AppColors.fg(Colors.white))),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(14.0.r),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _meetingInfoCard(),
            SizedBox(height: 15.h),
            _buildDropdown(
                'سنة الفصل (اختياري)',
                selectedClassYear,
                ['اختر السنة', ..._getFilteredYears()],
                (val) => setState(() =>
                    selectedClassYear = val == 'اختر السنة' ? null : val)),
            SizedBox(height: 15.h),
            _buildDropdown(
                'نوع الفصل (اختياري)',
                selectedClassGender,
                ['اختر النوع', ...classGender],
                (val) => setState(() =>
                    selectedClassGender = val == 'اختر النوع' ? null : val)),
            SizedBox(height: 15.h),
            _buildDropdown('اختر يوم الاجتماع', selectedDay, daysOfWeek,
                (val) => setState(() => selectedDay = val)),
            SizedBox(height: 15.h),
            _buildTextField(
              classCodeController,
              'خدام الفصل بيكتبوا الكود ده علشان يبعتوا طلب انضمام، وأمين الاجتماع بيوافق.',
              2,
              'كود الفصل',
            ),
            SizedBox(height: 15.h),
            ElevatedButton(
                onPressed: _showInputDialog,
                child: const Text('إضافة كروت الاجتماع')),
            SizedBox(height: 15.h),
            _buildInputList(),
            if (userInputs.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: 14.0.r),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.bg(const Color(0xFF82ad2e)),
                      foregroundColor: AppColors.fg(Colors.white),
                      padding: EdgeInsets.symmetric(vertical: 10.0.r),
                    ),
                    onPressed: addClass,
                    child: Text('إضافة فصل', style: TextStyle(fontSize: 16.sp)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// الكنيسة والاجتماع (ثابتين — الفصل بيتضاف جوه الاجتماع ده).
  Widget _meetingInfoCard() {
    final m = widget.meeting;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: AppColors.bg(const Color(0xFFEFE9FB)),
        borderRadius: BorderRadius.circular(13.r),
      ),
      child: Row(children: [
        Icon(Icons.account_tree_rounded, color: AppColors.fg(const Color(0xFF7552C8))),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('اجتماع ${m.name}',
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 15.sp, color: AppColors.fg(const Color(0xFF302942)))),
            SizedBox(height: 3.h),
            Text(m.churchName,
                style: TextStyle(fontSize: 12.sp, color: AppColors.fg(Colors.black54))),
          ]),
        ),
      ]),
    );
  }

  Widget _buildDropdown(String label, String? value, List<String> items,
      ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      style: TextStyle(
          fontWeight: FontWeight.bold, color: AppColors.fg(Colors.black), fontSize: 14.sp),
      hint: Text(
        label,
        style: TextStyle(
          color: AppColors.fg(Colors.black),
          fontWeight: FontWeight.bold,
        ),
      ),
      borderRadius: BorderRadius.circular(13.r),
      isExpanded: true,
      menuMaxHeight: 300.h,
      value: value,
      decoration: InputDecoration(
        contentPadding: EdgeInsets.symmetric(
          vertical: 15.r,
          horizontal: 13.r,
        ),
        fillColor: AppColors.bg(Colors.white),
        filled: true,
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: AppColors.line(Colors.white)),
          borderRadius: BorderRadius.circular(11.r),
        ),
        border: OutlineInputBorder(
          borderSide: BorderSide(color: AppColors.line(Colors.white)),
          borderRadius: BorderRadius.circular(11.r),
        ),
      ),
      items: items
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildTextField(TextEditingController controller, String helperText,
      int helperMaxLines, String hintText) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.text,
      style: TextStyle(color: AppColors.fg(Colors.black), fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        fillColor: AppColors.bg(Colors.white),
        filled: true,
        helperStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: AppColors.fg(Colors.black54),
          fontSize: 11.sp,
          height: 1.4,
        ),
        helperMaxLines: helperMaxLines,
        helperText: helperText,
        hintText: hintText,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
        ),
      ),
    );
  }

  Widget _buildInputList() {
    if (userInputs.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(13.r),
          border: Border.all(color: AppColors.line(const Color(0xFFE8E3F0))),
        ),
        child: Text(
          'لسه مفيش كروت. اضغط "إضافة كروت الاجتماع" وحدد اسم الكارت وعدد نقاطه.',
          style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 12.sp, height: 1.5),
        ),
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: userInputs.length,
      itemBuilder: (context, index) {
        final option = userInputs[index];
        final isWarning = StudentModel.isWarningOption(option);
        final value = cardPoints[option] ?? StudentModel.optionValue(option);
        final color = isWarning ? const Color(0xFFC94B55) : const Color(0xFF548B2A);
        return Card(
          color: AppColors.bg(Colors.white),
          elevation: 0,
          margin: EdgeInsets.only(bottom: 8.h),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13.r),
            side: BorderSide(color: AppColors.line(Color(0xFFE8E3F0))),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.bg(color.withOpacity(.12)),
              child: Icon(
                isWarning ? Icons.warning_amber_rounded : Icons.style_rounded,
                color: AppColors.fg(color),
              ),
            ),
            title: Text(option,
                style: TextStyle(
                    color: AppColors.fg(Color(0xFF302942)), fontWeight: FontWeight.bold)),
            subtitle: Text(
              isWarning ? 'يخصم ${value.abs()} نقطة' : '$value نقطة',
              style: TextStyle(color: AppColors.fg(color), fontWeight: FontWeight.w600),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'تعديل',
                  icon: Icon(Icons.edit_rounded, color: AppColors.fg(Color(0xFF7552C8))),
                  onPressed: () => _showInputDialog(editIndex: index),
                ),
                IconButton(
                  tooltip: 'حذف',
                  icon: Icon(Icons.delete_outline_rounded, color: AppColors.fg(Colors.red)),
                  onPressed: () => _removeItem(index),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
