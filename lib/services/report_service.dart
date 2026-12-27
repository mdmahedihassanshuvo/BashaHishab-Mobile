import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/formatters.dart';

class ReportService {
  const ReportService();
  Future<void> printTable(
    String title,
    String subtitle,
    List<String> headers,
    List<List<String>> rows, {
    bool landscape = false,
  }) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            'BashaHishab',
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(subtitle),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal100),
            cellAlignment: pw.Alignment.centerLeft,
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      name: 'BashaHishab-report.pdf',
      onLayout: (_) => document.save(),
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
