import 'package:absence_management/core/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:absence_management/business_logic/student_cubit/student_cubit.dart';
import 'package:intl/intl.dart';

class AddEditStudentsScreen extends StatefulWidget {
  final String classId;
  final StudentModel? studentToEdit;

  const AddEditStudentsScreen(
      {super.key, required this.classId, this.studentToEdit});

  @override
  AddEditStudentsScreenState createState() => AddEditStudentsScreenState();
}

class AddEditStudentsScreenState extends State<AddEditStudentsScreen> {
  List<StudentModel> students = [];
  bool isEditMode = false;

  @override
  void initState() {
    super.initState();
    // إذا كان هناك مخدوم للتعديل، نضيفه للقائمة
    if (widget.studentToEdit != null) {
      students.add(widget.studentToEdit!);
      isEditMode = true;
    } else if (students.isEmpty) {
      // إضافة مخدوم واحد افتراضي عند البداية في حالة الإضافة
      addStudentField();
    }
  }

  void addStudentField() {
    setState(() {
      students.add(StudentModel(
        id: '',
        name: '',
        phone: '',
        details: '',
        birthDate: DateTime.now(),
        classId: widget.classId,
        code: '',
        attendance: {},
        points: 0,
      ));
    });
  }

  void updateStudent(int index, StudentModel updatedStudent) {
    setState(() {
      students[index] = updatedStudent;
    });
  }

  void removeStudentField(int index) {
    if (students.length > 1) {
      setState(() {
        students.removeAt(index);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚠️ يجب إبقاء مخدوم واحد على الأقل'),
          backgroundColor: AppColors.bg(Colors.amber),
        ),
      );
    }
  }

