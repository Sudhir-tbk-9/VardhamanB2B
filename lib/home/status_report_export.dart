import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xl;
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/painting.dart' show Color;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Logo at the top right of the exported PDF and Excel files.
const _logoAsset = 'assets/vardhamanEXcelimg.png';

/// A column of an exported report: heading, width (the table's on-screen
/// width in px), and what its cells hold.
class ExportColumn {
  const ExportColumn(
    this.label,
    this.width, {
    this.isNumber = false,
    this.isMoney = false,
    this.isTotal = false,
  });

  final String label;

  final double width;

  /// Right aligned; a real number in Excel.
  final bool isNumber;

  /// Shown with 2 decimals (2,595.40).
  final bool isMoney;

  /// Summed in the Total row.
  final bool isTotal;
}

final _money = NumberFormat('#,##,##0.00', 'en_IN');

final _quantity = NumberFormat('#,##0.##', 'en_IN');

/// [value] as shown in the PDF: numbers formatted for [column].
String _text(ExportColumn column, Object? value) => switch (value) {
      null => '',
      int() when !column.isMoney => value.toString(),
      num() => column.isMoney ? _money.format(value) : _quantity.format(value),
      _ => value.toString(),
    };

/// Sums of the [ExportColumn.isTotal] columns; null when none.
List<num?>? _totals(List<ExportColumn> columns, List<List<Object?>> rows) {
  if (!columns.any((column) => column.isTotal)) return null;

  return <num?>[
    for (var index = 0; index < columns.length; index++)
      columns[index].isTotal
          ? rows.fold<num>(
              0,
              (sum, row) => sum + (row[index] is num ? row[index] as num : 0),
            )
          : null,
  ];
}

Future<Uint8List?> _logo() async {
  try {
    final data = await rootBundle.load(_logoAsset);

    return data.buffer.asUint8List();
  } catch (e) {
    debugPrint('[EXPORT] logo not loaded - $e');

    return null;
  }
}

/// Logo size in the files, from its 432 x 131 px picture.
const _logoAspect = 432 / 131;

/// Logo in the Excel file: 46 px high, at the top left.
const _excelLogoHeight = 46.0;

const _excelLogoWidth = _excelLogoHeight * _logoAspect;

/// Gap left of the logo, and between it and the title.
const _excelLogoGap = 6.0;

// ---------------------------------------------------------------- Excel

/// `FFRRGGBB` for the excel package.
String _argb(Color color) =>
    color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();

/// Column letters of [index] (0 = A, 26 = AA).
String _columnName(int index) {
  var name = '';

  for (var n = index + 1; n > 0; n = (n - 1) ~/ 26) {
    name = String.fromCharCode(65 + (n - 1) % 26) + name;
  }

  return name;
}

