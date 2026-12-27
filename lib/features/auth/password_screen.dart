import 'package:flutter/material.dart';

import '../../models/account.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';

class PasswordScreen extends StatefulWidget {
  const PasswordScreen({
    super.key,
    required this.service,
    required this.onChanged,
    this.requiredChange = false,
    this.onLogout,
  });
  final AuthService service;
  final ValueChanged<Account> onChanged;
  final bool requiredChange;
  final Future<void> Function()? onLogout;
  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final old = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    old.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final account = await widget.service.changePassword(old.text, next.text);
      if (mounted) {
        notify(context, 'Password updated.');
        widget.onChanged(account);
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Change password'),
      automaticallyImplyLeading: !widget.requiredChange,
      actions: [
        if (widget.requiredChange)
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    try {
                      await widget.onLogout?.call();
                    } catch (e) {
                      if (context.mounted) notify(context, '$e');
                    }
                  },
            child: const Text('Sign out'),
          ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (widget.requiredChange)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'For your security, replace your temporary password before accessing the app.',
                ),
              ),
            ),
          Form(
            key: form,
            child: Column(
              children: [
                for (final entry in [
                  (old, 'Current password'),
                  (next, 'New password'),
                  (confirm, 'Confirm new password'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: entry.$1,
                      obscureText: true,
                      enabled: !busy,
                      decoration: InputDecoration(labelText: entry.$2),
                      validator: (v) => v == null || v.isEmpty
                          ? 'Required'
                          : entry.$1 == confirm && v != next.text
                          ? 'Passwords must match'
                          : entry.$1 == next && v == old.text
                          ? 'Choose a different password'
                          : null,
                    ),
                  ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? 'Saving…' : 'Update password'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
