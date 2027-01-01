import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bashahishab_mobile/services/report_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Bengali names and mixed Unicode are shaped in statement and meal PDFs',
    () async {
      const service = ReportService();
      final statement = await service.buildPdf(
        'Monthly Statement',
        'Room 2 — ১২৩',
        ['Resident', 'Meals', 'Deposits', 'Balance'],
        [
          ['শ্রেয়া চৌধুরী', '32', '1000.00', '125.00'],
          ['মুস্তাফিজুর রহমান', '25', '900.00', '-50.00'],
          ['Fixture English', '20', '800.00', '20.00'],
        ],
      );
      final meal = await service.buildPdf(
        'Monthly meal sheet',
        'পরীক্ষামূলক বাসা',
        ['Date', 'শ্রেয়া চৌধুরী', 'মুস্তাফিজুর রহমান', 'Room 2 — ১২৩'],
        List.generate(
          31,
          (i) => [
            '2027-01-${(i + 1).toString().padLeft(2, '0')}',
            '2',
            '3',
            '1',
          ],
        ),
        landscape: true,
      );
      for (final bytes in [statement, meal]) {
        final text = latin1.decode(bytes, allowInvalid: true);
        expect(text, startsWith('%PDF-'));
        expect(
          RegExp(r'/Subtype\s*/Image').allMatches(text).length,
          greaterThanOrEqualTo(3),
        );
      }

      final directory = Directory('build/report-fixtures');
      directory.createSync(recursive: true);
      File('${directory.path}/bangla-statement.pdf')
          .writeAsBytesSync(statement);
      File('${directory.path}/bangla-meal-sheet.pdf').writeAsBytesSync(meal);
    },
  );

  test('wide meal sheet retains all columns across table parts', () async {
    const service = ReportService();
    final headers = ['Date', for (var i = 1; i <= 14; i++) 'সদস্য $i'];
    final rows = List.generate(
      35,
      (_) => ['2027-01-01', for (var i = 1; i <= 14; i++) '$i'],
    );
    final bytes = await service.buildPdf(
      'Meal sheet',
      'Wide fixture',
      headers,
      rows,
      landscape: true,
    );
    final text = latin1.decode(bytes, allowInvalid: true);
    expect(text, startsWith('%PDF-'));
    expect(
      RegExp(r'/Type\s*/Page\b').allMatches(text).length,
      greaterThanOrEqualTo(2),
    );
    expect(
      RegExp(r'/Subtype\s*/Image').allMatches(text).length,
      greaterThanOrEqualTo(14),
    );
    Directory('build/report-fixtures').createSync(recursive: true);
    File('build/report-fixtures/bangla-wide-meal-sheet.pdf')
        .writeAsBytesSync(bytes);
  });
}
