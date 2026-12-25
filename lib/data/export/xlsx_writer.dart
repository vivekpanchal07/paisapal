import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// One cell: text, a whole number, or a decimal number.
sealed class Cell {
  const Cell();
}

final class TextCell extends Cell {
  const TextCell(this.text);
  final String text;
}

/// Rupees as a number, so Excel can add them up. Kept in paise until here.
final class RupeesCell extends Cell {
  const RupeesCell(this.paise);
  final int paise;
}

final class DateCell extends Cell {
  const DateCell(this.date);

  /// Local date and time.
  final DateTime date;
}

class Sheet {
  const Sheet(this.name, this.rows);

  /// Up to 31 characters; Excel's limit.
  final String name;

  /// The first row is the heading row and is shown in bold.
  final List<List<Cell>> rows;
}

/// A plain .xlsx file (Office Open XML) with [sheets]. Only what PaisaPal
/// needs: text, rupees with two decimals, dates and a bold heading row.
Uint8List writeXlsx(List<Sheet> sheets) {
  final archive = Archive();
  void add(String path, String xml) =>
      archive.addFile(ArchiveFile.bytes(path, utf8.encode(xml)));

  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  add(
    '[Content_Types].xml',
    '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/workbook.xml',
    '$head<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_escape(_sheetName(sheets[i].name))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  // Styles: 0 plain, 1 bold heading, 2 rupees "#,##0.00", 3 date.
  add(
    'xl/styles.xml',
    '$head<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<numFmts count="1"><numFmt numFmtId="164" formatCode="dd mmm yyyy"/></numFmts>'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="4">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
        '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
        '</cellXfs></styleSheet>',
  );
  for (var i = 0; i < sheets.length; i++) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheetXml(sheets[i]));
  }
  return ZipEncoder().encodeBytes(archive);
}

String _sheetXml(Sheet sheet) {
  final b = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>',
  );
  for (var r = 0; r < sheet.rows.length; r++) {
    b.write('<row r="${r + 1}">');
    final row = sheet.rows[r];
    for (var c = 0; c < row.length; c++) {
      final ref = '${_column(c)}${r + 1}';
      final heading = r == 0;
      switch (row[c]) {
        case TextCell(:final text):
          b.write(
            '<c r="$ref" t="inlineStr"${heading ? ' s="1"' : ''}>'
            '<is><t xml:space="preserve">${_escape(text)}</t></is></c>',
          );
        case RupeesCell(:final paise):
          b.write('<c r="$ref" s="2"><v>${_rupees(paise)}</v></c>');
        case DateCell(:final date):
          b.write('<c r="$ref" s="3"><v>${_serial(date)}</v></c>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

/// 12345 paise → "123.45", exactly, without doubles.
String _rupees(int paise) {
  final sign = paise < 0 ? '-' : '';
  final p = paise.abs();
  return '$sign${p ~/ 100}.${(p % 100).toString().padLeft(2, '0')}';
}

/// Excel counts days from 30 Dec 1899. Whole days only: the date is enough.
int _serial(DateTime local) => DateTime.utc(
  local.year,
  local.month,
  local.day,
).difference(DateTime.utc(1899, 12, 30)).inDays;

/// 0 → A, 25 → Z, 26 → AA.
String _column(int index) {
  var n = index + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _sheetName(String name) {
  final clean = name.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
  return clean.length > 31 ? clean.substring(0, 31) : clean;
}

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Control characters other than tab and newlines are not allowed in XML.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