  void submitStudents() {
    // التحقق من اكتمال البيانات
    bool isValid = students.every((student) => student.name.isNotEmpty);

    if (students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚠️ يجب إضافة مخدوم واحد على الأقل'),
          backgroundColor: AppColors.bg(Colors.red),
        ),
      );
      return;
    }

    if (!isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚠️ يرجى التأكد من إدخال الاسم '),
          backgroundColor: AppColors.bg(Colors.red),
        ),
      );
      return;
    }

    // التحقق من وضع الإضافة أو التعديل
    if (isEditMode) {
      // تحديث المخدوم
      context
          .read<StudentCubit>()
          .updateStudent(widget.classId, students.first);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ تم تحديث المخدوم بنجاح'),
          backgroundColor: AppColors.bg(Color(0xFF82ad2e)),
        ),
      );
    } else {
      // إضافة مخدومين جدد
      context.read<StudentCubit>().addStudents(widget.classId, students);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ تم إضافة ${students.length} مخدوم بنجاح'),
          backgroundColor: AppColors.bg(Color(0xFF82ad2e)),
        ),
      );
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(const Color(0xFFF6F5FA)),
      appBar: AppBar(
        backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
        centerTitle: true,
        elevation: 2,
        foregroundColor: AppColors.fg(Colors.white),
        title: Text(
          isEditMode ? 'تعديل المخدوم' : 'إضافة مخدومين',
          style: TextStyle(
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      // زر الحفظ ثابت تحت الشاشة لوحده، وزر "إضافة مخدوم آخر" في آخر القائمة
      // علشان الاتنين ميتلخبطوش مع بعض.
      body: students.isEmpty
          ? Center(
              child: Text(
                'مفيش مخدومين للإضافة',
                style: TextStyle(color: AppColors.fg(Colors.black54), fontSize: 16.sp),
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(16.r, 16.r, 16.r, 24.r),
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: students.length + (isEditMode ? 0 : 1),
              itemBuilder: (context, index) {
                if (index == students.length) {
                  return Padding(
                    padding: EdgeInsets.only(top: 4.h),
                    child: OutlinedButton.icon(
                      onPressed: addStudentField,
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('إضافة مخدوم آخر'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.fg(const Color(0xFF7552C8)),
                        side: BorderSide(
                            color: AppColors.line(Color(0xFFB8A8E0)), width: 1.4),
                        padding: EdgeInsets.symmetric(vertical: 14.h),
                        textStyle: TextStyle(
                            fontSize: 14.sp, fontWeight: FontWeight.bold),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                    ),
                  );
                }
                return Padding(
                  padding: EdgeInsets.only(bottom: 12.h),
                  child: StudentInputField(
                    student: students[index],
                    onUpdate: (updatedStudent) =>
                        updateStudent(index, updatedStudent),
                    onRemove: () => removeStudentField(index),
                    isEditMode: isEditMode,
                    studentNumber: index + 1,
                    totalStudents: students.length,
                  ),
                );
              },
            ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 10.h),
        decoration: BoxDecoration(
          color: AppColors.bg(Colors.white),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.08),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            width: double.infinity,
            height: 50.h,
            child: ElevatedButton.icon(
              onPressed: submitStudents,
              icon: Icon(isEditMode ? Icons.update : Icons.save_rounded),
              label: Text(isEditMode
                  ? 'تحديث المخدوم'
                  : (students.length > 1
                      ? 'حفظ ${students.length} مخدومين'
                      : 'حفظ المخدوم')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.bg(const Color(0xFF82AD2E)),
                foregroundColor: AppColors.fg(Colors.white),
                textStyle:
                    TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                elevation: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StudentInputField extends StatefulWidget {
  final StudentModel student;
  final Function(StudentModel) onUpdate;
  final VoidCallback onRemove;
  final bool isEditMode;
  final int studentNumber;
  final int totalStudents;

  const StudentInputField({
    super.key,
    required this.student,
    required this.onUpdate,
    required this.onRemove,
    this.isEditMode = false,
    this.studentNumber = 1,
    this.totalStudents = 1,
  });

  @override
  State<StudentInputField> createState() => _StudentInputFieldState();
}

class _StudentInputFieldState extends State<StudentInputField> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController nameController;
  late TextEditingController phoneController;
  late TextEditingController detailsController;
  late TextEditingController birthDateController;
  bool isExpanded = true;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.student.name);
    phoneController = TextEditingController(text: widget.student.phone);
    detailsController = TextEditingController(text: widget.student.details);
    birthDateController = TextEditingController(
        text: DateFormat('dd/MM/yyyy').format(widget.student.birthDate));
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    detailsController.dispose();
    birthDateController.dispose();
    super.dispose();
  }

  void _updateName(String value) {
    nameController.text = value;
    nameController.selection = TextSelection.collapsed(offset: value.length);
    widget.onUpdate(widget.student.copyWith(name: value));
  }

  void _updatePhone(String value) {
    phoneController.text = value;
    phoneController.selection = TextSelection.collapsed(offset: value.length);
    widget.onUpdate(widget.student.copyWith(phone: value));
  }

  void _updateDetails(String value) {
    detailsController.text = value;
    detailsController.selection = TextSelection.collapsed(offset: value.length);
    widget.onUpdate(widget.student.copyWith(details: value));
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: widget.student.birthDate,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF7552C8),
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      widget.onUpdate(widget.student.copyWith(birthDate: picked));
      setState(() {
        birthDateController.text = DateFormat('dd/MM/yyyy').format(picked);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.bg(Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      elevation: 4,
      child: Padding(
        padding: EdgeInsets.all(16.r),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // رأس البطاقة مع رقم المخدوم وخيارات التوسيع/الطي
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.bg(const Color(0xFF7552C8)),
                      foregroundColor: AppColors.fg(Colors.white),
                      radius: 14.r,
                      child: Text(
                        '${widget.studentNumber}',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Text(
                      nameController.text.isNotEmpty
                          ? nameController.text
                          : 'مخدوم جديد',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.fg(Colors.black87),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    if (!widget.isEditMode && widget.totalStudents > 1)
                      IconButton(
                        icon: Icon(Icons.delete, color: AppColors.fg(Colors.red)),
                        onPressed: widget.onRemove,
                        tooltip: 'حذف المخدوم',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        iconSize: 20.sp,
                      ),
                    SizedBox(width: 10.w),
                    IconButton(
                      icon: Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        color: AppColors.fg(Colors.blue),
                      ),
                      onPressed: () {
                        setState(() {
                          isExpanded = !isExpanded;
                        });
                      },
                      tooltip: isExpanded ? 'طي' : 'توسيع',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      iconSize: 20.sp,
                    ),
                  ],
                ),
              ],
            ),

            if (isExpanded) ...[
              Divider(height: 20.h, thickness: 1),
              SizedBox(height: 10.h),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildTextField(
                      controller: nameController,
                      label: 'اسم المخدوم',
                      hint: 'أدخل اسم المخدوم',
                      icon: Icons.person,
                      onChanged: _updateName,
                      isRequired: true,
                    ),
                    SizedBox(height: 15.h),
                    _buildTextField(
                      controller: phoneController,
                      label: 'رقم الهاتف',
                      hint: 'أدخل رقم الهاتف',
                      icon: Icons.phone,
                      onChanged: _updatePhone,
                      keyboardType: TextInputType.phone,
                      maxLength: 11,
                      isRequired: false,
                    ),
                    SizedBox(height: 10.h),
                    _buildTextField(
                      controller: detailsController,
                      label: 'تفاصيل المخدوم',
                      hint: 'أدخل تفاصيل إضافية',
                      icon: Icons.description,
                      onChanged: _updateDetails,
                      maxLines: 2,
                    ),
                    SizedBox(height: 15.h),
                    _buildDateField(
                      context: context,
                      controller: birthDateController,
                      label: 'تاريخ الميلاد',
                      hint: 'أدخل تاريخ الميلاد',
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required Function(String) onChanged,
    TextInputType keyboardType = TextInputType.text,
    int? maxLength,
    int maxLines = 1,
    bool isRequired = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      maxLines: maxLines,
      onChanged: onChanged,
      style: TextStyle(color: AppColors.fg(Colors.black)),
      decoration: InputDecoration(
        fillColor: AppColors.bg(Colors.grey.shade50),
        filled: true,
        labelText: isRequired ? label : label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppColors.fg(const Color(0xFF7552C8))),
        labelStyle: TextStyle(
          color: AppColors.fg(Colors.black87),
          fontWeight: FontWeight.w500,
          fontSize: 14.sp,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
          borderSide: BorderSide(color: AppColors.line(Colors.grey)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
          borderSide: BorderSide(
            color: AppColors.line(Color(0xFF7552C8)),
            width: 2,
          ),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 15.w,
          vertical: maxLines > 1 ? 15.h : 0,
        ),
      ),
    );
  }

  Widget _buildDateField({
    required BuildContext context,
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      onTap: () => _selectDate(context),
      style: TextStyle(color: AppColors.fg(Colors.black)),
      decoration: InputDecoration(
        fillColor: AppColors.bg(Colors.grey.shade50),
        filled: true,
        labelText: label,
        hintText: hint,
        prefixIcon:
            Icon(Icons.cake, color: AppColors.fg(Color(0xFF7552C8))),
        suffixIcon: IconButton(
          icon: Icon(Icons.calendar_today,
              color: AppColors.fg(Color(0xFF7552C8))),
          onPressed: () => _selectDate(context),
        ),
        labelStyle: TextStyle(
          color: AppColors.fg(Colors.black87),
          fontWeight: FontWeight.w500,
          fontSize: 14.sp,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
          borderSide: BorderSide(color: AppColors.line(Colors.grey)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11.r),
          borderSide: BorderSide(
            color: AppColors.line(Color(0xFF7552C8)),
            width: 2,
          ),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 15.w),
      ),
    );
  }
}
