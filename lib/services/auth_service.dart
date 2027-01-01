import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api_client.dart';
import '../core/formatters.dart';
import '../models/account.dart';

abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureSessionStore implements SessionStore {
  const SecureSessionStore();
  static const _storage = FlutterSecureStorage();
  static const _key = 'bashahishab_refresh_session';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> delete() => _storage.delete(key: _key);
}

class AuthService {
  AuthService(this.api, {SessionStore? store})
    : store = store ?? const SecureSessionStore();
  final ApiClient api;
  final SessionStore store;
  Future<Account?> restore() async {
    final value = await store.read();
    if (value == null) return null;
    api.restoreRefresh(value);
    try {
      return await api.refresh();
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 403) {
        await store.delete();
        return null;
      }
      rethrow;
    }
  }

  Future<Account> login(
    String phone,
    String password, {
    bool rememberMe = false,
  }) async {
    // Clear any old persisted session before starting a new sign-in.
    // The password is never written to storage.
    await store.delete();
    final account = await api.login(phone.trim(), password);
    final refresh = api.savedRefresh;
    if (rememberMe && refresh != null) {
      await store.write(refresh);
    }
    return account;
  }

  Future<void> register(Json data) async {
    await api.authPost('register', data);
  }

  Future<void> resetRequest(String phone) async {
    await api.authPost('password/reset', {'phone': phone.trim()});
  }

  Future<void> resetConfirm(String phone, String otp, String password) async {
    await api.authPost('password/reset/confirm', {
      'phone': phone.trim(),
      'otp': otp.trim(),
      'new_password': password,
    });
  }

  Future<Account> changePassword(String current, String next) async {
    await api.request(
      'POST',
      '/api/auth/password/change/',
      body: {'current_password': current, 'new_password': next},
    );
    return api.refresh();
  }

  /// Clears this device's session even if the network cannot revoke it.
  /// Returns false if server-side logout could not be confirmed.
  Future<bool> logout() async {
    await store.delete();
    try {
      await api.logout();
      return true;
    } on ApiException {
      return false;
    } finally {
      api.clear();
    }
  }
}
