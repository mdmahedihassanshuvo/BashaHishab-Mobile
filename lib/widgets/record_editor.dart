import 'package:flutter/material.dart';

import '../core/formatters.dart';

enum FormKind {
  text,
  integer,
  decimal,
  date,
  choice,
  toggle,
  email,
  phone,
  longText,
}

class FieldSpec {
  const FieldSpec(
    this.key,
    this.label, {
    this.kind = FormKind.text,
    this.required = true,
    this.choices = const {},
    this.initial,
    this.min,
  });
  final String key, label;
  final FormKind kind;
  final bool required;
  final Map<String, String> choices;
  final dynamic initial;
  final num? min;
}

Future<bool?> editRecord(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  Json? initial,
  required Future<void> Function(Json) save,
  bool foodItems = false,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (c) => RecordEditor(
    title: title,
    fields: fields,
    initial: initial ?? {},
    save: save,
    foodItems: foodItems,
  ),
);

class RecordEditor extends StatefulWidget {
  const RecordEditor({
    super.key,
    required this.title,
    required this.fields,
    required this.initial,
    required this.save,
    required this.foodItems,
  });
  final String title;
  final List<FieldSpec> fields;
  final Json initial;
  final Future<void> Function(Json) save;
  final bool foodItems;
  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final values = <String, dynamic>{};
  final items = <(TextEditingController, TextEditingController)>[];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      final value = widget.initial.containsKey(f.key)
          ? widget.initial[f.key]
          : f.initial;
      values[f.key] = value;
      if (f.kind != FormKind.toggle && f.kind != FormKind.choice)
        controllers[f.key] = TextEditingController(
          text: value == null ? '' : '$value',
        );
    }
    for (final i in records(widget.initial['items'])) {
      items.add((
        TextEditingController(text: text(i['item_name'], '')),
        TextEditingController(text: text(i['amount'], '')),
      ));
    }
    if (items.isEmpty) addItem();
  }

  void addItem() {
    items.add((TextEditingController(), TextEditingController()));
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    for (final i in items) {
      i.$1.dispose();
      i.$2.dispose();
    }
    super.dispose();
  }

  bool get isFood => widget.foodItems && values['category'] == 'food';
  Future<void> submit() async {
    if (!form.currentState!.validate() || busy) return;
    final result = <String, dynamic>{};
    for (final f in widget.fields) {
      if (isFood && f.key == 'amount') continue;
      if (f.kind == FormKind.toggle) {
        result[f.key] = values[f.key] ?? false;
        continue;
      }
      if (f.kind == FormKind.choice) {
        final val = values[f.key];
        result[f.key] = ['house', 'resident', 'room'].contains(f.key)
            ? int.tryParse('$val')
            : val;
        continue;
      }
      final v = controllers[f.key]!.text.trim();
      result[f.key] = f.kind == FormKind.integer
          ? int.tryParse(v)
          : v.isEmpty && (f.kind == FormKind.date || f.kind == FormKind.decimal)
          ? null
          : v;
    }
    if (isFood) {
      result['items'] = items
          .map(
            (v) => {'item_name': v.$1.text.trim(), 'amount': v.$2.text.trim()},
          )
          .toList();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save(result);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? validate(FieldSpec f, String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return f.required ? 'Required' : null;
    if (f.kind == FormKind.phone && !RegExp(r'^\d{11}$').hasMatch(v))
      return 'Enter 11 digits';
    if (f.kind == FormKind.email && !v.contains('@'))
      return 'Enter a valid email';
    if (f.kind == FormKind.date &&
        (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) ||
            DateTime.tryParse(v) == null ||
            dateKey(DateTime.parse(v)) != v))
      return 'Use YYYY-MM-DD';
    if (f.kind == FormKind.decimal || f.kind == FormKind.integer) {
      final n = f.kind == FormKind.integer
          ? int.tryParse(v)
          : double.tryParse(v);
      if (n == null || !n.isFinite || n < (f.min ?? 0))
        return 'Enter a valid number (min ${f.min ?? 0})';
      if (f.kind == FormKind.decimal &&
          !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v))
        return 'Use at most 2 decimal places';
    }
    return null;
  }

  Widget field(FieldSpec f) {
    if (isFood && f.key == 'amount') return const SizedBox.shrink();
    if (f.kind == FormKind.toggle)
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(f.label),
        value: values[f.key] == true,
        onChanged: busy ? null : (v) => setState(() => values[f.key] = v),
      );
    if (f.kind == FormKind.choice) {
      final sel = values[f.key]?.toString();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: f.choices.containsKey(sel) ? sel : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: f.label),
          items: f.choices.entries
              .map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: busy ? null : (v) => setState(() => values[f.key] = v),
          validator: (v) => f.required && v == null ? 'Select an option' : null,
        ),
      );
    }
    final c = controllers[f.key]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        enabled: !busy,
        keyboardType: switch (f.kind) {
          FormKind.integer => TextInputType.number,
          FormKind.decimal => const TextInputType.numberWithOptions(
            decimal: true,
          ),
          FormKind.phone => TextInputType.phone,
          FormKind.email => TextInputType.emailAddress,
          FormKind.date => TextInputType.datetime,
          _ => TextInputType.text,
        },
        maxLines: f.kind == FormKind.longText ? 3 : 1,
        decoration: InputDecoration(
          labelText: f.label,
          suffixIcon: f.kind == FormKind.date
              ? IconButton(
                  tooltip: 'Pick date',
                  onPressed: busy
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            initialDate:
                                DateTime.tryParse(c.text) ?? DateTime.now(),
                          );
                          if (picked != null) c.text = dateKey(picked);
                        },
                  icon: const Icon(Icons.calendar_month),
                )
              : null,
        ),
        validator: (v) => validate(f, v),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            for (final f in widget.fields) field(f),
            if (isFood) ...[
              Text(
                'Food item breakdown',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (int i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: items[i].$1,
                          decoration: const InputDecoration(
                            labelText: 'Item name',
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: items[i].$2,
                          decoration: const InputDecoration(labelText: 'Cost'),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (v) =>
                              RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v ?? '') &&
                                  number(v) > 0
                              ? null
                              : 'Invalid',
                        ),
                      ),
                      IconButton(
                        onPressed: busy || items.length == 1
                            ? null
                            : () => setState(() {
                                final item = items.removeAt(i);
                                item.$1.dispose();
                                item.$2.dispose();
                              }),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                onPressed: busy ? null : () => setState(addItem),
                icon: const Icon(Icons.add),
                label: const Text('Add food item'),
              ),
              const Text(
                'The backend calculates the total from the item costs.',
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'Saving…' : 'Save record'),
            ),
          ],
        ),
      ),
    ),
  );
}
