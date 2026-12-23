import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';

import '../../../core/network/dio_factory.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/storage/secure_store.dart';
import 'models/scout_activity.dart';
import 'models/scout_anilist_season.dart';
import 'models/scout_config.dart';
import 'models/scout_library_item.dart';
import 'models/scout_schedule.dart';
import 'models/scout_search_item.dart';

typedef ScoutResult = ({
  String status,
  String message,
  List<ScoutSearchItem> candidates
});

class ScoutQrSession {
  ScoutQrSession(
      {required this.brand,
      required this.image,
      required Json data,
      this.status = 'waiting',
      Json confirmation = const {}})
      : data = Map.unmodifiable(data),
        confirmation = Map.unmodifiable(confirmation);

  final DriveBrand brand;
  final Uint8List image;
  final Json data, confirmation;
  final String status;

  ScoutQrSession copyWith({String? status, Json? data, Json? confirmation}) =>
      ScoutQrSession(
          brand: brand,
          image: image,
          data: data ?? this.data,
          status: status ?? this.status,
          confirmation: confirmation ?? this.confirmation);
}

typedef DiscoverBatch = ({List<Json> items, bool hasMore});

abstract class ScoutClient {
  Future<DiscoverBatch> discover(String category, int page, String? storage);
  bool get isMock;
  bool get hasToken;
  Future<void> saveToken(String token);
  Future<bool> hasCookie();
  Future<Json> health();
  Future<Json> bootstrap();
  Future<void> login(String username, String password);
  Future<List<ScoutSearchItem>> search(String query, ScoutSource source,
      {String? type, String? storage});
  Future<ScoutResult> acquire(Json parameters);
  Future<List<ScoutAniListSeason>> aniListSeasons(
      int anilistId, String? storage);
  Future<List<ScoutLibraryItem>> library(String? storage);
  Future<List<ScoutScheduleDay>> librarySchedule(
      DateTime start, String? storage,
      {bool refresh = false});
  Future<Json> retryWork(String id, String? storage);
  Future<Json> cancelAcquisition(String id, String? storage);
  Future<Json> cleanupWork(String id, String? storage);
  Future<Json> refetchWork(String id, String? storage, String message);
  Future<ScoutActivityFeed> activity(String? storage);
  Future<List<ScoutNotification>> notifications();
  Future<List<DateTime>> notificationMeta(String? storage);
  Future<void> cancel(String id);
  Future<void> retry(String id);
  Future<ScoutConfig> config();
  Future<ScoutConfig> updateConfig(Json inputs);
  Future<Json> patrol();
  Future<List<Json>> serviceHealth();
  Future<List<Json>> metadataHealth({bool refresh = false});
  Future<Json> attention(String? storage);
  Future<ScoutQrSession> startQr(DriveBrand brand);
  Future<ScoutQrSession> pollQr(ScoutQrSession session);
  Future<void> confirmQr(ScoutQrSession session);
  void close();
}

class ScoutApiClient implements ScoutClient {
  factory ScoutApiClient(String baseUrl, SecureStore storage, String scope,
      {String? token, Dio? dio}) {
    final cookies = PersistCookieJar(storage: _CookieStorage(storage, scope));
    return ScoutApiClient._(baseUrl, storage, scope, token,
        dio ?? DioFactory.create(baseUrl, cookies: cookies), cookies);
  }

  ScoutApiClient._(this.baseUrl, this._store, this._scope, this._token,
      this._dio, this._cookies);

  final String baseUrl, _scope;
  final SecureStore _store;
  final Dio _dio;
  final CookieJar _cookies;
  String? _token;

  static String tokenKey(String scope) => 'scout-token:$scope';
  static const agentAccess = '巡影接口需要登录，请登录巡影后重试。';

  @override
  bool get isMock => false;
  @override
  bool get hasToken => _token?.isNotEmpty ?? false;

  @override
  Future<void> saveToken(String token) async {
    final value = token.trim();
    if (value.isNotEmpty) await _agent('GET', 'config', candidateToken: value);
    if (value.isEmpty) {
      await _store.delete(tokenKey(_scope));
      _token = null;
    } else {
      await _store.write(tokenKey(_scope), value);
      _token = value;
    }
  }

  @override
  Future<bool> hasCookie() async =>
      (await _cookies.loadForRequest(Uri.parse(baseUrl)))
          .any((cookie) => cookie.name == 'mt_session');

