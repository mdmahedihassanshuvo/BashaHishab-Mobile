import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/account.dart';
import '../../services/household_service.dart';
import '../../widgets/common.dart';
import '../../widgets/record_editor.dart';

class ManagementScreen extends StatefulWidget {
  const ManagementScreen({
    super.key,
    required this.service,
    required this.account,
    required this.resource,
  });
  final HouseholdService service;
  final Account account;
  final String resource;
  @override
  State<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends State<ManagementScreen> {
  late Future<(List<Json>, List<Json>, List<Json>)> data;
  int? filterHouse;
  String search = '';
  String get resource => widget.resource;
  String get noun => switch (resource) {
    'houses' => 'house',
    'rooms' => 'room',
    _ => 'resident',
  };
  bool get admin => widget.account.role == AccountRole.administrator;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    data = load();
  }

  Future<(List<Json>, List<Json>, List<Json>)> load() async {
    final houses = await widget.service.list('houses');
    final rows = resource == 'houses'
        ? houses
        : await widget.service.list(resource);
    final rooms = resource == 'residents'
        ? await widget.service.list('rooms')
        : <Json>[];
    return (rows, houses, rooms);
  }

  void refresh() => setState(reload);
  Future<void> editor(List<Json> houses, List<Json> rooms, [Json? row]) async {
    final init = Map<String, dynamic>.from(row ?? {});
    final house =
        init['house'] as int? ??
        filterHouse ??
        (houses.length == 1 ? houses.first['id'] as int : null);
    if (resource != 'houses' && houses.isEmpty) {
      notify(context, 'Create a house first.');
      return;
    }
    if (resource != 'houses' && house == null) {
      final selected = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Select house'),
          children: houses
              .map(
                (h) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(c, h['id']),
                  child: Text(text(h['name'])),
                ),
              )
              .toList(),
        ),
      );
      if (selected == null || !mounted) return;
      init['house'] = selected;
    } else if (house != null) {
      init['house'] = house;
    }
    final selectedHouse = init['house'];
    final roomOptions = {
      for (final r in rooms.where(
        (r) =>
            r['house'] == selectedHouse &&
            (r['is_active'] == true || r['id'] == row?['room']),
      ))
        '${r['id']}': 'Room ${r['room_number']} · capacity ${r['capacity']}',
    };
    if (resource == 'residents' && roomOptions.isEmpty) {
      if (mounted) notify(context, 'Add an active room in this house first.');
      return;
    }
    final fields = switch (resource) {
      'houses' => const [
        FieldSpec('name', 'House name'),
        FieldSpec('address', 'Address', kind: FormKind.longText),
        FieldSpec('currency', 'Currency code', initial: 'BDT'),
        FieldSpec(
          'house_rules',
          'House rules',
          kind: FormKind.longText,
          required: false,
        ),
      ],
      'rooms' => const [
        FieldSpec('room_number', 'Room number'),
        FieldSpec(
          'capacity',
          'Capacity',
          kind: FormKind.integer,
          min: 1,
          initial: 1,
        ),
        FieldSpec(
          'fixed_rent',
          'Fixed rent (optional)',
          kind: FormKind.decimal,
          required: false,
        ),
      ],
      _ => [
        FieldSpec(
          'room',
          'Room',
          kind: FormKind.choice,
          choices: roomOptions,
          initial: roomOptions.length == 1 ? roomOptions.keys.first : null,
        ),
        const FieldSpec('name', 'Full name'),
        const FieldSpec('phone', 'Phone (11 digits)', kind: FormKind.phone),
        const FieldSpec(
          'email',
          'Email',
          kind: FormKind.email,
          required: false,
        ),
        FieldSpec(
          'join_date',
          'Join date',
          kind: FormKind.date,
          initial: today(),
        ),
        const FieldSpec(
          'leave_date',
          'Leave date (optional)',
          kind: FormKind.date,
          required: false,
        ),
        const FieldSpec(
          'is_active',
          'Active resident',
          kind: FormKind.toggle,
          initial: true,
        ),
      ],
    };
    if (!mounted) return;
    final changed = await editRecord(
      context,
      title: row == null ? 'Add $noun' : 'Edit $noun',
      fields: fields,
      initial: init,
      save: (payload) async {
        if (resource != 'houses') payload['house'] = selectedHouse;
        await widget.service.save(resource, payload, id: row?['id'] as int?);
      },
    );
    if (changed == true && mounted) {
      notify(context, 'Record saved.');
      refresh();
    }
  }

  @override
  Widget build(BuildContext context) => AsyncPanel(
    future: data,
    retry: refresh,
    builder: (result) {
      final (rows, houses, rooms) = result;
      final filtered = rows
          .where(
            (r) =>
                (filterHouse == null ||
                    resource == 'houses' ||
                    r['house'] == filterHouse) &&
                r.values.any(
                  (v) => '$v'.toLowerCase().contains(search.toLowerCase()),
                ),
          )
          .toList();
      final canAdd = resource != 'houses' || admin || houses.isEmpty;
      return RefreshIndicator(
        onRefresh: () async {
          refresh();
          await data;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (canAdd)
              FilledButton.icon(
                onPressed: () => editor(houses, rooms),
                icon: const Icon(Icons.add),
                label: Text('Add $noun'),
              ),
            if (resource != 'houses' && houses.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DropdownButtonFormField<int>(
                  initialValue: filterHouse,
                  decoration: const InputDecoration(
                    labelText: 'Filter by house',
                  ),
                  items: [
                    const DropdownMenuItem<int>(
                      value: null,
                      child: Text('All houses'),
                    ),
                    for (final h in houses)
                      DropdownMenuItem(
                        value: h['id'] as int,
                        child: Text(text(h['name'])),
                      ),
                  ],
                  onChanged: (v) => setState(() => filterHouse = v),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => search = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search ${widget.resource}',
              ),
            ),
            if (filtered.isEmpty) EmptyState('No ${widget.resource} found.'),
            for (final r in filtered)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            child: Icon(
                              resource == 'houses'
                                  ? Icons.home_outlined
                                  : resource == 'rooms'
                                  ? Icons.meeting_room_outlined
                                  : Icons.person_outline,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              resource == 'rooms'
                                  ? 'Room ${r['room_number']}'
                                  : text(r['name']),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (resource == 'residents')
                            IconButton(
                              tooltip: 'Edit resident',
                              onPressed: () => editor(houses, rooms, r),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (resource == 'houses') ...[
                        Text(text(r['address'])),
                        Text(
                          'Currency: ${text(r['currency'])}  ·  Rooms: ${records(r['rooms']).length}',
                        ),
                        if (text(r['house_rules'], '').isNotEmpty)
                          Text('Rules: ${r['house_rules']}'),
                      ] else if (resource == 'rooms') ...[
                        Text(
                          'House: ${text(houses.where((h) => h['id'] == r['house']).firstOrNull?['name'])}',
                        ),
                        Text(
                          'Capacity: ${r['capacity']} · Fixed rent: ${r['fixed_rent'] ?? 'Not set'}',
                        ),
                      ] else ...[
                        Text('${text(r['phone'])} · ${text(r['email'])}'),
                        Text(
                          '${text(r['house_name'])} · Room ${text(r['room_number'])}',
                        ),
                        Text(
                          'Joined: ${text(r['join_date'])} · Leave: ${text(r['leave_date'])}',
                        ),
                      ],
                      const SizedBox(height: 8),
                      Chip(
                        label: Text(
                          r['is_active'] == true ? 'Active' : 'Inactive',
                        ),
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
