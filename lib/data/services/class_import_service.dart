import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:absence_management/data/models/student_model.dart';
import 'package:file_picker/file_picker.dart';

/// صف واحد مقروء من ملف الاستيراد (قبل ما يتسجل في الفصل).
class ImportedStudentRow {
  final String name;
  final String phone;
  final DateTime? birthDate;
  final String details;

  const ImportedStudentRow({
    required this.name,
    required this.phone,
    required this.birthDate,
    required this.details,
  });
}

class ClassImportResult {
  final String fileName;
  final List<ImportedStudentRow> rows;

  const ClassImportResult(this.fileName, this.rows);
}

/// استيراد بيانات المخدومين من ملف Excel (.xlsx).
///
/// الخدمة دي بتقرأ الملف بس ومبتكتبش أي حاجة في قاعدة البيانات.
/// التسجيل الفعلي بيتم بنفس طريقة "إضافة مخدوم" العادية.
///
/// الأعمدة المدعومة (أول صف عناوين): اسم المخدوم / الاسم، رقم الهاتف،
/// تاريخ الميلاد، ملاحظات. لو مفيش عناوين معروفة، بيتم اعتبار
/// العمود الأول = الاسم، التاني = الهاتف، التالت = تاريخ الميلاد، الرابع = ملاحظات.
/// ملف التصدير اللي بيطلع من زرار "تصدير" ينفع يتستورد زي ما هو.
class ClassImportService {
  Future<ClassImportResult?> pickAndParse() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) throw Exception('تعذر قراءة الملف');

    final ext = (file.extension ?? file.name.split('.').last).toLowerCase();
    if (ext != 'xlsx') {
      throw Exception('من فضلك اختار ملف Excel بصيغة .xlsx');
    }
    final table = _parseXlsx(bytes);
    return ClassImportResult(file.name, _rowsFromTable(table));
  }

  // ---------------------------------------------------------------------------
  // تحويل الجدول لبيانات مخدومين
  // ---------------------------------------------------------------------------

  static String _normalizeHeader(String value) => value
      .trim()
      .replaceAll(RegExp(r'[إأآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ')
      .toLowerCase();

  static int _findColumn(List<String> header, List<String> keys) {
    for (var i = 0; i < header.length; i++) {
      final cell = _normalizeHeader(header[i]);
      if (keys.any((key) => cell.contains(_normalizeHeader(key)))) return i;
    }
    return -1;
  }

  /// عمود الاسم: الأولوية لـ "اسم المخدوم" وبعدين "الاسم"،
  /// مع استبعاد أعمدة زي "اسم الكنيسة".
  static int _findNameColumn(List<String> header) {
    final normalized = header.map(_normalizeHeader).toList();
    final church = _normalizeHeader('الكنيسة');
    final exact = {_normalizeHeader('الاسم'), _normalizeHeader('اسم'), 'name', 'student name'};
    var index = normalized.indexWhere((h) => h.contains(_normalizeHeader('اسم المخدوم')));
    if (index != -1) return index;
    index = normalized.indexWhere(exact.contains);
    if (index != -1) return index;
    return normalized.indexWhere((h) => h.contains(_normalizeHeader('اسم')) && !h.contains(church));
  }

  List<ImportedStudentRow> _rowsFromTable(List<List<String>> table) {
    final rows = table
        .where((row) => row.any((cell) => cell.trim().isNotEmpty))
        .toList();
    if (rows.isEmpty) return [];

    final header = rows.first;
    final nameCol = _findNameColumn(header);
    final phoneCol = _findColumn(header, ['رقم الهاتف', 'الهاتف', 'التليفون', 'تليفون', 'موبايل', 'phone', 'mobile']);
    final birthCol = _findColumn(header, ['تاريخ الميلاد', 'الميلاد', 'birth']);
    final notesCol = _findColumn(header, ['ملاحظات', 'التفاصيل', 'تفاصيل', 'notes', 'details']);

    final hasHeader = nameCol != -1;
    final dataRows = hasHeader ? rows.skip(1) : rows;
    final nIdx = hasHeader ? nameCol : 0;
    final pIdx = hasHeader ? phoneCol : 1;
    final bIdx = hasHeader ? birthCol : 2;
    final dIdx = hasHeader ? notesCol : 3;

    String cell(List<String> row, int index) =>
        (index >= 0 && index < row.length) ? row[index].trim() : '';

    final result = <ImportedStudentRow>[];
    for (final row in dataRows) {
      final name = cell(row, nIdx);
      if (name.isEmpty) continue;
      result.add(ImportedStudentRow(
        name: name,
        phone: _normalizePhone(cell(row, pIdx)),
        birthDate: _parseDate(cell(row, bIdx)),
        details: cell(row, dIdx),
      ));
    }
    return result;
  }

  static String _normalizePhone(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    // Excel ساعات بيخزن الرقم كرقم عشري أو بصيغة علمية
    if (RegExp(r'^[0-9.]+(e\+?[0-9]+)?$', caseSensitive: false).hasMatch(value) &&
        (value.contains('.') || value.toLowerCase().contains('e'))) {
      final parsed = double.tryParse(value);
      if (parsed != null) value = parsed.toStringAsFixed(0);
    }
    // رقم موبايل مصري اتشال منه الصفر اللي في الأول
    if (RegExp(r'^1[0125][0-9]{8}$').hasMatch(value)) value = '0$value';
    return value;
  }

  static DateTime? _parseDate(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;

    // رقم تسلسلي من Excel (عدد الأيام من 1899-12-30)
    final serial = double.tryParse(value);
    if (serial != null && serial > 1000 && serial < 80000) {
      return DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
    }

    final iso = DateTime.tryParse(value);
    if (iso != null) return iso;

    final match = RegExp(r'^(\d{1,4})[/\-.](\d{1,2})[/\-.](\d{1,4})').firstMatch(value);
    if (match != null) {
      final a = int.parse(match.group(1)!);
      final b = int.parse(match.group(2)!);
      final c = int.parse(match.group(3)!);
      if (a > 31) return _safeDate(a, b, c); // yyyy/mm/dd
      final year = c < 100 ? 2000 + c : c; // dd/mm/yyyy
      return _safeDate(year, b, a);
    }
    return null;
  }

  static DateTime? _safeDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  // ---------------------------------------------------------------------------
  // XLSX (ملف zip فيه XML) - قراءة بسيطة لأول ورقة في الملف
  // ---------------------------------------------------------------------------

  List<List<String>> _parseXlsx(Uint8List bytes) {
    final files = _readZip(bytes);
    if (files.isEmpty) {
      throw Exception('الملف غير صالح. احفظ الملف بصيغة Excel (.xlsx).');
    }

    String? text(String name) {
      final data = files[name];
      return data == null ? null : utf8.decode(data, allowMalformed: true);
    }

    // النصوص المشتركة
    final sharedStrings = <String>[];
    final sharedXml = text('xl/sharedStrings.xml');
    if (sharedXml != null) {
      for (final si in RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true).allMatches(sharedXml)) {
        sharedStrings.add(_joinTextNodes(si.group(1)!));
      }
    }

    // أول ورقة حسب ترتيب الـ workbook
    String? sheetPath;
    final workbook = text('xl/workbook.xml');
    final rels = text('xl/_rels/workbook.xml.rels');
    if (workbook != null && rels != null) {
      final firstSheet = RegExp(r'<sheet\b[^>]*r:id="([^"]+)"').firstMatch(workbook);
      if (firstSheet != null) {
        final id = firstSheet.group(1)!;
        for (final rel in RegExp(r'<Relationship\b[^>]*>').allMatches(rels)) {
          final tag = rel.group(0)!;
          if (RegExp('Id="${RegExp.escape(id)}"').hasMatch(tag)) {
            final target = RegExp(r'Target="([^"]+)"').firstMatch(tag)?.group(1);
            if (target != null) {
              sheetPath = target.startsWith('/')
                  ? target.substring(1)
                  : 'xl/${target.replaceFirst(RegExp(r'^\./'), '')}';
            }
          }
        }
      }
    }
    if (sheetPath == null || !files.containsKey(sheetPath)) {
      final sheets = files.keys
          .where((k) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(k))
          .toList()
        ..sort();
      if (sheets.isEmpty) throw Exception('لم يتم العثور على بيانات داخل الملف');
      sheetPath = sheets.first;
    }

    final sheetXml = text(sheetPath)!;
    final table = <List<String>>[];
    final rowRegex = RegExp(r'<row\b[^>]*?(?:/>|>(.*?)</row>)', dotAll: true);
    final cellRegex = RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);

    for (final rowMatch in rowRegex.allMatches(sheetXml)) {
      final rowXml = rowMatch.group(1) ?? '';
      final row = <String>[];
      var nextIndex = 0;
      for (final cellMatch in cellRegex.allMatches(rowXml)) {
        final attrs = cellMatch.group(1) ?? '';
        final inner = cellMatch.group(2) ?? '';
        final ref = RegExp(r'\br="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
        final index = ref != null ? _columnIndex(ref) : nextIndex;
        nextIndex = index + 1;
        final type = RegExp(r'\bt="([^"]+)"').firstMatch(attrs)?.group(1);

        String value;
        if (type == 'inlineStr') {
          value = _joinTextNodes(inner);
        } else {
          final raw = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(inner)?.group(1) ?? '';
          if (type == 's') {
            final i = int.tryParse(raw.trim());
            value = (i != null && i < sharedStrings.length) ? sharedStrings[i] : '';
          } else {
            value = _decodeXml(raw);
          }
        }
        while (row.length < index) {
          row.add('');
        }
        if (row.length == index) {
          row.add(value);
        } else {
          row[index] = value;
        }
      }
      table.add(row);
    }
    return table;
  }

  static int _columnIndex(String letters) {
    var result = 0;
    for (final code in letters.codeUnits) {
      result = result * 26 + (code - 64);
    }
    return result - 1;
  }

  static String _joinTextNodes(String xml) {
    // تجاهل النطق الصوتي (rPh) لو موجود
    final cleaned = xml.replaceAll(RegExp(r'<rPh\b.*?</rPh>', dotAll: true), '');
    final buffer = StringBuffer();
    for (final t in RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true).allMatches(cleaned)) {
      buffer.write(_decodeXml(t.group(1)!));
    }
    return buffer.toString();
  }

  static String _decodeXml(String value) => value
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAllMapped(RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)))
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  /// قارئ zip صغير (stored + deflate) باستخدام dart:io بس.
  static Map<String, List<int>> _readZip(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final result = <String, List<int>>{};

    // البحث عن End Of Central Directory
    var eocd = -1;
    for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 65557; i--) {
      if (data.getUint32(i, Endian.little) == 0x06054b50) {
        eocd = i;
        break;
      }
    }
    if (eocd == -1) return result;

    final entries = data.getUint16(eocd + 10, Endian.little);
    var offset = data.getUint32(eocd + 16, Endian.little);

    for (var e = 0; e < entries; e++) {
      if (offset + 46 > bytes.length ||
          data.getUint32(offset, Endian.little) != 0x02014b50) {
        break;
      }
      final method = data.getUint16(offset + 10, Endian.little);
      final compressedSize = data.getUint32(offset + 20, Endian.little);
      final nameLength = data.getUint16(offset + 28, Endian.little);
      final extraLength = data.getUint16(offset + 30, Endian.little);
      final commentLength = data.getUint16(offset + 32, Endian.little);
      final localOffset = data.getUint32(offset + 42, Endian.little);
      final name = utf8.decode(bytes.sublist(offset + 46, offset + 46 + nameLength),
          allowMalformed: true);
      offset += 46 + nameLength + extraLength + commentLength;

      if (localOffset + 30 > bytes.length) continue;
      final localNameLength = data.getUint16(localOffset + 26, Endian.little);
      final localExtraLength = data.getUint16(localOffset + 28, Endian.little);
      final start = localOffset + 30 + localNameLength + localExtraLength;
      final end = start + compressedSize;
      if (end > bytes.length) continue;
      final compressed = bytes.sublist(start, end);

      try {
        if (method == 0) {
          result[name] = compressed;
        } else if (method == 8) {
          result[name] = ZLibDecoder(raw: true).convert(compressed);
        }
      } catch (_) {
        // ملف داخلي تالف: نتجاهله
      }
    }
    return result;
  }

  /// تحويل الصفوف لموديلات مخدومين جاهزة للإضافة بنفس طريقة الإضافة العادية.
  static List<StudentModel> toStudents(
      String classId, List<ImportedStudentRow> rows) {
    return rows
        .map((row) => StudentModel(
              id: '',
              name: row.name,
              phone: row.phone,
              details: row.details,
              birthDate: row.birthDate ?? DateTime(2000),
              classId: classId,
              code: '',
              attendance: {},
              points: 0,
            ))
        .toList();
  }
}
