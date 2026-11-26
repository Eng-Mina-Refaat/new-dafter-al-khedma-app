import 'dart:convert';
import 'dart:typed_data';

/// ورقة واحدة في ملف Excel: اسمها + صفوفها (أول صف عناوين).
class XlsxSheet {
  final String name;
  final List<List<String>> rows;
  const XlsxSheet(this.name, this.rows);
}

/// كاتب ملفات Excel (.xlsx) بسيط بدون أي مكتبات خارجية.
/// بيعمل ورقة واحدة، أول صف عناوين (عريض وملوّن)، والاتجاه من اليمين للشمال.
class XlsxWriter {
  XlsxWriter._();

  static Uint8List build(List<List<String>> rows, {String sheetName = 'المخدومين'}) =>
      buildMulti([XlsxSheet(sheetName, rows)]);

  /// ملف Excel بأكثر من ورقة (كل ورقة: اسم + صفوف، وأول صف عناوين).
  static Uint8List buildMulti(List<XlsxSheet> sheets) {
    assert(sheets.isNotEmpty);
    final names = <String>[];
    for (final sh in sheets) {
      var name = sh.name.replaceAll(RegExp(r'[\\/*?:\[\]]'), ' ').trim();
      if (name.isEmpty) name = 'Sheet${names.length + 1}';
      if (name.length > 31) name = name.substring(0, 31);
      var unique = name;
      var n = 2;
      while (names.contains(unique)) {
        final suffix = ' $n';
        unique = '${name.length + suffix.length > 31 ? name.substring(0, 31 - suffix.length) : name}$suffix';
        n++;
      }
      names.add(unique);
    }

    final files = <String, String>{
      '[Content_Types].xml': _contentTypesFor(sheets.length),
      '_rels/.rels': _rootRels,
      'xl/workbook.xml': _workbookFor(names),
      'xl/_rels/workbook.xml.rels': _workbookRelsFor(sheets.length),
      'xl/styles.xml': _styles,
      for (var i = 0; i < sheets.length; i++)
        'xl/worksheets/sheet${i + 1}.xml': _sheet(sheets[i].rows),
    };
    return _zip(files);
  }

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      // حروف تحكم غير مسموحة في XML
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static String _column(int index) {
    var i = index + 1;
    var result = '';
    while (i > 0) {
      final r = (i - 1) % 26;
      result = String.fromCharCode(65 + r) + result;
      i = (i - 1) ~/ 26;
    }
    return result;
  }

  static String _sheet(List<List<String>> rows) {
    final columns = rows.fold<int>(0, (max, row) => row.length > max ? row.length : max);
    final cols = StringBuffer();
    for (var i = 0; i < columns; i++) {
      // عرض العمود حسب أطول نص فيه (بحد أدنى وأقصى)
      var longest = 8;
      for (final row in rows) {
        if (i < row.length && row[i].length > longest) longest = row[i].length;
      }
      final width = (longest + 4).clamp(12, 60);
      cols.write('<col min="${i + 1}" max="${i + 1}" width="$width" customWidth="1"/>');
    }

    final data = StringBuffer();
    for (var r = 0; r < rows.length; r++) {
      data.write('<row r="${r + 1}">');
      for (var c = 0; c < rows[r].length; c++) {
        final style = r == 0 ? ' s="1"' : '';
        data.write('<c r="${_column(c)}${r + 1}" t="inlineStr"$style>'
            '<is><t xml:space="preserve">${_escape(rows[r][c])}</t></is></c>');
      }
      data.write('</row>');
    }

    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView rightToLeft="1" workbookViewId="0">'
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
        '</sheetView></sheetViews>'
        '${columns > 0 ? '<cols>$cols</cols>' : ''}'
        '<sheetData>$data</sheetData></worksheet>';
  }

  static String _workbookFor(List<String> names) {
    final sheets = StringBuffer();
    for (var i = 0; i < names.length; i++) {
      sheets.write('<sheet name="${_escape(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<workbookPr/><bookViews><workbookView/></bookViews>'
        '<sheets>$sheets</sheets></workbook>';
  }

  static String _contentTypesFor(int count) {
    final overrides = StringBuffer();
    for (var i = 1; i <= count; i++) {
      overrides.write('<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '$overrides'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';
  }

  static String _workbookRelsFor(int count) {
    final rels = StringBuffer();
    for (var i = 1; i <= count; i++) {
      rels.write('<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '$rels'
        '<Relationship Id="rId${count + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';
  }

  static const String _rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';

  static const String _styles =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF7552C8"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/></cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';

  // ---------------------------------------------------------------------------
  // ZIP (بدون ضغط - stored)
  // ---------------------------------------------------------------------------

  static final List<int> _crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });

  static int _crc32(List<int> data) {
    var crc = 0xFFFFFFFF;
    for (final b in data) {
      crc = _crcTable[(crc ^ b) & 0xFF] ^ (crc >> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static Uint8List _zip(Map<String, String> files) {
    final out = BytesBuilder();
    final central = BytesBuilder();
    var count = 0;

    for (final entry in files.entries) {
      final name = utf8.encode(entry.key);
      final data = utf8.encode(entry.value);
      final crc = _crc32(data);
      final offset = out.length;

      final local = ByteData(30)
        ..setUint32(0, 0x04034b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(6, 0x0800, Endian.little) // أسماء UTF-8
        ..setUint16(8, 0, Endian.little) // stored
        ..setUint16(10, 0, Endian.little)
        ..setUint16(12, 0x21, Endian.little)
        ..setUint32(14, crc, Endian.little)
        ..setUint32(18, data.length, Endian.little)
        ..setUint32(22, data.length, Endian.little)
        ..setUint16(26, name.length, Endian.little)
        ..setUint16(28, 0, Endian.little);
      out
        ..add(local.buffer.asUint8List())
        ..add(name)
        ..add(data);

      final header = ByteData(46)
        ..setUint32(0, 0x02014b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(6, 20, Endian.little)
        ..setUint16(8, 0x0800, Endian.little)
        ..setUint16(10, 0, Endian.little)
        ..setUint16(12, 0, Endian.little)
        ..setUint16(14, 0x21, Endian.little)
        ..setUint32(16, crc, Endian.little)
        ..setUint32(20, data.length, Endian.little)
        ..setUint32(24, data.length, Endian.little)
        ..setUint16(28, name.length, Endian.little)
        ..setUint16(30, 0, Endian.little)
        ..setUint16(32, 0, Endian.little)
        ..setUint16(34, 0, Endian.little)
        ..setUint16(36, 0, Endian.little)
        ..setUint32(38, 0, Endian.little)
        ..setUint32(42, offset, Endian.little);
      central
        ..add(header.buffer.asUint8List())
        ..add(name);
      count++;
    }

    final centralBytes = central.takeBytes();
    final centralOffset = out.length;
    out.add(centralBytes);

    final end = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(4, 0, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, count, Endian.little)
      ..setUint16(10, count, Endian.little)
      ..setUint32(12, centralBytes.length, Endian.little)
      ..setUint32(16, centralOffset, Endian.little)
      ..setUint16(20, 0, Endian.little);
    out.add(end.buffer.asUint8List());
    return out.takeBytes();
  }
}
