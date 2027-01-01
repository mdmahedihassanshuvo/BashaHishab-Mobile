import 'package:flutter/material.dart';

import '../../models/account.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';

enum AuthMode { login, register, resetRequest, resetConfirm }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.service, required this.onLogin});
  final AuthService service;
  final ValueChanged<Account> onLogin;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  AuthMode mode = AuthMode.login;
  final phone = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      email = TextEditingController(),
      otp = TextEditingController(),
      confirm = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false, hide = true, rememberMe = false;
  String? error;
  @override
  void dispose() {
    for (final c in [phone, password, name, email, otp, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void switchMode(AuthMode next) {
    setState(() {
      mode = next;
      error = null;
      password.clear();
      confirm.clear();
      otp.clear();
    });
  }

  Future<void> submit() async {
    if (!form.currentState!.validate() || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      switch (mode) {
        case AuthMode.login:
          final a = await widget.service.login(
            phone.text,
            password.text,
            rememberMe: rememberMe,
          );
          if (mounted) widget.onLogin(a);
          break;
        case AuthMode.register:
          await widget.service.register({
            'full_name': name.text.trim(),
            'phone': phone.text.trim(),
            'email': email.text.trim(),
            'password': password.text,
          });
          if (mounted) {
            notify(context, 'Account created. Sign in to continue.');
            switchMode(AuthMode.login);
          }
          break;
        case AuthMode.resetRequest:
          await widget.service.resetRequest(phone.text);
          if (mounted) {
            notify(context, 'If eligible, a reset code has been sent.');
            switchMode(AuthMode.resetConfirm);
          }
          break;
        case AuthMode.resetConfirm:
          await widget.service.resetConfirm(
            phone.text,
            otp.text,
            password.text,
          );
          if (mounted) {
            notify(context, 'Password reset. Please sign in.');
            switchMode(AuthMode.login);
          }
          break;
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    TextEditingController c,
    String label, {
    bool secret = false,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      obscureText: secret && hide,
      keyboardType: keyboard,
      enabled: !busy,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: secret
            ? IconButton(
                onPressed: () => setState(() => hide = !hide),
                icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
              )
            : null,
      ),
      validator:
          validator ?? (v) => v == null || v.trim().isEmpty ? 'Required' : null,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final title = switch (mode) {
      AuthMode.login => 'Welcome home',
      AuthMode.register => 'Create your account',
      AuthMode.resetRequest => 'Forgot password?',
      AuthMode.resetConfirm => 'Reset password',
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.home_work_rounded,
                      size: 64,
                      color: Color(0xff087e78),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'BashaHishab',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'The smarter way to manage your shared home',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    Text(
                      title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 15),
                    if (mode == AuthMode.register) field(name, 'Full name'),
                    field(
                      phone,
                      'Phone number',
                      keyboard: TextInputType.phone,
                      validator: (v) =>
                          RegExp(r'^\d{11}$').hasMatch((v ?? '').trim())
                          ? null
                          : 'Enter 11 digits',
                    ),
                    if (mode == AuthMode.register)
                      field(
                        email,
                        'Email',
                        keyboard: TextInputType.emailAddress,
                      ),
                    if (mode == AuthMode.resetConfirm)
                      field(
                        otp,
                        '6-digit email code',
                        keyboard: TextInputType.number,
                        validator: (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '')
                            ? null
                            : 'Enter 6 digits',
                      ),
                    if (mode != AuthMode.resetRequest)
                      field(
                        password,
                        mode == AuthMode.login ? 'Password' : 'New password',
                        secret: true,
                      ),
                    if (mode == AuthMode.login)
                      CheckboxListTile(
                        title: const Text('Remember me'),
                        subtitle: const Text(
                          'Keep me signed in on this device',
                        ),
                        value: rememberMe,
                        onChanged: busy
                            ? null
                            : (value) =>
                                  setState(() => rememberMe = value ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                    if (mode == AuthMode.register ||
                        mode == AuthMode.resetConfirm)
                      field(
                        confirm,
                        'Confirm password',
                        secret: true,
                        validator: (v) => v == password.text
                            ? null
                            : 'Passwords do not match',
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(switch (mode) {
                              AuthMode.login => 'Sign in',
                              AuthMode.register => 'Create account',
                              AuthMode.resetRequest => 'Send reset code',
                              AuthMode.resetConfirm => 'Reset password',
                            }),
                    ),
                    if (mode == AuthMode.login) ...[
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => switchMode(AuthMode.resetRequest),
                        child: const Text('Forgot password?'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => switchMode(AuthMode.register),
                        child: const Text('Create an account'),
                      ),
                    ] else
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => switchMode(AuthMode.login),
                        child: const Text('Back to sign in'),
                      ),
                    if (mode == AuthMode.resetConfirm)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                setState(() => busy = true);
                                try {
                                  await widget.service.resetRequest(phone.text);
                                  if (context.mounted)
                                    notify(context, 'Reset code requested.');
                                } catch (e) {
                                  if (mounted) setState(() => error = '$e');
                                } finally {
                                  if (mounted) setState(() => busy = false);
                                }
                              },
                        child: const Text('Resend code'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