  Future<Map<String, String>> posterHeaders(Uri uri) async {
    if (uri.origin != Uri.parse(baseUrl).origin) return const {};
    final cookies = await _cookies.loadForRequest(uri);
    return {
      if (hasToken) 'Authorization': 'Bearer $_token',
      if (cookies.isNotEmpty)
        'Cookie': cookies
            .map((cookie) => '${cookie.name}=${cookie.value}')
            .join('; '),
    };
  }

  Future<Json> _request(
    String method,
    String path, {
    Json? data,
    Json? query,
    String? bearer,
    bool agent = false,
    bool ambiguous = false,
    Duration? receiveTimeout,
  }) async {
    final response = await _dio.request<dynamic>(path,
        data: data,
        queryParameters: query,
        options: Options(
            method: method,
            receiveTimeout: receiveTimeout,
            headers: {
              if (bearer != null && bearer.isNotEmpty)
                'Authorization': 'Bearer $bearer'
            }));
    final status = response.statusCode ?? 0;
    final body = jsonMap(response.data);
    if (ambiguous && status == 409 && body['status'] == 'ambiguous') {
      return body;
    }
    if (agent &&
        (status == 401 || (status == 404 && body['status'] != 'not_found'))) {
      throw NetworkException(agentAccess, status: status);
    }
    if (status == 401 || (status >= 300 && status < 400 && status != 304)) {
      throw const NetworkException('巡影会话已失效，请重新登录巡影。', status: 401);
    }
    if (status < 200 ||
        status >= 300 ||
        body['ok'] == false ||
        response.data is! Map) {
      throw NetworkException(
          status >= 500
              ? NetworkException.serverErrorSummary(response.data) ??
                  '巡影请求失败，请检查实例地址或稍后重试。'
              : jsonString(body['error'],
                  jsonString(body['message'], '巡影请求失败，请检查实例地址或稍后重试。')),
          status: status);
    }
    return body;
  }

  Future<Json> _agent(String method, String action,
          {Json? data,
          Json? query,
          bool ambiguous = false,
          String? candidateToken}) =>
      _request(method, '/api/agent/$action',
          data: data,
          query: query,
          agent: true,
          bearer: candidateToken ?? _token,
          ambiguous: ambiguous);

  Json _workspace(String? storage) => {if (storage != null) 'w': storage};

  @override
  Future<Json> health() => _request('GET', '/api/health');
  @override
  Future<Json> bootstrap() => _request('GET', '/api/auth/bootstrap');
  @override
  Future<void> login(String username, String password) async {
    await _request('POST', '/api/auth/login',
        data: {'username': username, 'password': password});
  }

  @override
  Future<List<ScoutSearchItem>> search(String query, ScoutSource source,
      {String? type, String? storage}) async {
    final result = await _agent('GET', 'search', query: {
      'query': query,
      'source': source.name,
      if (storage != null) 'storageId': storage,
      if (source == ScoutSource.tmdb && type != null) 'type': type
    });
    return jsonList(result['items'])
        .whereType<Map>()
        .map((item) => ScoutSearchItem.fromJson(jsonMap(item)))
        .toList();
  }

  @override
  Future<List<ScoutAniListSeason>> aniListSeasons(
      int anilistId, String? storage) async {
    try {
      final result = await _agent('GET', 'anilist/$anilistId/seasons',
          query: {if (storage != null) 'storageId': storage});
      return jsonList(result['seasons'])
          .whereType<Map>()
          .map((item) => ScoutAniListSeason.fromJson(jsonMap(item)))
          .where((season) => season.seasonNumber > 0 && season.anilistId > 0)
          .toList(growable: false);
    } on NetworkException catch (error) {
      // Older Scout deployments expose the original single-entry acquire route.
      if (error.status == 404) return const [];
      rethrow;
    }
  }

  @override
  Future<DiscoverBatch> discover(String category, int page, String? storage) async {
    final body = await _agent('GET', 'discover', query: {
      'category': category, 'page': page, if (storage != null) 'storageId': storage,
    });
    return (
      items: jsonList(body['items']).whereType<Map>().map(jsonMap).toList(),
      hasMore: body['hasMore'] == true,
    );
  }

  @override
  Future<ScoutResult> acquire(Json parameters) async {
    final result =
        await _agent('POST', 'acquire', data: parameters, ambiguous: true);
    return (
      status: jsonString(result['status']),
      message: jsonString(result['message']),
      candidates: List<ScoutSearchItem>.unmodifiable(
          jsonList(result['candidates'])
              .whereType<Map>()
              .map((item) => ScoutSearchItem.fromJson(jsonMap(item)))),
    );
  }

