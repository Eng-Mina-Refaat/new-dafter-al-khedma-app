import 'dart:io';
import 'package:absence_management/data/models/class_model.dart';
import 'package:absence_management/data/models/student_model.dart';
import 'package:absence_management/data/services/xlsx_writer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class MeetingExportService {
  Future<void> exportMeeting({
    required List<ClassModel> classes,
    required Map<String, List<StudentModel>> studentsByClass,
  }) async {
    final rows = <List<String>>[[
      'الكنيسة', 'الفصل', 'اسم المخدوم', 'كود المخدوم', 'الهاتف',
      'تاريخ الميلاد', 'النقاط', 'عدد أيام الحضور', 'عدد التحذيرات',
      'تفاصيل الحضور', 'أسباب التحذيرات', 'ملاحظات'
    ]];
    for (final c in classes) {
      for (final s in studentsByClass[c.id] ?? const <StudentModel>[]) {
        final summary = s.attendance.entries.where((e) => e.value.values.any((v) => v)).map((e) =>
          '${e.key}: ${e.value.entries.where((x) => x.value).map((x) => x.key).join('، ')}').join(' | ');
        rows.add([
          c.churchName, c.shortName.isEmpty ? c.className : c.shortName,
          s.name, s.code, s.phone,
          '${s.birthDate.year.toString().padLeft(4, '0')}-${s.birthDate.month.toString().padLeft(2, '0')}-${s.birthDate.day.toString().padLeft(2, '0')}',
          '${s.points}', '${s.attendance.values.where((m) => m.values.any((v) => v)).length}',
          '${s.warningsCount}', summary,
          s.warningsList().map((w) => '${w.date} ${w.option}: ${w.reason.isEmpty ? '-' : w.reason}').join(' | '),
          s.details,
        ]);
      }
    }
    final bytes = XlsxWriter.build(rows, sheetName: 'بيانات الاجتماع');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/meeting_students_${DateTime.now().millisecondsSinceEpoch}.xlsx');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path,
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      name: 'meeting_students.xlsx')], subject: 'تصدير مخدومين الاجتماع', text: 'بيانات المخدومين وتفاصيل الحضور والتحذيرات');
  }
}
