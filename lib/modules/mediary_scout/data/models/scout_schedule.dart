import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

String scoutScheduleDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

DateTime scoutScheduleDay(DateTime day, int delta) =>
    DateTime(day.year, day.month, day.day + delta);

@immutable
class ScoutScheduleDay {
  ScoutScheduleDay(
      {required this.date, Iterable<ScoutScheduleItem> items = const []})
      : items = List.unmodifiable(items);

  final String date;
  final List<ScoutScheduleItem> items;

  factory ScoutScheduleDay.fromJson(Json json) => ScoutScheduleDay(
        date: jsonString(json['date']),
        items: jsonList(json['items'])
            .whereType<Map>()
            .map((item) => ScoutScheduleItem.fromJson(jsonMap(item))),
      );
}

@immutable
class ScoutScheduleItem {
  const ScoutScheduleItem({
    required this.workId,
    required this.libraryId,
    required this.title,
    required this.metadataSource,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.episodeCode,
    required this.airDate,
    this.storageId,
    this.poster = '',
    this.episodeTitle = '',
    this.airingAt,
    this.airTime = '',
    this.obtained = false,
    this.aired = false,
    this.upcoming = false,
  });

  final String workId, libraryId, title, metadataSource, episodeCode, airDate;
  final String poster, episodeTitle, airTime;
  final int seasonNumber, episodeNumber;
  final String? storageId;
  final DateTime? airingAt;
  final bool obtained, aired, upcoming;

  bool get isAniList => metadataSource == 'anilist';

  factory ScoutScheduleItem.fromJson(Json json) => ScoutScheduleItem(
        workId: jsonString(json['workId']),
        libraryId: jsonString(json['libraryId']),
        storageId: json['storageId'] as String?,
        title: jsonString(json['title'], '未命名作品'),
        metadataSource: jsonString(json['metadataSource']),
        poster: jsonString(json['posterUrl']),
        seasonNumber: jsonInt(json['seasonNumber']) ?? 0,
        episodeNumber: jsonInt(json['episodeNumber']) ?? 0,
        episodeCode: jsonString(json['episodeCode']),
        episodeTitle: jsonString(json['episodeTitle']),
        airDate: jsonString(json['airDate']),
        airingAt: DateTime.tryParse(jsonString(json['airingAt'])),
        airTime: jsonString(json['airTime']),
        obtained: json['obtained'] == true,
        aired: json['airStatus'] == 'aired',
        upcoming: json['airStatus'] == 'upcoming',
      );
}