/// Saves [rows] as `<fileName>.xlsx`: the logo at the top left with
/// [title] and the [details] lines beside it, then the headings in [themeColor]
/// (frozen, with filter buttons), striped rows with borders, and a Total
/// row. A [num] cell is written as a number, so Excel can sum and sort it.
Future<void> exportReportExcel({
  required String fileName,
  required String title,
  required List<String> details,
  required List<ExportColumn> columns,
  required List<List<Object?>> rows,
  required Color themeColor,
}) async {
  final excel = xl.Excel.createExcel();

  const sheetName = 'Status Report';

  final defaultSheet = excel.getDefaultSheet();

  if (defaultSheet != null && defaultSheet != sheetName) {
    excel.rename(defaultSheet, sheetName);
  }

  final sheet = excel[sheetName];

  final theme = xl.ExcelColor.fromHexString(_argb(themeColor));

  final white = xl.ExcelColor.fromHexString('FFFFFFFF');

  final grey = xl.ExcelColor.fromHexString('FF5F6B7A');

  final lineColor = xl.ExcelColor.fromHexString('FFD5DAE1');

  final stripe = xl.ExcelColor.fromHexString('FFF4F6F9');

  final totalFill = xl.ExcelColor.fromHexString('FFE6EAF0');

  final thin = xl.Border(
    borderStyle: xl.BorderStyle.Thin,
    borderColorHex: lineColor,
  );

  xl.CellIndex at(int column, int row) =>
      xl.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row);

  void put(int column, int row, xl.CellValue? value, xl.CellStyle style) {
    final cell = sheet.cell(at(column, row));

    cell.value = value;
    cell.cellStyle = style;
  }

  // Title and details, in the first column clear of the logo.
  var textColumn = 0;

  for (var left = 0.0;
      textColumn < columns.length - 1 &&
          left < _excelLogoGap + _excelLogoWidth + _excelLogoGap;
      textColumn++) {
    // Excel draws a column about 5 px wider than its characters x 7.
    left += columns[textColumn].width + 5;
  }

  put(
    textColumn,
    0,
    xl.TextCellValue(title),
    xl.CellStyle(
      bold: true,
      fontSize: 18,
      fontColorHex: theme,
      verticalAlign: xl.VerticalAlign.Center,
    ),
  );
  sheet.setRowHeight(0, 30);

  for (final (index, line) in details.indexed) {
    put(
      textColumn,
      index + 1,
      xl.TextCellValue(line),
      xl.CellStyle(fontSize: 10, fontColorHex: grey),
    );
    sheet.setRowHeight(index + 1, 16);
  }

  // Headings.
  final headerRow = details.length + 2;

  for (final (index, column) in columns.indexed) {
    put(
      index,
      headerRow,
      xl.TextCellValue(column.label),
      xl.CellStyle(
        bold: true,
        fontSize: 10,
        fontColorHex: white,
        backgroundColorHex: theme,
        horizontalAlign: xl.HorizontalAlign.Center,
        verticalAlign: xl.VerticalAlign.Center,
        textWrapping: xl.TextWrapping.WrapText,
        leftBorder: thin,
        rightBorder: thin,
        topBorder: thin,
        bottomBorder: thin,
      ),
    );

    // Excel column widths are in characters, about 7 px each.
    sheet.setColumnWidth(index, column.width / 7);
  }
  sheet.setRowHeight(headerRow, 32);

  // Lines: one style per stripe and kind of cell, shared by the cells.
  xl.CellStyle lineStyle(ExportColumn column, {required bool isStriped}) =>
      xl.CellStyle(
        fontSize: 10,
        backgroundColorHex: isStriped ? stripe : xl.ExcelColor.none,
        horizontalAlign: column.isNumber
            ? xl.HorizontalAlign.Right
            : xl.HorizontalAlign.Left,
        verticalAlign: xl.VerticalAlign.Center,
        leftBorder: thin,
        rightBorder: thin,
        topBorder: thin,
        bottomBorder: thin,
        numberFormat:
            column.isMoney ? xl.NumFormat.standard_4 : xl.NumFormat.standard_0,
      );

  final plainStyles = [for (final c in columns) lineStyle(c, isStriped: false)];

  final stripedStyles = [
    for (final c in columns) lineStyle(c, isStriped: true)
  ];

  xl.CellValue? cellValue(Object? value) => switch (value) {
        null => null,
        int() => xl.IntCellValue(value),
        num() => xl.DoubleCellValue(value.toDouble()),
        _ => xl.TextCellValue(value.toString()),
      };

  for (final (rowIndex, row) in rows.indexed) {
    final styles = rowIndex.isOdd ? stripedStyles : plainStyles;

    for (final (index, value) in row.indexed) {
      put(index, headerRow + 1 + rowIndex, cellValue(value), styles[index]);
    }
  }

  // Total row.
  final totals = _totals(columns, rows);

  if (totals != null) {
    final totalRow = headerRow + 1 + rows.length;

    final labelColumn = columns.length > 1 ? 1 : 0;

    for (final (index, column) in columns.indexed) {
      final total = totals[index];

      put(
        index,
        totalRow,
        total != null
            ? cellValue(total)
            : index == labelColumn
                ? xl.TextCellValue('Total')
                : null,
        xl.CellStyle(
          bold: true,
          fontSize: 10,
          backgroundColorHex: totalFill,
          horizontalAlign: column.isNumber
              ? xl.HorizontalAlign.Right
              : xl.HorizontalAlign.Left,
          verticalAlign: xl.VerticalAlign.Center,
          leftBorder: thin,
          rightBorder: thin,
          topBorder: xl.Border(
            borderStyle: xl.BorderStyle.Medium,
            borderColorHex: theme,
          ),
          bottomBorder: thin,
          numberFormat: column.isMoney
              ? xl.NumFormat.standard_4
              : xl.NumFormat.standard_0,
        ),
      );
    }
    sheet.setRowHeight(totalRow, 20);
  }

  final encoded = excel.encode();

  if (encoded == null) {
    throw StateError('The Excel file could not be made.');
  }

  var bytes = encoded;

  // The excel package has no pictures, frozen panes or filter buttons:
  // added to the file itself. A failure keeps the file without them.
  try {
    bytes = _finishXlsx(
      bytes,
      logo: await _logo(),
      columns: columns,
      headerRow: headerRow,
      lastRow: headerRow + rows.length,
    );
  } catch (e) {
    debugPrint('[EXPORT] Excel logo / panes not added - $e');
  }

  await FileSaver.instance.saveFile(
    name: fileName,
    bytes: Uint8List.fromList(bytes),
    ext: 'xlsx',
    mimeType: MimeType.microsoftExcel,
  );
}

