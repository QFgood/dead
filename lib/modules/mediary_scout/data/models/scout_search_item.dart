import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

enum ScoutSource { tmdb, anilist }

enum ScoutLibraryStatus { none, acquiring, acquired, missing }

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
      this.libraryStatus = ScoutLibraryStatus.none,
      this.lastSavedAt,
      Iterable<int> seasonNumbers = const []})
      : seasonNumbers = List.unmodifiable(seasonNumbers);

  final String title, originalTitle, type, overview, poster;
  final int? year, tmdbId, anilistId, episodeCount;
  final bool reserve;
  final ScoutLibraryStatus libraryStatus;
  final DateTime? lastSavedAt;

  String get key => anilistId != null
      ? 'anilist:$anilistId'
      : tmdbId != null
          ? 'tmdb:${type == 'movie' ? 'movie' : 'tv'}:$tmdbId'
          : 'title:$type:$title';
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
        libraryStatus: ScoutLibraryStatus.values
                .asNameMap()[jsonString(json['libraryStatus'])] ??
            ScoutLibraryStatus.none,
        lastSavedAt: DateTime.tryParse(jsonString(json['lastSavedAt'])),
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
        'libraryStatus': libraryStatus.name,
        'lastSavedAt': lastSavedAt?.toIso8601String(),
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
          ScoutLibraryStatus? libraryStatus,
          DateTime? lastSavedAt,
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
          libraryStatus: libraryStatus ?? this.libraryStatus,
          lastSavedAt: lastSavedAt ?? this.lastSavedAt,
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
