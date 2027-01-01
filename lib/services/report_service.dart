import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/formatters.dart';

/// Flutter's text engine shapes Bengali conjuncts and vowel signs. The PDF
/// package's built-in Latin font cannot do this, so Bengali-bearing strings
/// are rasterized at print resolution. Other cells remain selectable text.
class _BanglaText {
  static const _family = 'BashaReportBengali';
  static const fontAsset = 'assets/fonts/NotoSansBengali.ttf';
  static final _bengali = RegExp(r'[\u0980-\u09FF]');
  static Future<void>? _loaded;

  static bool needsShaping(String value) => _bengali.hasMatch(value);

  static Future<void> _load() {
    return _loaded ??= (() async {
      final loader = FontLoader(_family)..addFont(rootBundle.load(fontAsset));
      await loader.load();
    })();
  }

  static Future<_RasterText> render(
    String value,
    double fontSize,
    double maxWidth,
    bool bold,
  ) async {
    await _load();
    const padding = 1.0;
    const scale = 3.0; // 216 DPI for PDF text sized in points.
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: _family,
          color: Colors.black,
          fontSize: fontSize,
          height: 1.25,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          fontVariations: [ui.FontVariation('wght', bold ? 700.0 : 400.0)],
        ),
      ),
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: math.max(1.0, maxWidth - 2 * padding));
    try {
      final width = math.min(
        maxWidth,
        math.max(1.0, painter.width + 2 * padding),
      );
      final height = math.max(1.0, painter.height + 2 * padding);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      painter.paint(canvas, const Offset(padding, padding));
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(
          (width * scale).ceil(),
          (height * scale).ceil(),
        );
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          if (bytes == null) {
            throw StateError('Unable to render report text.');
          }
          return _RasterText(
            pw.MemoryImage(
              bytes.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
            ),
            width,
            height,
          );
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      painter.dispose();
    }
  }
}

class _RasterText {
  const _RasterText(this.image, this.width, this.height);
  final pw.MemoryImage image;
  final double width;
  final double height;

  pw.Widget widget() =>
      pw.Image(image, width: width, height: height, fit: pw.BoxFit.contain);
}

class ReportService {
  const ReportService();

  /// Build PDF independently of Android printing so the exact document can be
  /// regression-tested without a physical printer.
  Future<Uint8List> buildPdf(
    String title,
    String subtitle,
    List<String> headers,
    List<List<String>> rows, {
    bool landscape = false,
  }) async {
    if (headers.isEmpty || rows.any((row) => row.length != headers.length)) {
      throw ArgumentError('Report rows must match the table headers.');
    }
    final document = pw.Document();
    final page = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    const margin = 24.0;
    const cellPadding = 3.0;
    final usableWidth = page.width - margin * 2;
    final cache = <(String, double, double, bool), _RasterText>{};

    Future<dynamic> cell(
      String value,
      double size,
      double width, {
      bool bold = false,
    }) async {
      if (!_BanglaText.needsShaping(value)) return value;
      final key = (value, size, width, bold);
      final rendered =
          cache[key] ?? await _BanglaText.render(value, size, width, bold);
      cache[key] = rendered;
      return rendered.widget();
    }

    Future<pw.Widget> line(
      String value,
      double size, {
      bool bold = false,
    }) async {
      final content = await cell(value, size, usableWidth, bold: bold);
      return content is pw.Widget
          ? content
          : pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: size,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            );
    }

