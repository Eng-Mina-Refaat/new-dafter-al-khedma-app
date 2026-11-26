import 'package:absence_management/core/saved_access.dart';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/repo/class_repository.dart';
import 'package:absence_management/data/repo/student_repo.dart';
import 'package:absence_management/presentation/screens/page3/class_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'class_state.dart';

class ClassCubit extends Cubit<ClassState> {
  final ClassRepository repository;

  ClassCubit(this.repository) : super(ClassInitial());

  Future<void> fetchClasses() async {
    emit(ClassLoading());
    try {
      final classes = await repository.fetchClasses();
      emit(ClassLoaded(classes));
    } catch (e) {
      emit(ClassError('حدث خطأ أثناء جلب البيانات'));
    }
  }

  Future<void> updateAdminCode(
      ClassModel classModel, String newAdminCode) async {
    try {
      await repository.updateAdminCode(classModel, newAdminCode);
    } catch (e) {
      emit(ClassError('حدث خطأ أثناء تعديل كود امين الاجتماع'));
    }
  }

  Future<void> updateClassCode(
      ClassModel classModel, String newClassCode) async {
    try {
      await repository.updateClassCode(classModel, newClassCode);
    } catch (e) {
      emit(ClassError('حدث خطأ أثناء تعديل كود امين الاجتماع'));
    }
  }

  Future<List<ClassModel>> fetchClassesByAdminCode(String adminCode) async {
    emit(ClassLoading());
    try {
      final classes = await repository.fetchClassesByAdminCode(adminCode);
      emit(ClassLoaded(classes));
      return classes;
    } catch (e) {
      emit(ClassError('حدث خطأ أثناء جلب البيانات'));
      return [];
    }
  }

  Future<void> addClass(ClassModel classModel) async {
    try {
      await repository.addClass(classModel);
      fetchClasses();
    } catch (e) {
      emit(ClassError('فشل إضافة الفصل'));
    }
  }

  /// حذف الفصل مع كل المخدومين من Firestore ومن Authentication.
  Future<Map<String, int>> deleteClass(String id) async {
    try {
      final result = await StudentRepository().deleteClassWithStudents(id);
      await fetchClasses();
      return result;
    } catch (e) {
      emit(ClassError('فشل حذف الفصل: $e'));
      rethrow;
    }
  }

  Future<bool> checkClassExists(String userId) async {
    final exists = await repository.isClassExists(userId);
    return exists;
  }

  Future<void> checkClassCodeAndNavigate(
      BuildContext context, String classCode) async {
    emit(ClassLoading());
    try {
      final classId = await repository.getClassIdByCode(classCode);

      if (classId != null) {
        await SavedAccess.save(SavedAccessType.classCode, classCode);
        emit(ClassExists());
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => ClassPage(classId: classId),
          ),
        );
      } else {
        emit(ClassNotExists());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('هذا الكود غير موجود، تحقق من الكود.'),
          ),
        );
      }
    } catch (e) {
      emit(ClassError('حدث خطأ: $e'));
    }
  }

  Future<ClassModel?> getClassById(String classId) async {
    return await repository.getClassById(classId);
  }

  Future<String?> getMeetingDay(String classId) async {
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .get();

      if (doc.exists && doc.data() != null) {
        return doc['meetingDay'] as String?;
      }
    } catch (e) {
      emit(ClassError("حدث خطأ أثناء جلب meetingDay: $e"));
    }
    return null;
  }

  Future<List?> getOptions(String classId) async {
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection('classes')
          .doc(classId)
          .get();

      if (doc.exists && doc.data() != null) {
        return doc['attendanceOptions'] as List?;
      }
    } catch (e) {
      emit(ClassError("حدث خطأ أثناء جلب meetingDay: $e"));
    }
    return null;
  }

  Future<bool> isCodeExists(String code) {
    final classCode = repository.isCodeExists(code);
    return classCode;
  }
}
