import 'dart:io';
import 'package:absence_management/data/services/xlsx_writer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// تصدير أي مجموعة أوراق (تقارير / مقارنات / إحصائيات) كملف Excel ومشاركته.
class ReportExportService {
  static Future<void> shareSheets({
    required List<XlsxSheet> sheets,
    required String fileName,
    required String subject,
  }) async {
    final bytes = XlsxWriter.buildMulti(sheets);
    final dir = await getTemporaryDirectory();
    final safe = fileName.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
    final file = File(
        '${dir.path}/${safe}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [
        XFile(file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: '$safe.xlsx')
      ],
      subject: subject,
    );
  }
}