/// [xlsx] with the [logo] at the top left, the rows above [headerRow] and
/// the headings frozen (and the first 2 columns), and filter buttons on the
/// headings down to [lastRow].
List<int> _finishXlsx(
  List<int> xlsx, {
  required Uint8List? logo,
  required List<ExportColumn> columns,
  required int headerRow,
  required int lastRow,
}) {
  final archive = ZipDecoder().decodeBytes(xlsx);

  String read(String name) =>
      utf8.decode(archive.findFile(name)!.content as List<int>);

  void write(String name, List<int> content) =>
      archive.addFile(ArchiveFile(name, content.length, content));

  final sheetName = archive.files.map((file) => file.name).firstWhere(
      (name) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name));

  var sheetXml = read(sheetName);

  // Frozen headings and first 2 columns.
  final topLeft = '${_columnName(2)}${headerRow + 2}';

  sheetXml = sheetXml.replaceFirst(
    RegExp(r'<sheetView workbookViewId="0"\s*/>'),
    '<sheetView workbookViewId="0"><pane xSplit="2" ySplit="${headerRow + 1}" '
    'topLeftCell="$topLeft" activePane="bottomRight" state="frozen"/>'
    '<selection pane="bottomRight" activeCell="$topLeft" '
    'sqref="$topLeft"/></sheetView>',
  );

  // Filter buttons on the headings.
  if (lastRow > headerRow) {
    final range = 'A${headerRow + 1}:'
        '${_columnName(columns.length - 1)}${lastRow + 1}';

    sheetXml = sheetXml.replaceFirst(
      '</sheetData>',
      '</sheetData><autoFilter ref="$range"/>',
    );
  }

  if (logo != null) {
    final sheetFile = sheetName.split('/').last;

    final relsName = 'xl/worksheets/_rels/$sheetFile.rels';

    const drawingName = 'xl/drawings/drawing1.xml';

    const drawingType =
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing';

    // The excel package already links an empty drawing1.xml to the sheet;
    // otherwise the link is added.
    var rels = archive.findFile(relsName) == null
        ? '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"></Relationships>'
        : read(relsName);

    var drawingId =
        RegExp('Id="(\\w+)" Type="$drawingType"').firstMatch(rels)?.group(1);

    if (drawingId == null) {
      drawingId = 'rIdLogo';
      rels = rels.replaceFirst(
        '</Relationships>',
        '<Relationship Id="$drawingId" Type="$drawingType" '
            'Target="../drawings/drawing1.xml"/></Relationships>',
      );
      write(relsName, utf8.encode(rels));
    }

    // Top left: column A, a small gap from the edges.
    const logoHeight = _excelLogoHeight;

    const logoWidth = _excelLogoWidth;

    const emu = 9525;

    const fromColumn = 0;

    const fromOffset = _excelLogoGap;

    final cx = (logoWidth * emu).round();

    final cy = (logoHeight * emu).round();

    write(
      drawingName,
      utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<xdr:oneCellAnchor>'
        '<xdr:from><xdr:col>$fromColumn</xdr:col>'
        '<xdr:colOff>${(fromOffset * emu).round()}</xdr:colOff>'
        '<xdr:row>0</xdr:row><xdr:rowOff>${4 * emu}</xdr:rowOff></xdr:from>'
        '<xdr:ext cx="$cx" cy="$cy"/>'
        '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="Vardhman logo"/>'
        '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr>'
        '</xdr:nvPicPr>'
        '<xdr:blipFill><a:blip r:embed="rIdImage"/>'
        '<a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
        '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/>'
        '</a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr>'
        '</xdr:pic><xdr:clientData/></xdr:oneCellAnchor></xdr:wsDr>',
      ),
    );

    write(
      'xl/drawings/_rels/drawing1.xml.rels',
      utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdImage" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
        'Target="../media/logo.png"/></Relationships>',
      ),
    );

    write('xl/media/logo.png', logo);

    var contentTypes = read('[Content_Types].xml');

    if (!contentTypes.contains('Extension="png"')) {
      contentTypes = contentTypes.replaceFirst(
        '<Default ',
        '<Default ContentType="image/png" Extension="png"/><Default ',
      );
    }

    if (!contentTypes.contains('/$drawingName"')) {
      contentTypes = contentTypes.replaceFirst(
        '</Types>',
        '<Override ContentType="application/vnd.openxmlformats-officedocument.drawing+xml" '
            'PartName="/$drawingName"/></Types>',
      );
    }

    write('[Content_Types].xml', utf8.encode(contentTypes));

    // <drawing> goes after pageMargins / pageSetup, before any of these.
    final drawingTag = '<drawing r:id="$drawingId"/>';

    final before =
        RegExp(r'<(legacyDrawing|tableParts|extLst)\b').firstMatch(sheetXml);

    sheetXml = before == null
        ? sheetXml.replaceFirst('</worksheet>', '$drawingTag</worksheet>')
        : sheetXml.replaceRange(before.start, before.start, drawingTag);
  }

  write(sheetName, utf8.encode(sheetXml));

  return ZipEncoder().encode(archive)!;
}

