import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../services/household_service.dart';
import '../../services/report_service.dart';
import '../../widgets/common.dart';

class ResidentDashboard extends StatefulWidget {
  const ResidentDashboard({
    super.key,
    required this.service,
    required this.section,
  });
  final HouseholdService service;
  final String section;
  @override
  State<ResidentDashboard> createState() => _ResidentDashboardState();
}

class _ResidentDashboardState extends State<ResidentDashboard> {
  DateTime month = DateTime.now();
  String? category;
  late Future<Json> data;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => data = load();
  void refresh() => setState(reload);
  Future<Json> load() async {
    final profiles = await widget.service.list('residents');
    if (profiles.isEmpty) return {};
    final profile = profiles.first;
    if (widget.section == 'Profile') return {'profile': profile};
    final m = monthKey(month);
    final result = await Future.wait([
      widget.service.statement(m),
      widget.service.list('deposits', month: m),
      widget.service.list('meals', month: m),
    ]);
    return {
      'profile': profile,
      'statement': result[0],
      'deposits': result[1],
      'meals': result[2],
    };
  }

  Future<void> print(
    String title,
    String subtitle,
    List<String> h,
    List<List<String>> rows,
  ) async {
    try {
      await const ReportService().printTable(
        title,
        subtitle,
        h,
        rows,
        landscape: h.length > 5,
      );
    } catch (e) {
      if (mounted) notify(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => AsyncPanel(
    future: data,
    retry: refresh,
    builder: (d) {
      if (d.isEmpty)
        return const EmptyState(
          'Resident profile is not linked. Contact your manager.',
        );
      final p = object(d['profile']),
          s = object(d['statement']),
          r = object(s['resident']),
          currency = text(p['house_currency'], 'BDT');
      final deposits = records(d['deposits'])
              .where((x) => category == null || x['category'] == category)
              .toList(),
          meals = records(d['meals']);
      final (h, rows) = categoryStatement(r);
      final (mealHeaders, mealRows) = mealSheet(month, [p], meals);
      final subtitle =
          '${p['name']} · ${p['house_name']} · ${monthLabel(month)} · $currency';
      final showDashboard = widget.section == 'Dashboard';
      if (widget.section == 'Profile')
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const CircleAvatar(radius: 36, child: Icon(Icons.person, size: 36)),
            const SizedBox(height: 16),
            Center(
              child: Text(
                text(p['name']),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            for (final item in [
              ('Phone', p['phone']),
              ('Email', p['email']),
              ('House', p['house_name']),
              ('Room', p['room_number']),
              ('Join date', p['join_date']),
              ('Leave date', p['leave_date']),
            ])
              Card(
                child: ListTile(
                  title: Text(item.$1),
                  subtitle: Text(text(item.$2)),
                ),
              ),
            Card(
              child: ListTile(
                title: const Text('Status'),
                trailing: Chip(
                  label: Text(p['is_active'] == true ? 'Active' : 'Inactive'),
                ),
              ),
            ),
          ],
        );
      return RefreshIndicator(
        onRefresh: () async {
          refresh();
          await data;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (showDashboard)
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, ${text(p['name'])}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        '${text(p['house_name'])} · Room ${text(p['room_number'])}',
                      ),
                    ],
                  ),
                ),
              ),
            MonthControl(
              month: month,
              onChanged: (v) => setState(() {
                month = v;
                reload();
              }),
            ),
            if (r.isEmpty)
              const EmptyState(
                'No monthly statement is available for this period.',
              ),
            if (showDashboard || widget.section == 'Statement') ...[
              MetricCard(
                label: 'My total deposits',
                value: money(r['total_deposits'], currency),
              ),
              MetricCard(
                label: 'My allocated expenses',
                value: money(r['total_allocated_expenses'], currency),
                icon: Icons.payments_outlined,
              ),
              MetricCard(
                label: 'My balance',
                value: money(r['total_balance'], currency),
                icon: Icons.account_balance_outlined,
              ),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'My meals',
                      value: number(r['meal_count']).toStringAsFixed(0),
                      icon: Icons.restaurant,
                    ),
                  ),
                  Expanded(
                    child: MetricCard(
                      label: 'Meal rate',
                      value:
                          '$currency ${number(s['meal_rate']).toStringAsFixed(4)}',
                      icon: Icons.calculate,
                    ),
                  ),
                ],
              ),
              if (r.isNotEmpty) ...[
                const SectionTitle('Monthly statement by category'),
                ReportTable(headers: h, rows: rows),
                if (widget.section == 'Statement')
                  FilledButton.icon(
                    onPressed: () =>
                        print('My monthly statement', subtitle, h, [
                          ...rows,
                          [
                            'Total',
                            number(r['total_deposits']).toStringAsFixed(2),
                            number(r['total_allocated_expenses'])
                                .toStringAsFixed(2),
                            number(r['total_balance']).toStringAsFixed(2),
                          ],
                        ]),
                    icon: const Icon(Icons.print),
                    label: const Text('Print / save PDF'),
                  ),
              ],
            ],
            if (showDashboard || widget.section == 'Deposits') ...[
              const SectionTitle('Deposit history'),
              if (!showDashboard)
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
              if (deposits.isEmpty) const EmptyState('No deposits this month.'),
              for (final x in showDashboard ? deposits.take(4) : deposits)
                Card(
                  child: ListTile(
                    title: Text(text(x['category_label'])),
                    subtitle: Text(
                      '${text(x['deposit_date'])} · ${text(x['note'], '')}',
                    ),
                    trailing: Text(money(x['amount'], currency)),
                  ),
                ),
            ],
            if (showDashboard || widget.section == 'Meals') ...[
              const SectionTitle('My meals'),
              if (widget.section == 'Meals') ...[
                FilledButton.icon(
                  onPressed: () => print(
                    'My monthly meal sheet',
                    subtitle,
                    mealHeaders,
                    mealRows,
                  ),
                  icon: const Icon(Icons.print),
                  label: const Text('Print / save meal sheet'),
                ),
                ReportTable(headers: mealHeaders, rows: mealRows),
              ],
              if (meals.isEmpty)
                const EmptyState('No meals recorded this month.'),
              for (final m in showDashboard ? meals.take(4) : meals)
                Card(
                  child: ListTile(
                    title: Text(text(m['meal_date'])),
                    trailing: Text(
                      '${number(m['meal_count']).toStringAsFixed(0)} meals',
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}
