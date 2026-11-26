// cubit/student_cubit.dart
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/repo/notification_repo.dart';
import 'package:absence_management/data/repo/student_repo.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'student_state.dart';

class StudentCubit extends Cubit<StudentState> {
  final StudentRepository _repository;
  final NotificationRepository _notificationRepo = NotificationRepository();

  StudentCubit(this._repository) : super(StudentInitial());

  Future<void> getStudents(String classId) async {
    try {
      emit(StudentLoading());
      final students = await _repository.getStudents(classId);
      emit(StudentLoaded(students: students));
    } catch (e) {
      emit(StudentError(message: 'حدث خطأ أثناء جلب البيانات : $e'));
      print('حدث خطأ أثناء جلب البيانات : $e');
    }
  }

  Future<void> addStudents(String classId, List<StudentModel> students) async {
    try {
      await _repository.addMultipleStudents(classId, students);
      getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل في إضافة الطالب: $e'));
    }
  }

  Future<void> deleteStudent(String classId, String studentId) async {
    try {
      // محاولة حذف الطالب من قاعدة البيانات فقط (للحالات التي لا نحتاج فيها لحذف Auth)
      await _repository.deleteStudent(classId, studentId);
      getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل حذف الطالب: $e'));
    }
  }

  /// حذف المخدوم من قاعدة البيانات ومن Authentication.
  /// بترجع رسالة توضح النتيجة.
  Future<String> deleteStudentCompletely(
      String classId, StudentModel student) async {
    try {
      final authDeleted =
          await _repository.deleteStudentCompletely(classId, student);
      await getStudents(classId);
      return authDeleted
          ? 'تم حذف ${student.name} نهائيًا'
          : 'تم حذف ${student.name} من الفصل، لكن تعذر حذف حساب الدخول بتاعه';
    } catch (e) {
      emit(StudentError(message: 'فشل حذف المخدوم: $e'));
      await getStudents(classId);
      return 'فشل حذف المخدوم: $e';
    }
  }

  Future<void> resetClassPoints(String classId) async {
    try {
      await _repository.resetClassPoints(classId);
      await getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل تصفير نقاط الفصل: $e'));
    }
  }

  Future<void> resetStudentPoints(String classId, String studentId,
      {String? studentName}) async {
    try {
      await _repository.resetStudentPoints(classId, studentId,
          studentName: studentName);
      getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل تعديل نقاط الطالب: $e'));
    }
  }

  Future<void> updateAttendance(
    String classId,
    StudentModel student, {
    String? cardName,
    String? date,
    bool? checked,
  }) async {
    try {
      await _repository.updateAttendance(
        classId,
        student.id,
        student.attendance,
        student.points,
        studentName: student.name,
        cardName: cardName,
        date: date,
        checked: checked,
      );

      // إرسال إشعار للمخدوم عند تسجيل كارت جديد
      if (cardName != null && date != null && checked == true) {
        await _notificationRepo.sendToUser(
          userId: student.id,
          title: 'تم تسجيل كارت جديد! 🎉',
          body: 'تم تسجيل كارت "$cardName" لك يوم $date',
          type: 'attendance',
          data: {'classId': classId, 'cardName': cardName, 'date': date},
        );
      }
    } catch (e) {
      emit(StudentError(message: 'فشل تحديث الحضور: $e'));
    }
  }

  Future<void> updateStudent(
    String classId,
    StudentModel student,
  ) async {
    try {
      await _repository.updateStudent(classId, student);
      getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل تحديث الحضور: $e'));
    }
  }

  /// حذف تحذير واحد للمخدوم
  Future<void> deleteWarning(
    String classId,
    String studentId,
    String date,
    String option,
  ) async {
    try {
      await _repository.deleteWarning(classId, studentId, date, option);
      getStudents(classId);
    } catch (e) {
      emit(StudentError(message: 'فشل حذف التحذير: $e'));
    }
  }

  bool isBirthdayNearMeeting(DateTime birthday, DateTime meetingDay) {
    // تعديل عيد الميلاد ليكون في نفس سنة الاجتماع
    DateTime adjustedBirthday =
        DateTime(meetingDay.year, birthday.month, birthday.day);

    // إذا كان عيد الميلاد قد حدث قبل الاجتماع، ضعه للسنة القادمة
    if (adjustedBirthday.isBefore(meetingDay)) {
      adjustedBirthday = adjustedBirthday.add(const Duration(days: 365));
    }

    // حساب تاريخ الاجتماع التالي (بعد 7 أيام من الاجتماع الحالي)
    DateTime nextMeetingDay = meetingDay.add(const Duration(days: 7));

    // التحقق إذا كان عيد الميلاد في نفس يوم الاجتماع أو بين الاجتماع الحالي والاجتماع التالي
    return adjustedBirthday.isAtSameMomentAs(meetingDay) ||
        (adjustedBirthday.isAfter(meetingDay) &&
            adjustedBirthday.isBefore(nextMeetingDay));
  }

  Future<void> transferStudent({
    required StudentModel student,
    required String fromClassId,
    required String toClassId,
  }) async {
    try {
      await _repository.transferStudent(
        student: student,
        fromClassId: fromClassId,
        toClassId: toClassId,
      );
      await getStudents(fromClassId);
    } catch (e) {
      emit(StudentError(message: 'فشل نقل المخدوم: $e'));
      rethrow;
    }
  }

  Future<({List<StudentModel> students, bool hasMore})> getStudentsPage(
    String classId, {
    int limit = 40,
    String? startAfterName,
  }) {
    return _repository.getStudentsPage(
      classId,
      limit: limit,
      startAfterName: startAfterName,
    );
  }

  Future<Map<String, dynamic>> getClassAggregateStats(String classId) {
    return _repository.getClassAggregateStats(classId);
  }

}
