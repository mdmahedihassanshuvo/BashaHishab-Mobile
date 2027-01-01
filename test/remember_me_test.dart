import 'package:flutter_test/flutter_test.dart';
import 'package:bashahishab_mobile/core/api_client.dart';
import 'package:bashahishab_mobile/models/account.dart';
import 'package:bashahishab_mobile/services/auth_service.dart';

class MemorySessionStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
  @override
  Future<void> delete() async => value = null;
}

class FixtureApi extends ApiClient {
  String? token;
  static const fixture = Account(
    id: 1,
    name: 'Fixture',
    role: AccountRole.resident,
    mustChangePassword: false,
  );

  @override
  String? get savedRefresh => token;

  @override
  Future<Account> login(String phone, String password) async {
    token = 'fixture-refresh-token';
    account = fixture;
    return fixture;
  }

  @override
  void restoreRefresh(String value) => token = value;

  @override
  Future<Account> refresh() async {
    if (token == null) throw const ApiException(401, 'Session expired.');
    account = fixture;
    return fixture;
  }

  @override
  void clear() {
    token = null;
    super.clear();
  }

  @override
  Future<void> logout() async => clear();
}

class OfflineLogoutApi extends FixtureApi {
  @override
  Future<void> logout() async {
    throw const ApiException(0, 'No connection.');
  }
}

void main() {
  test(
    'unchecked remember me does not persist and clears stale session',
    () async {
      final store = MemorySessionStore()..value = 'old-session';
      final api = FixtureApi();
      final restarted = FixtureApi();
      addTearDown(api.close);
      addTearDown(restarted.close);
      final service = AuthService(api, store: store);
      final account = await service.login('01000000001', 'fixture-password');
      expect(account.id, 1);
      expect(api.savedRefresh, 'fixture-refresh-token');
      expect(store.value, isNull);
      expect(await AuthService(restarted, store: store).restore(), isNull);
    },
  );

  test(
    'checked remember me saves refresh only, restores and clears on logout',
    () async {
      final store = MemorySessionStore();
      final api = FixtureApi();
      final restarted = FixtureApi();
      addTearDown(api.close);
      addTearDown(restarted.close);
      final service = AuthService(api, store: store);
      await service.login('01000000001', 'fixture-password', rememberMe: true);
      expect(store.value, 'fixture-refresh-token');
      expect(store.value, isNot('fixture-password'));
      final restored = AuthService(restarted, store: store);
      expect((await restored.restore())?.id, 1);
      expect(await restored.logout(), isTrue);
      expect(store.value, isNull);
    },
  );
  test(
    'offline logout clears remembered session and in-memory state',
    () async {
      final store = MemorySessionStore();
      final api = OfflineLogoutApi();
      final restarted = FixtureApi();
      addTearDown(api.close);
      addTearDown(restarted.close);
      final service = AuthService(api, store: store);
      await service.login('01000000001', 'fixture-password', rememberMe: true);
      expect(store.value, 'fixture-refresh-token');
      expect(await service.logout(), isFalse);
      expect(store.value, isNull);
      expect(api.account, isNull);
      expect(api.savedRefresh, isNull);
      expect(await AuthService(restarted, store: store).restore(), isNull);
    },
  );
}
