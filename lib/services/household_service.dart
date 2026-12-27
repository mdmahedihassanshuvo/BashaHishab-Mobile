import '../core/api_client.dart';
import '../core/formatters.dart';

class HouseholdService {
  HouseholdService(this.api);
  final ApiClient api;

  static const resources = {
    'houses',
    'rooms',
    'residents',
    'deposits',
    'expenses',
    'meals',
  };

  String _path(String resource, [int? id]) {
    if (!resources.contains(resource)) throw ArgumentError('Unknown resource');
    return '/api/$resource/${id == null ? '' : '$id/'}';
  }

  Future<List<Json>> list(
    String resource, {
    int? houseId,
    String? month,
    int? residentId,
  }) async {
    final data = records(
      await api.request(
        'GET',
        _path(resource),
        query: {
          if (houseId != null) 'house_id': '$houseId',
          if (month != null) 'month': month,
          if (residentId != null) 'resident_id': '$residentId',
        },
      ),
    );
    // Deposits are not month-filtered by the current Django endpoint.
    return resource == 'deposits' && month != null
        ? data.where((v) => '${v['deposit_date']}'.startsWith(month)).toList()
        : data;
  }

  Future<Json> save(String resource, Json data, {int? id}) async => object(
    await api.request(
      id == null ? 'POST' : 'PATCH',
      _path(resource, id),
      body: data,
    ),
  );
  Future<void> remove(String resource, int id) async {
    await api.request('DELETE', _path(resource, id));
  }

  Future<List<Json>> saveDailyMeals(Json data) async =>
      records(await api.request('POST', '/api/meals/bulk/', body: data));
  Future<Json> summary(String month, int houseId) async => object(
    await api.request(
      'GET',
      '/api/meals/summary/',
      query: {'month': month, 'house_id': '$houseId'},
    ),
  );
  Future<Json> statement(String month) async => object(
    await api.request(
      'GET',
      '/api/residents/me/statement/',
      query: {'month': month},
    ),
  );
}
