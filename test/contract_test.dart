import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:bashahishab_mobile/core/api_client.dart';
import 'package:bashahishab_mobile/core/formatters.dart';
import 'package:bashahishab_mobile/models/account.dart';
import 'package:bashahishab_mobile/services/household_service.dart';
import 'package:bashahishab_mobile/services/report_service.dart';

void main() {
  test('three role tiers and first-login flag decode from backend', () {
    final base = {'id': 1, 'full_name': 'Test', 'must_change_password': true};
    expect(
      Account.fromJson({...base, 'is_superuser': true, 'is_manager': true})
          .role,
      AccountRole.administrator,
    );
    expect(
      Account.fromJson({...base, 'is_manager': true}).canManageFinance,
      true,
    );
    final resident = Account.fromJson(base);
    expect(resident.role, AccountRole.resident);
    expect(resident.canManage, false);
    expect(resident.mustChangePassword, true);
  });

  test(
    'meal sheet includes dates, zeroes and total; uses backend recorded meals',
    () {
      final (headers, rows) = mealSheet(
        DateTime(2026, 2),
        [
          {'id': 7, 'name': 'Test'},
        ],
        [
          {'resident': 7, 'meal_date': '2026-02-01', 'meal_count': '3.00'},
          {
            'resident': 7,
            'meal_date': '2026-02-02',
            'meal_count': '9.00',
            'is_active': false,
          },
        ],
      );
      expect(headers, ['Date', 'Test']);
      expect(rows.length, 29);
      expect(rows.first, ['2026-02-01', '3']);
      expect(rows[1], ['2026-02-02', '0']);
      expect(rows.last, ['Total', '3']);
    },
  );

  test('statement uses backend allocations without recomputing balances', () {
    final (_, rows) = categoryStatement({
      'deposits': {'house_rent': '100.00'},
      'allocated_expenses': {'house_rent': '75.01'},
      'balance': {'house_rent': '24.99'},
    });
    expect(rows.first, ['House rent', '100.00', '75.01', '24.99']);
  });

  test(
    'session CSRF, cookies, bearer refresh, deposit filter, CRUD and logout',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final root = 'http://127.0.0.1:${server.port}';
      final requests = <String>[];
      final bodies = <Json>[];
      bool refreshed = false;
      server.listen((req) async {
        final response = req.response;
        response.headers.contentType = ContentType.json;
        final path = req.uri.path;
        requests.add('${req.method} $path');
        final raw = await utf8.decoder.bind(req).join();
        if (raw.isNotEmpty) bodies.add(object(jsonDecode(raw)));
        void result(dynamic value, {int status = 200}) {
          response.statusCode = status;
          if (status != 204) response.write(jsonEncode(value));
          response.close();
        }

        if (path == '/api/auth/csrf/') {
          response.cookies.add(Cookie('csrftoken', 'csrf-cookie')..path = '/');
          result({'csrfToken': 'masked-token'});
          return;
        }
        if ([
          '/api/auth/login/',
          '/api/auth/refresh/',
          '/api/auth/logout/',
        ].contains(path)) {
          expect(req.headers.value('X-CSRFToken'), 'masked-token');
          expect(req.headers.value('Origin'), root);
          expect(req.cookies.any((c) => c.name == 'csrftoken'), true);
          if (path != '/api/auth/login/')
            expect(
              req.cookies.any((c) => c.name == ApiClient.refreshCookie),
              true,
            );
          if (path == '/api/auth/logout/') {
            response.cookies.add(
              Cookie(ApiClient.refreshCookie, '')
                ..path = '/api/auth/'
                ..maxAge = 0,
            );
            result(null, status: 204);
            return;
          }
          if (path == '/api/auth/login/')
            response.cookies.add(
              Cookie(ApiClient.refreshCookie, 'refresh-token')
                ..path = '/api/auth/'
                ..httpOnly = true,
            );
          else
            refreshed = true;
          result({
            'access': refreshed ? 'new-access' : 'old-access',
            'user': {
              'id': 1,
              'full_name': 'Test',
              'is_manager': true,
              'is_superuser': false,
              'must_change_password': false,
            },
          });
          return;
        }
        expect(
          req.cookies.any((c) => c.name == ApiClient.refreshCookie),
          false,
        );
        if (!refreshed) {
          result({'detail': 'expired token'}, status: 401);
          return;
        }
        expect(req.headers.value('authorization'), 'Bearer new-access');
        if (path == '/api/deposits/' && req.method == 'GET') {
          result([
            {'id': 1, 'deposit_date': '2026-12-01'},
            {'id': 2, 'deposit_date': '2026-11-30'},
          ]);
          return;
        }
        if (req.method == 'DELETE') {
          result(null, status: 204);
          return;
        }
        if (path == '/api/meals/bulk/') {
          result([
            {'id': 3},
          ], status: 201);
          return;
        }
        result({'id': 5}, status: req.method == 'POST' ? 201 : 200);
      });
      final api = ApiClient(baseUrl: root);
      final service = HouseholdService(api);
      addTearDown(() async {
        api.close();
        await server.close(force: true);
      });
      expect(
        (await api.login('01000000000', 'test-password')).role,
        AccountRole.manager,
      );
      expect((await service.list('deposits', month: '2026-12')).length, 1);
      expect(refreshed, true);
      await service.save('deposits', {
        'house_id': 1,
        'resident': 3,
        'amount': '10.00',
      });
      await service.save('deposits', {'amount': '12.00'}, id: 5);
      await service.remove('deposits', 5);
      await service.saveDailyMeals({
        'house_id': 1,
        'meal_date': '2026-12-01',
        'entries': [
          {'resident': 3, 'meal_count': '2'},
        ],
      });
      await api.logout();
      expect(api.account, isNull);
      expect(api.savedRefresh, isNull);
      expect(
        requests,
        containsAll([
          'POST /api/deposits/',
          'PATCH /api/deposits/5/',
          'DELETE /api/deposits/5/',
          'POST /api/meals/bulk/',
        ]),
      );
      expect(bodies.any((b) => b['amount'] == '12.00'), true);
    },
  );
}
