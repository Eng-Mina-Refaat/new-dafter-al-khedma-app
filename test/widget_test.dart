import 'package:absence_management/core/app_theme.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('student model keeps the student document id and class id separate', () {
    final student = StudentModel.fromMap(
      {
        'name': 'مخدوم تجريبي',
        'classId': 'class-2026',
        'phone': '01000000000',
        'details': '',
        'birthDate': '2010-01-01T00:00:00.000',
        'code': '123456',
        'attendance': <String, dynamic>{},
        'points': 0,
      },
      'student-auth-uid',
    );

    expect(student.id, 'student-auth-uid');
    expect(student.classId, 'class-2026');
  });

  test('application theme uses Material 3 and Tajawal', () {
    expect(AppTheme.light.useMaterial3, isTrue);
    expect(AppTheme.light.fontFamily, 'Tajawal');
  });
}