  @override
  Future<Json> cancelAcquisition(String id, String? storage) =>
      _agent('POST', 'library/${Uri.encodeComponent(id)}/cancel-acquisition',
          data: {'storageId': storage});

  @override
  Future<Json> retryWork(String id, String? storage) =>
      _agent('POST', 'library/${Uri.encodeComponent(id)}/retry',
          data: {'storageId': storage});

  @override
  Future<Json> cleanupWork(String id, String? storage) =>
      _request('POST', '/api/library/${Uri.encodeComponent(id)}/cleanup',
          data: {'storageId': storage},
          agent: true,
          bearer: _token,
          receiveTimeout: const Duration(minutes: 3));

  @override
  Future<Json> refetchWork(String id, String? storage, String message) =>
      _agent('POST', 'library/${Uri.encodeComponent(id)}/refetch',
          data: {'storageId': storage, 'message': message});

  @override
  Future<List<ScoutLibraryItem>> library(String? storage) async {
    final reply = await _agent('GET', 'library',
        query: {if (storage != null) 'storageId': storage});
    return jsonList(reply['items'])
        .whereType<Map>()
        .map((item) => ScoutLibraryItem.fromJson(jsonMap(item)))
        .toList();
  }

  @override
  Future<List<ScoutScheduleDay>> librarySchedule(
      DateTime start, String? storage,
      {bool refresh = false}) async {
    try {
      final reply = await _request('GET', '/api/library/schedule',
          bearer: _token,
          receiveTimeout: const Duration(seconds: 90),
          query: {
            'start': scoutScheduleDate(start),
            'end': scoutScheduleDate(scoutScheduleDay(start, 6)),
            'tzOffset': DateTime.now().timeZoneOffset.inMinutes,
            if (refresh) 'refresh': '1',
            if (storage != null) 'storageId': storage,
          });
      return jsonList(reply['days'])
          .whereType<Map>()
          .map((day) => ScoutScheduleDay.fromJson(jsonMap(day)))
          .toList();
    } on NetworkException catch (error) {
      if (error.status == 404) {
        throw const NetworkException('当前巡影版本未提供追剧表，请升级巡影。', status: 404);
      }
      rethrow;
    }
  }

  @override
  Future<ScoutActivityFeed> activity(String? storage) async {
    try {
      return ScoutActivityFeed.fromJson(
          await _request('GET', '/api/activity', query: _workspace(storage)));
    } on NetworkException catch (error) {
      if (![401, 403, 404].contains(error.status)) rethrow;
      final feed = ScoutActivityFeed.fromJson(
          await _agent('GET', 'activity', query: {'limit': 30}),
          canManage: false);
      return storage == null
          ? feed
          : feed.copyWith(
              paused: feed.paused.where((item) => item.storageId == storage),
              active: feed.active.where((item) => item.storageId == storage));
    }
  }

  @override
  Future<List<ScoutNotification>> notifications() async =>
      ScoutActivityFeed.fromJson(
              await _agent('GET', 'activity', query: {'limit': 30}))
          .notifications;

  @override
  Future<List<DateTime>> notificationMeta(String? storage) async {
    final meta = await _request('GET', '/api/notifications/meta',
        query: _workspace(storage));
    return jsonList(meta['createdAts'])
        .whereType<String>()
        .map(DateTime.tryParse)
        .whereType<DateTime>()
        .toList();
  }

  @override
  Future<void> cancel(String id) => _manage('cancel', 'cancelled', id);
  @override
  Future<void> retry(String id) => _manage('retry', 'retried', id);

  Future<void> _manage(String action, String expected, String id) async {
    final reply =
        await _request('POST', '/api/activity/$action', data: {'runId': id});
    if (reply['status'] != expected) {
      throw const NetworkException('任务状态已变化，请刷新活动列表。');
    }
  }

  @override
  Future<ScoutConfig> config() async =>
      ScoutConfig.fromJson(await _agent('GET', 'config'));

  @override
  Future<ScoutConfig> updateConfig(Json inputs) async {
    final data = configPatch(inputs);
    final response = await _agent('PUT', 'config', data: data);
    return ScoutConfig.fromJson(jsonMap(response['config']));
  }

