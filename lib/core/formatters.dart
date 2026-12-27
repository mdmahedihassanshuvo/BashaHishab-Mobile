import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

Json object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Json> records(dynamic value) {
  final rows = value is Map ? value['results'] : value;
  return rows is List ? rows.map(object).toList() : <Json>[];
}

String dateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
String monthKey(DateTime date) => DateFormat('yyyy-MM').format(date);
String monthLabel(DateTime date) => DateFormat('MMMM yyyy').format(date);
String today() => dateKey(DateTime.now());
double number(dynamic value) => double.tryParse('${value ?? 0}') ?? 0;
String money(dynamic value, [String currency = 'BDT']) =>
    '$currency ${NumberFormat('#,##0.00').format(number(value))}';
String text(dynamic value, [String fallback = '—']) =>
    value == null || '$value'.isEmpty ? fallback : '$value';

const categories = {
  'house_rent': 'House rent',
  'utilities': 'Utilities',
  'food': 'Food',
};
List<DateTime> daysOfMonth(DateTime month) => List.generate(
  DateTime(month.year, month.month + 1, 0).day,
  (i) => DateTime(month.year, month.month, i + 1),
);
