// Run against a disposable seeded copy of the original Django backend only.
import 'dart:io';

import 'package:bashahishab_mobile/core/api_client.dart';
import 'package:bashahishab_mobile/core/formatters.dart';
import 'package:bashahishab_mobile/models/account.dart';
import 'package:bashahishab_mobile/services/household_service.dart';

void require(bool condition, String description) {
  if (!condition) throw StateError('FAIL: $description');
  stdout.writeln('PASS: $description');
}

Future<void> rejected(
  Future<dynamic> Function() action,
  int status,
  String name,
) async {
  try {
    await action();
  } on ApiException catch (e) {
    require(e.status == status, name);
    return;
  }
  throw StateError('FAIL: $name (unexpected success)');
}

Future<void> main() async {
  final base =
      Platform.environment['LOCAL_TEST_API'] ?? 'http://127.0.0.1:8765';
  if (Uri.parse(base).host != '127.0.0.1')
    throw StateError('Use a disposable local API only.');
  final admin = ApiClient(baseUrl: base),
      manager = ApiClient(baseUrl: base),
      resident = ApiClient(baseUrl: base),
      other = ApiClient(baseUrl: base);
  final a = HouseholdService(admin),
      m = HouseholdService(manager),
      r = HouseholdService(resident);
  try {
    require(
      (await admin.login('01000000001', 'TestAdmin.1234')).role ==
          AccountRole.administrator,
      'admin login',
    );
    require(
      (await manager.login('01000000002', 'TestManager.1234')).role ==
          AccountRole.manager,
      'manager login',
    );
    require(
      (await other.login('01000000003', 'TestManager.1234')).role ==
          AccountRole.manager,
      'second manager login',
    );
    final house = await m.save('houses', {
      'name': 'Fixture house',
      'address': 'Test location',
      'currency': 'BDT',
      'house_rules': 'Fixtures only',
    });
    final hid = house['id'] as int;
    final room = await m.save('rooms', {
      'house': hid,
      'room_number': 'A',
      'capacity': 3,
      'fixed_rent': '100.00',
    });
    final rid = room['id'] as int;
    require(
      (await a.list('houses')).any((h) => h['id'] == hid),
      'admin sees managed houses',
    );
    require(
      (await HouseholdService(other).list('houses')).isEmpty,
      'other manager isolated',
    );
    await rejected(
      () => m.save('houses', {
        'name': 'Second',
        'address': 'Fixture',
        'currency': 'BDT',
      }),
      400,
      'manager one-house limit',
    );
    final person = await m.save('residents', {
      'house': hid,
      'room': rid,
      'name': 'Fixture resident',
      'phone': '01000000004',
      'email': 'fixture@example.invalid',
      'join_date': '2026-12-01',
    });
    final pid = person['id'] as int;
    require(
      (await m.list('residents')).any((x) => x['id'] == pid),
      'manager creates resident',
    );
    final first = await resident.login('01000000004', 'TestResident.1234');
    require(
      first.role == AccountRole.resident && first.mustChangePassword,
      'resident first-login flag',
    );
    await rejected(() => r.list('deposits'), 403, 'first login ledger blocked');
    await resident.request(
      'POST',
      '/api/auth/password/change/',
      body: {
        'current_password': 'TestResident.1234',
        'new_password': 'NewFixture.9876',
      },
    );
    require(
      !(await resident.refresh()).mustChangePassword,
      'mandatory change completes',
    );
    await m.save('residents', {
      'email': 'fixture.updated@example.invalid',
    }, id: pid);
    final deposit = await m.save('deposits', {
      'house_id': hid,
      'resident': pid,
      'category': 'house_rent',
      'amount': '100.00',
      'deposit_date': '2026-12-01',
      'note': 'Fixture',
    });
    await m.save('deposits', {'amount': '120.00'}, id: deposit['id'] as int);
    require(
      (await r.list('deposits', month: '2026-12')).length == 1,
      'resident sees own updated deposit',
    );
    final food = await m.save('expenses', {
      'house_id': hid,
      'category': 'food',
      'expense_date': '2026-12-01',
      'items': [
        {'item_name': 'Rice', 'amount': '12.00'},
        {'item_name': 'Vegetables', 'amount': '8.00'},
      ],
    });
    require(number(food['amount']) == 20, 'food total calculated by server');
    await m.save('expenses', {
      'house_id': hid,
      'category': 'house_rent',
      'expense_date': '2026-12-01',
      'amount': '100.00',
    });
    final meals = await m.saveDailyMeals({
      'house_id': hid,
      'meal_date': '2026-12-01',
      'entries': [
        {'resident': pid, 'meal_count': '2'},
      ],
    });
    await m.saveDailyMeals({
      'house_id': hid,
      'meal_date': '2026-12-01',
      'entries': [
        {'resident': pid, 'meal_count': '3'},
      ],
    });
    require(
      (await r.list('meals', month: '2026-12')).length == 1,
      'meal batch updates rather than duplicates',
    );
    final statement = await r.statement('2026-12');
    require(
      number(object(statement['resident'])['total_balance']) == 0,
      'resident statement matches exact backend calculation',
    );
    final summary = await m.summary('2026-12', hid);
    require(
      number(object(summary['totals'])['meal_count']) == 3,
      'manager monthly summary',
    );
    await rejected(
      () => r.save('deposits', {
        'resident': pid,
        'category': 'food',
        'amount': '1',
        'deposit_date': '2026-12-02',
      }),
      403,
      'resident cannot write deposit',
    );
    await rejected(
      () => r.list('expenses'),
      403,
      'resident cannot read household expenses',
    );
    await rejected(
      () => HouseholdService(other).summary('2026-12', hid),
      404,
      'second manager cannot access others summary',
    );
    await m.remove('meals', meals.first['id'] as int);
    await m.remove('deposits', deposit['id'] as int);
    await m.remove('expenses', food['id'] as int);
    require(
      (await r.list('deposits')).isEmpty,
      'manager delete reflected on resident',
    );
    final auth = await manager.refresh();
    require(auth.role == AccountRole.manager, 'refresh cookie/session');
    await manager.logout();
    require(
      manager.account == null && manager.savedRefresh == null,
      'logout clears client',
    );
    await resident.logout();
    await admin.logout();
    await other.logout();
  } finally {
    admin.close();
    manager.close();
    resident.close();
    other.close();
  }
}
