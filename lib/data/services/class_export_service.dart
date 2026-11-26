import 'dart:io';

import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/services/xlsx_writer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ClassExportService {
  Future<void> exportClassStudents({
    required ClassModel classInfo,
    required List<StudentModel> students,
  }) async {
    final rows = <List<String>>[
      [
        'اسم الكنيسة',
        'الاجتماع',
        'الفصل',
        'اسم المخدوم',
        'كود المخدوم',
        'رقم الهاتف',
        'تاريخ الميلاد',
        'النقاط',
        'عدد الاجتماعات المسجلة',
        'عدد التحذيرات',
        'الاختيارات المسجلة',
        'أسباب التحذيرات',
        'ملاحظات',
      ],
    ];

    for (final student in students) {
      final attendanceSummary = student.attendance.entries
          .where((meeting) => meeting.value.values.any((selected) => selected))
          .map((meeting) {
        final selected = meeting.value.entries
            .where((entry) => entry.value)
            .map((entry) => entry.key)
            .join(' - ');
        return '${meeting.key}: $selected';
      }).join(' | ');

      final warningCount = student.attendance.values
          .expand((options) => options.entries)
          .where((entry) => entry.value && StudentModel.isWarningOption(entry.key))
          .length;

      rows.add([
        classInfo.churchName,
        classInfo.className,
        classInfo.shortName,
        student.name,
        student.code,
        student.phone,
        '${student.birthDate.year.toString().padLeft(4, '0')}-${student.birthDate.month.toString().padLeft(2, '0')}-${student.birthDate.day.toString().padLeft(2, '0')}',
        student.points.toString(),
        student.attendance.values.where((m) => m.values.any((v) => v)).length.toString(),
        warningCount.toString(),
        attendanceSummary,
        student
            .warningsList()
            .map((w) => '${w.date} ${w.option}: ${w.reason.isEmpty ? '-' : w.reason}')
            .join(' | '),
        student.details,
      ]);
    }

    final bytes = XlsxWriter.build(rows, sheetName: classInfo.shortName);
    final directory = await getTemporaryDirectory();
    final safeName = '${classInfo.shortName.isEmpty ? classInfo.className : classInfo.shortName}_${DateTime.now().millisecondsSinceEpoch}'
        .replaceAll(RegExp(r'[^\w\u0600-\u06FF-]'), '_');
    final file = File('${directory.path}/$safeName.xlsx');
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [
        XFile(file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: '$safeName.xlsx')
      ],
      subject: 'بيانات فصل ${classInfo.shortName}',
      text: 'تقرير بيانات المخدومين - ${classInfo.churchName} - ${classInfo.className} - ${classInfo.shortName}',
    );
  }
}
