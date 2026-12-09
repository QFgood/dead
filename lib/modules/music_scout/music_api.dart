import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/dio_factory.dart';
import '../../core/network/network_exceptions.dart';

final musicApiProvider =
    Provider.autoDispose.family<MusicApi, String>((ref, url) {
  final api = MusicApi(url);
  ref.onDispose(api.close);
  return api;
});

@immutable
class MusicTrack {
  MusicTrack.fromJson(Json data)
      : id = jsonString(data['id']),
        token = jsonString(data['token']),
        libraryKey = jsonString(data['library_key']),
        title = jsonString(data['song_name'], '未命名歌曲'),
        singers = jsonString(data['singers']),
        album = jsonString(data['album']),
        source = jsonString(data['source']),
        ext = jsonString(data['ext']).toUpperCase(),
        cover = jsonString(data['cover_url']),
        size = jsonInt(data['file_size_bytes']),
        sizeLabel = jsonString(data['file_size']),
        seconds = double.tryParse('${data['duration_s']}')?.round(),
        durationLabel = jsonString(data['duration']),
        bitrate = _readBitrate(data['bitrate']),
        status = jsonString(data['library_status'], 'none'),
        trackId = jsonString(data['library_track_id']);

  final String id,
      token,
      title,
      singers,
      album,
      source,
      ext,
      cover,
      status,
      trackId;
  final String sizeLabel, durationLabel, libraryKey;
  final int? size, seconds, bitrate;

  static int? _readBitrate(dynamic value) {
    final input = value?.toString() ?? '';
    final number =
        double.tryParse(RegExp(r'\d+(\.\d+)?').stringMatch(input) ?? '');
    return number == null
        ? null
        : (number >= 10000 ? number / 1000 : number).round();
  }

  String get quality {
    if (ext == 'FLAC' || ext == 'WAV') return ext;
    return bitrate != null && bitrate! >= 128 ? '${bitrate}K' : ext;
  }

  String get attribution =>
      [singers, album].where((s) => s.isNotEmpty).join(' · ');

  String get fileSize =>
      size == null ? sizeLabel : '${(size! / 1048576).toStringAsFixed(1)} MB';
  String get duration =>
      seconds == null ? durationLabel : musicTime(Duration(seconds: seconds!));
}

String musicTime(Duration time) =>
    '${time.inMinutes}:${(time.inSeconds % 60).toString().padLeft(2, '0')}';

@immutable
class MusicJob {
  MusicJob.fromJson(Json data)
      : id = jsonString(data['id']),
        token = jsonString(data['token']),
        libraryKey = jsonString(data['library_key']),
        title = jsonString(data['song_name']),
        singers = jsonString(data['singers']),
        status = jsonString(data['status']),
        error = jsonString(data['error']),
        progress = (jsonInt(data['progress']) ?? 0).clamp(0, 100);
  final String id, token, title, singers, status, error, libraryKey;
  final int progress;
  bool get active =>
      const {'queued', 'downloading', 'uploading'}.contains(status);
  String get label => switch (status) {
        'queued' => '排队中',
        'downloading' => '下载中',
        'uploading' => '上传夸克中',
        'done' => '已完成',
        'failed' => '失败',
        _ => status,
      };
}

class MusicApi {
  MusicApi(this.baseUrl, {Dio? dio}) : _dio = dio ?? DioFactory.create(baseUrl);
  final String baseUrl;
  final Dio _dio;

  Future<Json> request(String method, String path,
      {Json? query, Json? body}) async {
    final reply = await _dio.request<dynamic>(path,
        queryParameters: query,
        data: body,
        options: Options(
            method: method, receiveTimeout: const Duration(seconds: 65)));
    final data = jsonMap(reply.data);
    final code = reply.statusCode ?? 0;
    if (code < 200 || code >= 300 || reply.data is! Map) {
      throw NetworkException(jsonString(data['detail'], '巡音请求失败。'),
          status: code);
    }
    return data;
  }

  Future<List<String>> sources() async =>
      jsonList((await request('GET', '/api/sources'))['available'])
          .whereType<String>()
          .toList();

  Future<List<MusicTrack>> search(String kw, String? source) async =>
      _tracks((await request('GET', '/api/search', query: {
        'kw': kw,
        if (source != null) 'sources': source
      }))['results']);

  Future<List<MusicTrack>> library(String kw) async => _tracks(
      (await request('GET', '/api/library', query: {'kw': kw}))['items']);

  List<MusicTrack> _tracks(Object? data) => jsonList(data)
      .whereType<Map>()
      .map((row) => MusicTrack.fromJson(jsonMap(row)))
      .toList();

  Future<Json> acquire(String token) =>
      request('POST', '/api/acquire', body: {'token': token});
  Future<List<MusicJob>> jobs() async =>
      jsonList((await request('GET', '/api/jobs'))['items'])
          .whereType<Map>()
          .map((row) => MusicJob.fromJson(jsonMap(row)))
          .toList();
  Future<void> retry(String id) async =>
      request('POST', '/api/jobs/${Uri.encodeComponent(id)}/retry');
  Future<void> delete(String id) async =>
      request('DELETE', '/api/library/${Uri.encodeComponent(id)}');
  Uri stream(MusicTrack track) => Uri.parse(baseUrl).resolve(track.id.isEmpty
      ? '/api/stream/${Uri.encodeComponent(track.token)}'
      : '/api/library/${Uri.encodeComponent(track.id)}/stream');
  Future<String> lyric(MusicTrack track) async => jsonString((await request(
      'GET',
      track.id.isEmpty
          ? '/api/lyric/${Uri.encodeComponent(track.token)}'
          : '/api/library/${Uri.encodeComponent(track.id)}/lyric'))['lyric']);
  void close() => _dio.close(force: true);
}