// ------------------------------------------------------------------ PDF

/// Saves [rows] as `<fileName>.pdf`: A3 landscape; on every page [title]
/// and the [details] with the logo at the top right over a line in
/// [themeColor], the headings in [themeColor], and page numbers; striped
/// rows and a Total row.
Future<void> exportReportPdf({
  required String fileName,
  required String title,
  required List<String> details,
  required List<ExportColumn> columns,
  required List<List<Object?>> rows,
  required Color themeColor,
}) async {
  final theme = PdfColor.fromInt(themeColor.toARGB32());

  final logoBytes = await _logo();

  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);

  final totals = _totals(columns, rows);

  const grey = PdfColor.fromInt(0xFF5F6B7A);

  const line = PdfColor.fromInt(0xFFD5DAE1);

  const stripe = PdfColor.fromInt(0xFFF4F6F9);

  const totalFill = PdfColor.fromInt(0xFFE6EAF0);

  pw.Widget cell(
    String text,
    ExportColumn column, {
    bool isHeader = false,
    bool isBold = false,
  }) {
    return pw.Container(
      alignment: isHeader
          ? pw.Alignment.center
          : column.isNumber
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
      padding: pw.EdgeInsets.symmetric(
        horizontal: 3,
        vertical: isHeader ? 5 : 3,
      ),
      child: pw.Text(
        text,
        textAlign: isHeader ? pw.TextAlign.center : null,
        style: pw.TextStyle(
          fontSize: isHeader ? 6.8 : 6.5,
          fontWeight:
              isHeader || isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? PdfColors.white : PdfColors.black,
        ),
      ),
    );
  }

  final table = pw.Table(
    columnWidths: <int, pw.TableColumnWidth>{
      for (final (index, column) in columns.indexed)
        index: pw.FlexColumnWidth(column.width),
    },
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    border: const pw.TableBorder(
      left: pw.BorderSide(color: line, width: 0.5),
      right: pw.BorderSide(color: line, width: 0.5),
      bottom: pw.BorderSide(color: line, width: 0.5),
      horizontalInside: pw.BorderSide(color: line, width: 0.3),
      verticalInside: pw.BorderSide(color: line, width: 0.3),
    ),
    children: <pw.TableRow>[
      // Repeated at the top of every page.
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(color: theme),
        children: <pw.Widget>[
          for (final column in columns)
            cell(column.label, column, isHeader: true),
        ],
      ),
      for (final (rowIndex, row) in rows.indexed)
        pw.TableRow(
          decoration:
              rowIndex.isOdd ? const pw.BoxDecoration(color: stripe) : null,
          children: <pw.Widget>[
            for (final (index, column) in columns.indexed)
              cell(_text(column, row[index]), column),
          ],
        ),
      if (totals != null)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: totalFill,
            border: pw.Border(top: pw.BorderSide(color: theme, width: 1)),
          ),
          children: <pw.Widget>[
            for (final (index, column) in columns.indexed)
              cell(
                totals[index] != null
                    ? _text(column, totals[index])
                    : index == (columns.length > 1 ? 1 : 0)
                        ? 'Total'
                        : '',
                column,
                isBold: true,
              ),
          ],
        ),
    ],
  );

  final document = pw.Document(title: title, author: 'Vardhman B2B Portal');

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: const pw.EdgeInsets.fromLTRB(24, 20, 24, 18),
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: <pw.Widget>[
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Text(
                      title,
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: theme,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    for (final detail in details)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 1.5),
                        child: pw.Text(
                          detail,
                          style: const pw.TextStyle(fontSize: 8, color: grey),
                        ),
                      ),
                  ],
                ),
              ),
              if (logo != null) pw.Image(logo, height: 42),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 1.5, color: theme),
          pw.SizedBox(height: 10),
        ],
      ),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              'Vardhman B2B Portal  ·  $title',
              style: const pw.TextStyle(fontSize: 7, color: grey),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: grey),
            ),
          ],
        ),
      ),
      build: (context) => <pw.Widget>[table],
    ),
  );

  await FileSaver.instance.saveFile(
    name: fileName,
    bytes: await document.save(),
    ext: 'pdf',
    mimeType: MimeType.pdf,
  );
}