    // Keep each table readable on a fixed paper width. Wide meal sheets are
    // split into column groups with the date/identifier repeated in each group.
    final maxColumns = landscape ? 10 : 7;
    final groups = <List<int>>[];
    if (headers.length <= maxColumns) {
      groups.add(List.generate(headers.length, (i) => i));
    } else {
      for (var start = 1; start < headers.length; start += maxColumns - 1) {
        final end = math.min(headers.length, start + maxColumns - 1);
        groups.add([0, for (var i = start; i < end; i++) i]);
      }
    }

    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final indices = groups[groupIndex];
      final weights = List<double>.generate(
        indices.length,
        (i) => i == 0 ? 1.5 : 1,
      );
      final totalWeight = weights.fold<double>(0, (a, b) => a + b);
      final widths = weights.map((w) => usableWidth * w / totalWeight).toList();
      double innerWidth(int i) => math.max(1.0, widths[i] - 2 * cellPadding);
      final shapedHeaders = <dynamic>[];
      for (var i = 0; i < indices.length; i++) {
        shapedHeaders.add(
          await cell(headers[indices[i]], 9, innerWidth(i), bold: true),
        );
      }
      final shapedRows = <List<dynamic>>[];
      for (final row in rows) {
        final shapedRow = <dynamic>[];
        for (var i = 0; i < indices.length; i++) {
          shapedRow.add(await cell(row[indices[i]], 8, innerWidth(i)));
        }
        shapedRows.add(shapedRow);
      }
      final titleWidget = await line(title, 16, bold: true);
      final subtitleWidget = await line(subtitle, 11);
      document.addPage(
        pw.MultiPage(
          pageFormat: page,
          margin: const pw.EdgeInsets.all(margin),
          maxPages: 200,
          build: (context) => [
            pw.Text(
              'BashaHishab',
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            titleWidget,
            subtitleWidget,
            if (groups.length > 1)
              pw.Text(
                'Table part ${groupIndex + 1} of ${groups.length}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            pw.SizedBox(height: 14),
            pw.TableHelper.fromTextArray(
              headers: shapedHeaders,
              data: shapedRows,
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.teal100,
              ),
              cellAlignment: pw.Alignment.centerLeft,
              cellPadding: const pw.EdgeInsets.all(cellPadding),
              headerPadding: const pw.EdgeInsets.all(cellPadding),
              columnWidths: Map<int, pw.TableColumnWidth>.fromIterables(
                List.generate(widths.length, (i) => i),
                widths.map((w) => pw.FixedColumnWidth(w)),
              ),
            ),
          ],
        ),
      );
    }
    return document.save();
  }

  Future<void> printTable(
    String title,
    String subtitle,
    List<String> headers,
    List<List<String>> rows, {
    bool landscape = false,
  }) async {
    final bytes = await buildPdf(
      title,
      subtitle,
      headers,
      rows,
      landscape: landscape,
    );
    await Printing.layoutPdf(
      name: 'BashaHishab-report.pdf',
      onLayout: (_) async => bytes,
    );
  }
}

class ReportTable extends StatelessWidget {
  const ReportTable({super.key, required this.headers, required this.rows});
  final List<String> headers;
  final List<List<String>> rows;
  @override
  Widget build(BuildContext context) => Card(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        headingRowColor: WidgetStatePropertyAll(
          Theme.of(context).colorScheme.secondaryContainer,
        ),
        columns: headers
            .map(
              (h) => DataColumn(
                label: Text(
                  h,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            )
            .toList(),
        rows: rows
            .map(
              (r) => DataRow(cells: r.map((v) => DataCell(Text(v))).toList()),
            )
            .toList(),
      ),
    ),
  );
}

(List<String>, List<List<String>>) mealSheet(
  DateTime month,
  List<Json> residents,
  List<Json> meals,
) {
  final dates = daysOfMonth(month);
  final heads = ['Date', ...residents.map((r) => text(r['name']))];
  final lookup = <String, double>{};
  for (final m in meals.where((m) => m['is_active'] != false)) {
    final k = '${m['resident']}|${m['meal_date']}';
    lookup[k] = number(m['meal_count']);
  }
  final rows = dates
      .map(
        (d) => [
          dateKey(d),
          ...residents.map(
            (r) => (lookup['${r['id']}|${dateKey(d)}'] ?? 0).toStringAsFixed(0),
          ),
        ],
      )
      .toList();
  rows.add([
    'Total',
    ...residents.map(
      (r) => dates
          .fold<double>(
            0,
            (sum, d) => sum + (lookup['${r['id']}|${dateKey(d)}'] ?? 0),
          )
          .toStringAsFixed(0),
    ),
  ]);
  return (heads, rows);
}

(List<String>, List<List<String>>) statementTable(List<Json> residents) => (
  ['Resident', 'Meals', 'Days', 'Deposits', 'Expenses', 'Balance'],
  residents
      .map(
        (r) => [
          text(r['name']),
          text(r['meal_count']),
          text(r['resident_days']),
          number(r['total_deposits']).toStringAsFixed(2),
          number(r['total_allocated_expenses']).toStringAsFixed(2),
          number(r['total_balance']).toStringAsFixed(2),
        ],
      )
      .toList(),
);

(List<String>, List<List<String>>) categoryStatement(Json resident) => (
  ['Category', 'Deposited', 'Share', 'Balance'],
  categories.entries
      .map(
        (e) => [
          e.value,
          number(object(resident['deposits'])[e.key]).toStringAsFixed(2),
          number(object(resident['allocated_expenses'])[e.key])
              .toStringAsFixed(2),
          number(object(resident['balance'])[e.key]).toStringAsFixed(2),
        ],
      )
      .toList(),
);