  static Json configPatch(Json inputs) {
    Object? clean(Object? value) {
      if (value is String && value.contains('***')) return null;
      if (value is Map) {
        return {
          for (final entry in jsonMap(value).entries)
            if (clean(entry.value) case final Object cleaned)
              entry.key: cleaned,
        };
      }
      return value;
    }

    const allowed = [
      'llm',
      'qualityPreference',
      'preferredLanguage',
      'dailySweepTime',
      'pansouBaseUrl',
      'prowlarr',
      'tmdbApiKey',
      'push'
    ];
    return {
      for (final key in allowed)
        if (clean(inputs[key]) case final Object value)
          if (value is! Map || value.isNotEmpty) key: value,
    };
  }

  @override
  Future<Json> patrol() => _agent('POST', 'patrol');

  @override
  Future<List<Json>> serviceHealth() async {
    try {
      final body = await _agent('GET', 'service-health');
      return jsonList(body['services']).whereType<Map>().map(jsonMap).toList();
    } on NetworkException catch (e) {
      if (e.status == 404) return const [];
      rethrow;
    }
  }

  @override
  Future<List<Json>> metadataHealth({bool refresh = false}) async =>
      jsonList((await _request('GET', '/api/metadata-health',
              query: refresh ? {'refresh': 1} : null,
              receiveTimeout: const Duration(seconds: 12)))['services'])
          .whereType<Map>()
          .map(jsonMap)
          .toList();

  @override
  Future<Json> attention(String? storage) =>
      _request('GET', '/api/settings/attention',
          query: {..._workspace(storage), 'items': 1});

  String _qrPath(DriveBrand brand) => '/api/${brand.path}/qrcode';

  @override
  Future<ScoutQrSession> startQr(DriveBrand brand) async {
    final path = _qrPath(brand);
    final data = jsonMap((await _request('POST', path))['session']);
    final query = brand == DriveBrand.pan115
        ? {'uid': data['uid']}
        : {'content': data['qrcodeContent']};
    final image = await _dio.get<List<int>>('$path/image',
        queryParameters: query,
        options: Options(responseType: ResponseType.bytes));
    if (image.statusCode != 200 || image.data == null || image.data!.isEmpty) {
      throw const NetworkException('二维码加载失败，请重新获取。');
    }
    return ScoutQrSession(
        brand: brand, image: Uint8List.fromList(image.data!), data: data);
  }

  @override
  Future<ScoutQrSession> pollQr(ScoutQrSession session) async {
    final path = '${_qrPath(session.brand)}/status';
    final data = session.data;
    final Json reply = switch (session.brand) {
      DriveBrand.pan115 => await _request('GET', path,
          query: {
            'uid': data['uid'],
            'time': data['time'],
            'sign': data['sign']
          },
          receiveTimeout: const Duration(seconds: 40)),
      DriveBrand.quark =>
        await _request('GET', path, query: {'token': data['token']}),
      DriveBrand.pan123 =>
        await _request('POST', path, data: {'uniID': data['uniID']}),
      DriveBrand.tianyi =>
        await _request('POST', path, data: {'session': data}),
    };
    final updated = reply['cookies'] == null
        ? data
        : {...data, 'cookies': reply['cookies']};
    var status = jsonString(reply['status'], 'waiting');
    if (session.brand == DriveBrand.pan123 &&
        status == 'confirmed' &&
        reply['token'] == null) {
      status = 'scanned';
    }
    return session.copyWith(status: status, data: updated, confirmation: reply);
  }

  @override
  Future<void> confirmQr(ScoutQrSession session) async {
    final reply = session.confirmation;
    final data = switch (session.brand) {
      DriveBrand.pan115 => {'session': session.data},
      DriveBrand.quark => {'serviceTicket': reply['serviceTicket']},
      DriveBrand.pan123 => {'token': reply['token']},
      DriveBrand.tianyi => {
          'session': session.data,
          'redirectUrl': reply['redirectUrl']
        },
    };
    await _request('POST', '${_qrPath(session.brand)}/confirm', data: data);
  }

  @override
  void close() => _dio.close(force: true);
}

class _CookieStorage extends Storage {
  const _CookieStorage(this.store, this.scope);
  final SecureStore store;
  final String scope;
  String _key(String key) => 'scout-cookie:$scope:$key';

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}
  @override
  Future<String?> read(String key) => store.read(_key(key));
  @override
  Future<void> write(String key, String value) => store.write(_key(key), value);
  @override
  Future<void> delete(String key) => store.delete(_key(key));
  @override
  Future<void> deleteAll(List<String> keys) async {
    await Future.wait(keys.map(delete));
  }
}
