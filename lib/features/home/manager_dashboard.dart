import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/account.dart';
import '../../services/household_service.dart';
import '../../widgets/common.dart';

class ManagerDashboard extends StatefulWidget {
  const ManagerDashboard({
    super.key,
    required this.account,
    required this.service,
    required this.navigate,
  });
  final Account account;
  final HouseholdService service;
  final ValueChanged<String> navigate;
  @override
  State<ManagerDashboard> createState() => _ManagerDashboardState();
}

class _ManagerDashboardState extends State<ManagerDashboard> {
  DateTime month = DateTime.now();
  int? houseId;
  late Future<Json> data;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => data = load();
  void refresh() => setState(reload);
  Future<Json> load() async {
    final responses = await Future.wait([
      widget.service.list('houses'),
      widget.service.list('rooms'),
      widget.service.list('residents'),
    ]);
    final houses = responses[0], rooms = responses[1], residents = responses[2];
    if (houses.isEmpty)
      return {'houses': houses, 'rooms': rooms, 'residents': residents};
    final selected = houses.firstWhere(
      (h) => h['id'] == houseId,
      orElse: () => houses.first,
    );
    final id = selected['id'] as int;
    if (!widget.account.canManageFinance)
      return {
        'houses': houses,
        'rooms': rooms,
        'residents': residents,
        'house': selected,
      };
    final m = monthKey(month);
    final ledgers = await Future.wait([
      widget.service.summary(m, id),
      widget.service.list('deposits', houseId: id, month: m),
      widget.service.list('expenses', houseId: id, month: m),
      widget.service.list('meals', houseId: id, month: m),
      for (int i = 1; i <= 5; i++)
        widget.service.summary(
          monthKey(DateTime(month.year, month.month - i)),
          id,
        ),
    ]);
    return {
      'houses': houses,
      'rooms': rooms,
      'residents': residents,
      'house': selected,
      'summary': ledgers[0],
      'deposits': ledgers[1],
      'expenses': ledgers[2],
      'meals': ledgers[3],
      'trend': [...ledgers.skip(4).toList().reversed, ledgers[0]],
    };
  }

