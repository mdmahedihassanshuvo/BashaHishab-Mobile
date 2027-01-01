import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bashahishab_mobile/core/api_client.dart';
import 'package:bashahishab_mobile/models/account.dart';
import 'package:bashahishab_mobile/services/auth_service.dart';
import 'package:bashahishab_mobile/services/household_service.dart';
import 'package:bashahishab_mobile/features/auth/auth_screen.dart';
import 'package:bashahishab_mobile/features/auth/password_screen.dart';
import 'package:bashahishab_mobile/features/home/home_shell.dart';
import 'package:bashahishab_mobile/core/formatters.dart';

class _EmptyHousehold extends HouseholdService {
  _EmptyHousehold(super.api);
  @override
  Future<List<Json>> list(
    String resource, {
    int? houseId,
    String? month,
    int? residentId,
  }) async => [];
}

void main() {
  late ApiClient api;
  setUp(() => api = ApiClient());
  tearDown(() => api.close());
  testWidgets('native login shows signup and forgot password at phone size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(service: AuthService(api), onLogin: (_) {}),
      ),
    );
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    await tester.ensureVisible(find.text('Remember me'));
    await tester.tap(find.text('Remember me'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Remember me'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('required password screen prevents navigation to dashboard', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordScreen(
          service: AuthService(api),
          requiredChange: true,
          onChanged: (_) {},
        ),
      ),
    );
    expect(
      find.text(
        'For your security, replace your temporary password before accessing the app.',
      ),
      findsOneWidget,
    );
    expect(find.text('Update password'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });
  for (final role in AccountRole.values) {
    testWidgets('role ${role.name} navigation is scoped', (tester) async {
      final account = Account(
        id: 1,
        name: 'Fixture user',
        role: role,
        mustChangePassword: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            account: account,
            service: _EmptyHousehold(api),
            auth: AuthService(api),
            onLogout: () async {},
            onAccountChanged: (_) {},
            onTheme: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      if (role == AccountRole.resident) {
        expect(find.text('Statement'), findsWidgets);
        expect(find.text('Houses'), findsNothing);
        expect(find.text('Expenses'), findsNothing);
      } else {
        expect(find.text('Houses'), findsWidgets);
        expect(find.text('Rooms'), findsWidgets);
        expect(find.text('Residents'), findsWidgets);
        if (role == AccountRole.administrator)
          expect(find.text('Expenses'), findsNothing);
        else
          expect(find.text('Expenses'), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
