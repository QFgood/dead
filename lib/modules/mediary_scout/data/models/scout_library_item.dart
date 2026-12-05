import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';
import 'scout_search_item.dart';

@immutable
class ScoutLibraryItem {
  ScoutLibraryItem(
      {required this.media,
      this.seasonNumber,
      this.libraryId,
      this.metadataAniListId,
      this.acquisitionStatus,
      this.completedAt,
      this.scheduledCleanupAt,
      this.cleanupRemainingDays,
      this.status = '',
      this.totalEpisodes = 0,
      this.obtainedCount = 0,
      this.storageId,
      this.posterPath,
      Iterable<String> missingAired = const []})
      : missingAired = List.unmodifiable(missingAired);

  final ScoutSearchItem media;
  final int? seasonNumber, metadataAniListId;
  final String status;
  final DateTime? completedAt, scheduledCleanupAt;
  final int? cleanupRemainingDays;
  final int totalEpisodes, obtainedCount;
  final String? storageId, posterPath, libraryId, acquisitionStatus;
  bool get acquiring => const ['queued', 'running'].contains(acquisitionStatus);
  bool get failed =>
      const ['failed', 'no_coverage'].contains(acquisitionStatus ?? status);
  bool get needsRetry => !acquiring && (missingAired.isNotEmpty || failed);
  bool matches(ScoutSearchItem item) =>
      media.key == item.key ||
      (item.anilistId != null && metadataAniListId == item.anilistId) ||
      (item.anilistId == null &&
          item.tmdbId != null &&
          media.tmdbId == item.tmdbId &&
          (item.type == 'movie') == (media.type == 'movie'));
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
  String get statusLabel => acquiring
      ? '正在获取'
      : failed && missingAired.isEmpty
          ? '获取失败'
          : missingAired.isNotEmpty
              ? '缺 ${missingAired.length} 集'
              : complete
                  ? '已完结'
                  : '追更中';
  double get progress =>
      totalEpisodes <= 0 ? 0 : (obtainedCount / totalEpisodes).clamp(0, 1);

  factory ScoutLibraryItem.fromJson(Json json) => ScoutLibraryItem(
        media: ScoutSearchItem.fromJson(json),
        seasonNumber: jsonInt(json['seasonNumber']),
        libraryId:
            json['libraryId'] is String ? json['libraryId'] as String : null,
        acquisitionStatus: json['acquisitionStatus'] is String
            ? json['acquisitionStatus'] as String
            : null,
        metadataAniListId: jsonInt(json['metadataAniListId']),
        status: jsonString(json['status']),
        completedAt: DateTime.tryParse(jsonString(json['completedAt'])),
        scheduledCleanupAt:
            DateTime.tryParse(jsonString(json['scheduledCleanupAt'])),
        cleanupRemainingDays: jsonInt(json['cleanupRemainingDays']),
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
        'libraryId': libraryId,
        'metadataAniListId': metadataAniListId,
        'acquisitionStatus': acquisitionStatus,
        'status': status,
        'completedAt': completedAt?.toIso8601String(),
        'scheduledCleanupAt': scheduledCleanupAt?.toIso8601String(),
        'cleanupRemainingDays': cleanupRemainingDays,
        'totalEpisodes': totalEpisodes,
        'obtainedCount': obtainedCount,
        'connectedStorageId': storageId,
        'missingAired': missingAired
      };

  ScoutLibraryItem copyWith(
          {ScoutSearchItem? media,
          int? seasonNumber,
          String? libraryId,
          int? metadataAniListId,
          String? acquisitionStatus,
          String? status,
          int? totalEpisodes,
          int? obtainedCount,
          String? storageId,
          String? posterPath,
          Iterable<String>? missingAired}) =>
      ScoutLibraryItem(
          media: media ?? this.media,
          seasonNumber: seasonNumber ?? this.seasonNumber,
          libraryId: libraryId ?? this.libraryId,
          metadataAniListId: metadataAniListId ?? this.metadataAniListId,
          acquisitionStatus: acquisitionStatus ?? this.acquisitionStatus,
          completedAt: completedAt,
          scheduledCleanupAt: scheduledCleanupAt,
          cleanupRemainingDays: cleanupRemainingDays,
          status: status ?? this.status,
          totalEpisodes: totalEpisodes ?? this.totalEpisodes,
          obtainedCount: obtainedCount ?? this.obtainedCount,
          storageId: storageId ?? this.storageId,
          posterPath: posterPath ?? this.posterPath,
          missingAired: missingAired ?? this.missingAired);
}
