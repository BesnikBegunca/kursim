import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';

/// Run with: flutter run --dart-define=API_URL=https://your-app.up.railway.app
/// Default works for the Android emulator talking to a backend on your PC.
const String apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');

const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// Optional: --dart-define=SUPPORT_EMAIL=you@example.com shows a "Na shkruaj" button in Profili.
const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

class Api {
  Api._();
  static final Api instance = Api._();

  final http.Client _client = http.Client();
  String? _deviceId;

  Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString('device_id');
    if (_deviceId == null) {
      _deviceId = const Uuid().v4();
      await prefs.setString('device_id', _deviceId!);
    }
    return _deviceId!;
  }

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? query, Object? body}) async {
    final uri = Uri.parse('$apiUrl$path').replace(queryParameters: query);
    final headers = {
      'X-Device-Id': await deviceId(),
      'Content-Type': 'application/json',
    };
    final http.Response r;
    try {
      switch (method) {
        case 'POST':
          r = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {}));
          break;
        case 'PUT':
          r = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {}));
          break;
        case 'DELETE':
          r = await _client.delete(uri, headers: headers);
          break;
        default:
          r = await _client.get(uri, headers: headers);
      }
    } catch (_) {
      throw ApiException('Nuk ka lidhje me serverin.');
    }
    if (r.statusCode >= 400) {
      throw ApiException('Gabim nga serveri (${r.statusCode}).');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<List<Store>> stores() async =>
      (await _send('GET', '/stores') as List).map((j) => Store.fromJson(j)).toList();

  Future<DealSummary> summary() async => DealSummary.fromJson(await _send('GET', '/summary'));

  Future<List<ProductCategory>> categories() async =>
      (await _send('GET', '/categories') as List).map((j) => ProductCategory.fromJson(j)).toList();

  Future<List<Product>> products({
    String? q,
    String? store,
    List<String> stores = const [],
    String? category,
    String deal = 'discounted',
    String sort = 'best',
    int offset = 0,
  }) async {
    final query = <String, String>{'deal': deal, 'sort': sort, 'offset': '$offset'};
    if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
    if (store != null) query['store'] = store;
    if (store == null && stores.isNotEmpty) query['stores'] = stores.join(',');
    if (category != null) query['category'] = category;
    final list = await _send('GET', '/products', query: query) as List;
    return list.map((j) => Product.fromJson(j)).toList();
  }

  Future<ProductDetail> product(int id) async =>
      ProductDetail.fromJson(await _send('GET', '/products/$id'));

  Future<List<PricePoint>> history(int id, int days) async =>
      (await _send('GET', '/products/$id/history', query: {'days': '$days'}) as List)
          .map((j) => PricePoint.fromJson(j))
          .toList();

  Future<(Product, List<Alternative>)> compare(int id, {int minScore = 60}) async {
    final j = await _send('GET', '/products/$id/compare', query: {'min_score': '$minScore'});
    return (
      Product.fromJson(j['product']),
      (j['alternatives'] as List).map((a) => Alternative.fromJson(a)).toList(),
    );
  }

  Future<NotifySettings> registerDevice({String? pushToken, String? platform}) async =>
      NotifySettings.fromJson(
          await _send('POST', '/device', body: {'push_token': pushToken, 'platform': platform}));

  Future<LiveInfo> live(int id) async => LiveInfo.fromJson(await _send('GET', '/products/$id/live'));

  Future<NotifySettings> saveSettings(NotifySettings s) async =>
      NotifySettings.fromJson(await _send('PUT', '/device/settings', body: s.toJson()));

  Future<List<Watch>> watches() async =>
      (await _send('GET', '/watches') as List).map((j) => Watch.fromJson(j)).toList();

  Future<Watch> watch(int productId, {double? targetPrice, String? size}) async =>
      Watch.fromJson(await _send('POST', '/watches',
          body: {'product_id': productId, 'target_price': targetPrice, 'size': size}));

  Future<void> unwatch(int productId) => _send('DELETE', '/watches/$productId');

  Future<List<AlertItem>> alerts() async =>
      (await _send('GET', '/alerts') as List).map((j) => AlertItem.fromJson(j)).toList();

  Future<void> markAlertsRead() => _send('POST', '/alerts/read');
}