  @override
  Widget build(BuildContext context) => AsyncPanel(
    future: data,
    retry: refresh,
    builder: (d) {
      final houses = records(d['houses']),
          rooms = records(d['rooms']),
          residents = records(d['residents']),
          house = object(d['house']),
          summary = object(d['summary']),
          totals = object(summary['totals']);
      final currency = text(house['currency'], 'BDT'),
          isAdmin = !widget.account.canManageFinance;
      final active = residents.where((r) => r['is_active'] == true).length;
      final balance =
          number(totals['total_deposits']) - number(totals['total_expenses']);
      final activity = [
        ...records(d['deposits']).map(
          (r) => {
            'title': 'Deposit · ${r['resident_name']}',
            'date': r['deposit_date'],
            'amount': r['amount'],
          },
        ),
        ...records(d['expenses']).map(
          (r) => {
            'title': 'Expense · ${r['category_label']}',
            'date': r['expense_date'],
            'amount': r['amount'],
          },
        ),
        ...records(d['meals']).map(
          (r) => {
            'title': 'Meal · ${r['resident_name']}',
            'date': r['meal_date'],
            'amount': null,
          },
        ),
      ]..sort((a, b) => text(b['date']).compareTo(text(a['date'])));
      final links = isAdmin
          ? ['Houses', 'Rooms', 'Residents']
          : ['Houses', 'Rooms', 'Residents', 'Deposits', 'Expenses', 'Meals'];
      return RefreshIndicator(
        onRefresh: () async {
          refresh();
          await data;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [Color(0xff064e4b), Color(0xff07968b)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.home_work_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'BASHAHISHAB',
                        style: TextStyle(
                          color: Colors.white70,
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Good to see you,',
                    style: TextStyle(color: Colors.white70),
                  ),
                  Text(
                    widget.account.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${widget.account.roleLabel} · ${text(house['name'], 'Household overview')}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            if (houses.isEmpty) ...[
              const EmptyState(
                'Start by creating your house, then add rooms and residents.',
              ),
              FilledButton.icon(
                onPressed: () => widget.navigate('Houses'),
                icon: const Icon(Icons.add_home),
                label: const Text('Set up house'),
              ),
            ] else ...[
              if (!isAdmin)
                MonthControl(
                  month: month,
                  onChanged: (v) => setState(() {
                    month = v;
                    reload();
                  }),
                ),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Houses',
                      value: '${houses.length}',
                      icon: Icons.home_work_outlined,
                    ),
                  ),
                  Expanded(
                    child: MetricCard(
                      label: 'Rooms',
                      value: '${rooms.length}',
                      icon: Icons.meeting_room_outlined,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Residents',
                      value: '${residents.length}',
                      icon: Icons.groups_outlined,
                    ),
                  ),
                  Expanded(
                    child: MetricCard(
                      label: 'Active residents',
                      value: '$active',
                      icon: Icons.verified_user_outlined,
                    ),
                  ),
                ],
              ),
              if (!isAdmin) ...[
                MetricCard(
                  label: 'Total deposits',
                  value: money(totals['total_deposits'], currency),
                ),
                MetricCard(
                  label: 'Total expenses',
                  value: money(totals['total_expenses'], currency),
                  icon: Icons.payments_outlined,
                ),
                MetricCard(
                  label: 'Balance',
                  value: money(balance, currency),
                  icon: Icons.account_balance_outlined,
                ),
                Row(
                  children: [
                    Expanded(
                      child: MetricCard(
                        label: 'Meals',
                        value: number(totals['meal_count']).toStringAsFixed(0),
                        icon: Icons.restaurant,
                      ),
                    ),
                    Expanded(
                      child: MetricCard(
                        label: 'Meal rate',
                        value:
                            '$currency ${number(totals['meal_rate']).toStringAsFixed(4)}',
                        icon: Icons.calculate_outlined,
                      ),
                    ),
                  ],
                ),
                const SectionTitle('Expense breakdown'),
                for (final c in categories.entries)
                  Card(
                    child: ListTile(
                      title: Text(c.value),
                      subtitle: Text(
                        'Deposited: ${money(object(object(summary['categories'])[c.key])['deposits'], currency)}',
                      ),
                      trailing: Text(
                        money(
                          object(
                            object(summary['categories'])[c.key],
                          )['expenses'],
                          currency,
                        ),
                      ),
                    ),
                  ),
                if (records(summary['food_breakdown']).isNotEmpty) ...[
                  const SectionTitle('Food items'),
                  for (final r in records(summary['food_breakdown']))
                    ListTile(
                      title: Text(text(r['item_name'])),
                      trailing: Text(money(r['amount'], currency)),
                    ),
                ],
                const SectionTitle('Monthly financial trend'),
                for (final t in records(d['trend']))
                  Card(
                    child: ListTile(
                      title: Text(text(t['month'])),
                      subtitle: Text(
                        'Income ${money(object(t['totals'])['total_deposits'], currency)}',
                      ),
                      trailing: Text(
                        'Out\n${money(object(t['totals'])['total_expenses'], currency)}',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ),
                const SectionTitle('Recent activity'),
                if (activity.isEmpty)
                  const EmptyState('No activity this month.'),
                for (final r in activity.take(8))
                  ListTile(
                    title: Text(text(r['title'])),
                    subtitle: Text(text(r['date'])),
                    trailing: r['amount'] == null
                        ? null
                        : Text(money(r['amount'], currency)),
                  ),
              ],
            ],
            const SectionTitle('Quick access'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: links
                  .map(
                    (v) => ActionChip(
                      label: Text(v),
                      avatar: const Icon(Icons.arrow_forward, size: 18),
                      onPressed: () => widget.navigate(v),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      );
    },
  );
}
