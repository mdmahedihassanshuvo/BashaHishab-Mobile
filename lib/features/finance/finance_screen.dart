import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/household_service.dart';
import '../../services/report_service.dart';
import '../../widgets/common.dart';
import '../../widgets/record_editor.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({
    super.key,
    required this.service,
    required this.resource,
  });
  final HouseholdService service;
  final String resource;
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  late Future<(List<Json>, List<Json>, List<Json>, Json)> data;
  DateTime month = DateTime.now();
  int? houseId;
  String? category;
  int? residentFilter;
  String get resource => widget.resource;
  String get noun => switch (resource) {
    'deposits' => 'deposit',
    'expenses' => 'expense',
    _ => 'meal',
  };
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => data = load();
  void refresh() => setState(reload);
  Future<(List<Json>, List<Json>, List<Json>, Json)> load() async {
    final houses = await widget.service.list('houses');
    if (houses.isEmpty)
      return (houses, <Json>[], <Json>[], <String, dynamic>{});
    final id = houseId ?? houses.first['id'] as int;
    final results = await Future.wait([
      widget.service.list('residents'),
      widget.service.list(resource, houseId: id, month: monthKey(month)),
      if (resource == 'meals') widget.service.summary(monthKey(month), id),
    ]);
    return (
      houses,
      records(results[0]).where((r) => r['house'] == id).toList(),
      records(results[1]),
      resource == 'meals' ? object(results[2]) : <String, dynamic>{},
    );
  }

  Future<void> edit(int house, List<Json> residents, [Json? row]) async {
    final names = {for (final r in residents) '${r['id']}': text(r['name'])};
    if (row != null && row['resident'] != null)
      names.putIfAbsent('${row['resident']}', () => text(row['resident_name']));
    if (resource != 'expenses' && names.isEmpty) {
      notify(context, 'Add a resident first.');
      return;
    }
    final allFields = [
      if (resource != 'expenses')
        FieldSpec(
          'resident',
          'Resident',
          kind: FormKind.choice,
          choices: names,
          initial: names.length == 1 ? names.keys.first : null,
        ),
      if (resource != 'meals')
        const FieldSpec(
          'category',
          'Category',
          kind: FormKind.choice,
          choices: categories,
          initial: 'house_rent',
        ),
      if (resource != 'meals')
        const FieldSpec('amount', 'Amount', kind: FormKind.decimal, min: 0.01),
      if (resource == 'meals')
        const FieldSpec(
          'meal_count',
          'Meal count',
          kind: FormKind.integer,
          min: 1,
        ),
      FieldSpec(
        resource == 'meals'
            ? 'meal_date'
            : resource == 'deposits'
            ? 'deposit_date'
            : 'expense_date',
        'Date',
        kind: FormKind.date,
        initial: today(),
      ),
      if (resource != 'meals')
        const FieldSpec(
          'note',
          'Note',
          required: false,
          kind: FormKind.longText,
        ),
    ];
    final changed = await editRecord(
      context,
      title: row == null ? 'Add $noun' : 'Edit $noun',
      fields: allFields,
      initial: row,
      foodItems: resource == 'expenses',
      save: (payload) async {
        if (resource == 'meals')
          payload['meal_count'] = '${payload['meal_count']}';
        payload['house_id'] = house;
        await widget.service.save(resource, payload, id: row?['id'] as int?);
      },
    );
    if (changed == true && mounted) {
      notify(context, 'Record saved.');
      refresh();
    }
  }

  Future<void> batch(int house, List<Json> residents, List<Json> meals) async {
    final active = residents.where((r) => r['is_active'] != false).toList();
    if (active.isEmpty) {
      notify(context, 'No active residents.');
      return;
    }
    final fields = [
      FieldSpec(
        'meal_date',
        'Meal date',
        kind: FormKind.date,
        initial: today(),
      ),
      for (final r in active)
        FieldSpec(
          'resident_${r['id']}',
          text(r['name']),
          kind: FormKind.integer,
          min: 1,
          required: false,
        ),
    ];
    final changed = await editRecord(
      context,
      title: 'Record daily meals',
      fields: fields,
      save: (payload) async {
        final entries = [
          for (final r in active)
            if (payload['resident_${r['id']}'] != null)
              {
                'resident': r['id'],
                'meal_count': '${payload['resident_${r['id']}']}',
              },
        ];
        if (entries.isEmpty)
          throw Exception('Enter a meal count for at least one resident.');
        await widget.service.saveDailyMeals({
          'house_id': house,
          'meal_date': payload['meal_date'],
          'entries': entries,
        });
      },
    );
    if (changed == true && mounted) {
      notify(context, 'Daily meal counts saved.');
      refresh();
    }
  }

  Future<void> delete(Json r) async {
    if (!await confirmDelete(context, noun)) return;
    try {
      await widget.service.remove(resource, r['id'] as int);
      if (mounted) {
        notify(context, 'Record deleted.');
        refresh();
      }
    } catch (e) {
      if (mounted) notify(context, '$e');
    }
  }

  void report(
    String title,
    String subtitle,
    List<String> headers,
    List<List<String>> rows,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              IconButton(
                tooltip: 'Print or save PDF',
                icon: const Icon(Icons.print),
                onPressed: () async {
                  try {
                    await const ReportService().printTable(
                      title,
                      subtitle,
                      headers,
                      rows,
                      landscape: headers.length > 5,
                    );
                  } catch (e) {
                    if (context.mounted) notify(context, '$e');
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(subtitle),
              ReportTable(headers: headers, rows: rows),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AsyncPanel(
    future: data,
    retry: refresh,
    builder: (tuple) {
      final (houses, residents, rows, summary) = tuple;
      if (houses.isEmpty)
        return const EmptyState('Create a house before managing finances.');
      final house = houses.firstWhere(
        (h) => h['id'] == houseId,
        orElse: () => houses.first,
      );
      final id = house['id'] as int, currency = text(house['currency'], 'BDT');
      final visible = rows
          .where(
            (r) =>
                (category == null || r['category'] == category) &&
                (residentFilter == null || r['resident'] == residentFilter),
          )
          .toList();
      final total = visible
          .where((r) => r['is_active'] != false)
          .fold<double>(
            0,
            (a, r) =>
                a + number(r[resource == 'meals' ? 'meal_count' : 'amount']),
          );
      final totals = object(summary['totals']);
      return RefreshIndicator(
        onRefresh: () async {
          refresh();
          await data;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (houses.length > 1)
              DropdownButtonFormField<int>(
                initialValue: id,
                decoration: const InputDecoration(labelText: 'House'),
                items: houses
                    .map(
                      (h) => DropdownMenuItem(
                        value: h['id'] as int,
                        child: Text(text(h['name'])),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() {
                  houseId = v;
                  residentFilter = null;
                  reload();
                }),
              ),
            MonthControl(
              month: month,
              onChanged: (v) => setState(() {
                month = v;
                reload();
              }),
            ),
            MetricCard(
              label:
                  '${resource == 'meals' ? 'Meals' : 'Total $resource'} · ${monthLabel(month)}',
              value: resource == 'meals'
                  ? total.toStringAsFixed(0)
                  : money(total, currency),
            ),
            FilledButton.icon(
              onPressed: () => resource == 'meals'
                  ? batch(id, residents, rows)
                  : edit(id, residents),
              icon: const Icon(Icons.add),
              label: Text(
                resource == 'meals' ? 'Add daily meal counts' : 'Add $noun',
              ),
            ),
            if (resource != 'meals') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('All categories'),
                  ),
                  for (final e in categories.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => category = v),
              ),
            ],
            if (resource != 'expenses') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: residentFilter,
                decoration: const InputDecoration(labelText: 'Resident'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('All residents'),
                  ),
                  for (final r in residents)
                    DropdownMenuItem(
                      value: r['id'] as int,
                      child: Text(text(r['name'])),
                    ),
                ],
                onChanged: (v) => setState(() => residentFilter = v),
              ),
            ],
            if (resource == 'meals') ...[
              MetricCard(
                label: 'Meal rate',
                value:
                    '$currency ${number(totals['meal_rate']).toStringAsFixed(4)}',
                icon: Icons.restaurant,
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final all = <int, Json>{
                    for (final r in residents) r['id'] as int: r,
                  };
                  for (final m in rows) {
                    all.putIfAbsent(
                      m['resident'] as int,
                      () => {'id': m['resident'], 'name': m['resident_name']},
                    );
                  }
                  final (h, r) = mealSheet(month, all.values.toList(), rows);
                  report(
                    'Monthly meal sheet',
                    '${house['name']} · ${monthLabel(month)}',
                    h,
                    r,
                  );
                },
                icon: const Icon(Icons.calendar_view_month),
                label: const Text('Monthly meal sheet'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final (h, r) = statementTable(records(summary['residents']));
                  report(
                    'Monthly resident statement',
                    '${house['name']} · ${monthLabel(month)} · $currency',
                    h,
                    r,
                  );
                },
                icon: const Icon(Icons.receipt_long),
                label: const Text('Monthly resident statement'),
              ),
              for (final r in records(summary['residents']))
                Card(
                  child: ListTile(
                    title: Text(text(r['name'])),
                    subtitle: Text(
                      'Balance: ${money(r['total_balance'], currency)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      final (h, rows) = categoryStatement(r);
                      report(
                        'Resident statement',
                        '${r['name']} · ${monthLabel(month)} · $currency',
                        h,
                        rows,
                      );
                    },
                  ),
                ),
            ],
            const SectionTitle('Records'),
            if (visible.isEmpty) const EmptyState('No records for this month.'),
            for (final r in visible)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          resource == 'expenses'
                              ? text(r['category_label'])
                              : text(r['resident_name']),
                        ),
                        subtitle: Text(
                          '${text(r['category_label'], 'Meals')} · ${r['deposit_date'] ?? r['expense_date'] ?? r['meal_date']}',
                        ),
                        trailing: Text(
                          resource == 'meals'
                              ? '${number(r['meal_count']).toStringAsFixed(0)} meals'
                              : money(r['amount'], currency),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (text(r['note'], '').isNotEmpty) Text(text(r['note'])),
                      if (resource == 'expenses')
                        for (final item in records(r['items']))
                          Text(
                            '${text(item['item_name'])}: ${money(item['amount'], currency)}',
                          ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton.icon(
                            onPressed: () => edit(id, residents, r),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: () => delete(r),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
