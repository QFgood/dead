import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

enum ScoutSource { tmdb, anilist }

@immutable
class ScoutSearchItem {
  ScoutSearchItem(
      {required this.title,
      this.originalTitle = '',
      this.type = 'tv',
      this.overview = '',
      this.poster = '',
      this.year,
      this.tmdbId,
      this.anilistId,
      this.episodeCount,
      this.reserve = false,
      Iterable<int> seasonNumbers = const []})
      : seasonNumbers = List.unmodifiable(seasonNumbers);

  final String title, originalTitle, type, overview, poster;
  final int? year, tmdbId, anilistId, episodeCount;
  final bool reserve;
  final List<int> seasonNumbers;

  factory ScoutSearchItem.fromJson(Json json) => ScoutSearchItem(
        title: jsonString(json['title'], '未命名作品'),
        originalTitle: jsonString(json['originalTitle']),
        type: jsonString(json['type'], jsonString(json['mediaType'], 'tv')),
        overview: jsonString(json['overview']),
        poster: jsonString(json['posterUrl'],
            jsonString(json['posterPath'] ?? json['poster'])),
        year: jsonInt(json['year']),
        tmdbId: jsonInt(json['tmdbId']),
        anilistId: jsonInt(json['anilistId']),
        episodeCount: jsonInt(json['episodeCount']),
        reserve: json['reserve'] == true,
        seasonNumbers: jsonList(json['seasonNumbers'])
            .map(jsonInt)
            .whereType<int>()
            .where((n) => n >= 0)
            .toSet(),
      );

  Json toJson() => {
        'title': title,
        'originalTitle': originalTitle,
        'type': type,
        'overview': overview,
        anilistId != null ? 'posterUrl' : 'posterPath': poster,
        'year': year,
        'tmdbId': tmdbId,
        'anilistId': anilistId,
        'episodeCount': episodeCount,
        'reserve': reserve,
        'seasonNumbers': seasonNumbers
      };

  ScoutSearchItem copyWith(
          {String? title,
          String? originalTitle,
          String? type,
          String? overview,
          String? poster,
          int? year,
          int? tmdbId,
          int? anilistId,
          int? episodeCount,
          bool? reserve,
          Iterable<int>? seasonNumbers}) =>
      ScoutSearchItem(
          title: title ?? this.title,
          originalTitle: originalTitle ?? this.originalTitle,
          type: type ?? this.type,
          overview: overview ?? this.overview,
          poster: poster ?? this.poster,
          year: year ?? this.year,
          tmdbId: tmdbId ?? this.tmdbId,
          anilistId: anilistId ?? this.anilistId,
          episodeCount: episodeCount ?? this.episodeCount,
          reserve: reserve ?? this.reserve,
          seasonNumbers: seasonNumbers ?? this.seasonNumbers);

  Json acquireParameters({int? season, String? storageId}) => {
        if (anilistId != null)
          'anilistId': anilistId
        else if (tmdbId != null)
          'tmdbId': tmdbId
        else
          'query': title,
        if (anilistId == null && (type == 'movie' || type == 'tv'))
          'type': type,
        if (anilistId == null && season != null) 'season': season,
        if (storageId != null) 'storageId': storageId,
        if (anilistId != null && reserve) 'reserve': true,
      };
}
