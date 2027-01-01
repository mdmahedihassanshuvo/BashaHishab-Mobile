import 'package:flutter/material.dart';

import 'core/api_client.dart';
import 'models/account.dart';
import 'services/auth_service.dart';
import 'services/household_service.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/password_screen.dart';
import 'features/home/home_shell.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BashaHishabApp());
}

class BashaHishabApp extends StatefulWidget {
  const BashaHishabApp({super.key, this.api, this.sessionStore});
  final ApiClient? api;
  final SessionStore? sessionStore;
  @override
  State<BashaHishabApp> createState() => _BashaHishabAppState();
}

class _BashaHishabAppState extends State<BashaHishabApp> {
  late final ApiClient api;
  late final AuthService auth;
  late final HouseholdService household;
  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  Account? account;
  bool loading = true;
  Object? startupError;
  ThemeMode mode = ThemeMode.system;
  @override
  void initState() {
    super.initState();
    api = widget.api ?? ApiClient();
    auth = AuthService(api, store: widget.sessionStore);
    household = HouseholdService(api);
    restore();
  }

  Future<void> restore() async {
    setState(() {
      loading = true;
      startupError = null;
    });
    try {
      final a = await auth.restore();
      if (mounted) setState(() => account = a);
    } catch (e) {
      if (mounted) setState(() => startupError = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void onAccount(Account a) {
    if (mounted) setState(() => account = a);
  }

  Future<void> logout() async {
    final revoked = await auth.logout();
    if (!mounted) return;
    setState(() => account = null);
    if (!revoked) {
      messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text(
            'Signed out on this device. Server revocation could not be confirmed.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  ThemeData theme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff087e78),
      brightness: brightness,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BashaHishab',
    scaffoldMessengerKey: messengerKey,
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    themeMode: mode,
    home: loading
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : startupError != null
        ? Scaffold(
            body: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LoadingFailure(error: startupError!, retry: restore),
                TextButton(
                  onPressed: () async {
                    api.clear();
                    await auth.store.delete();
                    if (mounted) setState(() => startupError = null);
                  },
                  child: const Text('Sign in again'),
                ),
              ],
            ),
          )
        : account == null
        ? AuthScreen(service: auth, onLogin: onAccount)
        : account!.mustChangePassword
        ? PasswordScreen(
            service: auth,
            onChanged: onAccount,
            requiredChange: true,
            onLogout: logout,
          )
        : HomeShell(
            key: ValueKey(account!.id),
            account: account!,
            service: household,
            auth: auth,
            onLogout: logout,
            onAccountChanged: onAccount,
            onTheme: () => setState(
              () => mode = mode == ThemeMode.dark
                  ? ThemeMode.light
                  : ThemeMode.dark,
            ),
          ),
  );
}
