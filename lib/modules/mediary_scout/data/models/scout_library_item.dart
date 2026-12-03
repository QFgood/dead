import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';
import 'scout_search_item.dart';

@immutable
class ScoutLibraryItem {
  ScoutLibraryItem(
      {required this.media,
      this.seasonNumber,
      this.status = '',
      this.totalEpisodes = 0,
      this.obtainedCount = 0,
      this.storageId,
      this.posterPath,
      Iterable<String> missingAired = const []})
      : missingAired = List.unmodifiable(missingAired);

  final ScoutSearchItem media;
  final int? seasonNumber;
  final String status;
  final int totalEpisodes, obtainedCount;
  final String? storageId, posterPath;
  final List<String> missingAired;

  String get category => media.anilistId != null
      ? '动漫'
      : media.type == 'movie'
          ? '电影'
          : '剧集';
  bool get complete =>
      missingAired.isEmpty &&
      ((totalEpisodes > 0 && obtainedCount >= totalEpisodes) ||
          const ['completed', 'complete', 'finished'].contains(status));
  String get statusLabel => missingAired.isNotEmpty
      ? '缺 ${missingAired.length} 集'
      : complete
          ? '已完结'
          : '追更中';
  double get progress =>
      totalEpisodes <= 0 ? 0 : (obtainedCount / totalEpisodes).clamp(0, 1);

  factory ScoutLibraryItem.fromJson(Json json) => ScoutLibraryItem(
        media: ScoutSearchItem.fromJson(json),
        seasonNumber: jsonInt(json['seasonNumber']),
        status: jsonString(json['status']),
        posterPath:
            json['posterPath'] is String ? json['posterPath'] as String : null,
        totalEpisodes: jsonInt(json['totalEpisodes']) ?? 0,
        obtainedCount: jsonInt(json['obtainedCount']) ?? 0,
        storageId: json['connectedStorageId'] is String
            ? json['connectedStorageId']
            : null,
        missingAired: jsonList(json['missingAired']).whereType<String>(),
      );

  Json toJson() => {
        ...media.toJson(),
        if (posterPath != null) 'posterPath': posterPath,
        'seasonNumber': seasonNumber,
        'status': status,
        'totalEpisodes': totalEpisodes,
        'obtainedCount': obtainedCount,
        'connectedStorageId': storageId,
        'missingAired': missingAired
      };

  ScoutLibraryItem copyWith(
          {ScoutSearchItem? media,
          int? seasonNumber,
          String? status,
          int? totalEpisodes,
          int? obtainedCount,
          String? storageId,
          String? posterPath,
          Iterable<String>? missingAired}) =>
      ScoutLibraryItem(
          media: media ?? this.media,
          seasonNumber: seasonNumber ?? this.seasonNumber,
          status: status ?? this.status,
          totalEpisodes: totalEpisodes ?? this.totalEpisodes,
          obtainedCount: obtainedCount ?? this.obtainedCount,
          storageId: storageId ?? this.storageId,
          posterPath: posterPath ?? this.posterPath,
          missingAired: missingAired ?? this.missingAired);
}
