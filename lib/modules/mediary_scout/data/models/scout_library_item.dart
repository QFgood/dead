import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';
import 'scout_search_item.dart';

enum ScoutReleaseStatus {
  upcoming('未上映 / 预约中'),
  airing('连载中'),
  completed('已完结'),
  unknown('播出状态待确认');

  const ScoutReleaseStatus(this.label);
  final String label;

  static ScoutReleaseStatus parse(Object? value) =>
      values.where((status) => status.name == value).firstOrNull ?? unknown;
}

@immutable
class ScoutLibraryItem {
  ScoutLibraryItem(
      {required this.media,
      this.seasonNumber,
      this.libraryId,
      this.metadataAniListId,
      this.acquisitionStatus,
      this.releaseDate,
      this.completedAt,
      this.scheduledCleanupAt,
      this.cleanupRemainingDays,
      this.releaseStatus = ScoutReleaseStatus.unknown,
      this.seasonReleaseStatus = ScoutReleaseStatus.unknown,
      this.canManualCleanup = false,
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
  final String? releaseDate;

  bool get reserved => upcoming || status == 'reserved';

  String get expectedRelease {
    final date = releaseDate?.trim() ?? '';
    return date.isEmpty ? '待定档' : '预计 $date';
  }

  String get librarySubtitle => reserved
      ? '预约中 · $expectedRelease'
      : '$statusLabel · $obtainedCount/$totalEpisodes';

  final DateTime? completedAt, scheduledCleanupAt;
  final int? cleanupRemainingDays;
  final ScoutReleaseStatus releaseStatus, seasonReleaseStatus;
  final bool canManualCleanup;
  final int totalEpisodes, obtainedCount;
  final String? storageId, posterPath, libraryId, acquisitionStatus;
  bool get acquiring => const ['queued', 'running'].contains(acquisitionStatus);
  bool get failed =>
      const ['failed', 'no_coverage'].contains(acquisitionStatus ?? status);
  bool get needsRetry =>
      !upcoming && !acquiring && (missingAired.isNotEmpty || failed);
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
      !upcoming &&
      missingAired.isEmpty &&
      totalEpisodes > 0 &&
      obtainedCount >= totalEpisodes;
  bool get upcoming =>
      releaseStatus == ScoutReleaseStatus.upcoming ||
      seasonReleaseStatus == ScoutReleaseStatus.upcoming ||
      acquisitionStatus == 'reserved' ||
      (releaseStatus == ScoutReleaseStatus.unknown && media.reserve);
  String get statusLabel {
    if (upcoming) return ScoutReleaseStatus.upcoming.label;
    if (acquiring) return '正在获取';
    if (missingAired.isNotEmpty) return '缺 ${missingAired.length} 集';
    if (failed) return '获取失败';
    return seasonReleaseStatus.label;
  }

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
        releaseDate: json['releaseDate'] as String?,
        completedAt: DateTime.tryParse(jsonString(json['completedAt'])),
        scheduledCleanupAt:
            DateTime.tryParse(jsonString(json['scheduledCleanupAt'])),
        cleanupRemainingDays: jsonInt(json['cleanupRemainingDays']),
        releaseStatus: ScoutReleaseStatus.parse(json['releaseStatus']),
        seasonReleaseStatus:
            ScoutReleaseStatus.parse(json['seasonReleaseStatus']),
        canManualCleanup: json['canManualCleanup'] == true,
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
        'releaseDate': releaseDate,
        'completedAt': completedAt?.toIso8601String(),
        'scheduledCleanupAt': scheduledCleanupAt?.toIso8601String(),
        'cleanupRemainingDays': cleanupRemainingDays,
        'releaseStatus': releaseStatus.name,
        'seasonReleaseStatus': seasonReleaseStatus.name,
        'canManualCleanup': canManualCleanup,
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
          releaseDate: releaseDate,
          completedAt: completedAt,
          scheduledCleanupAt: scheduledCleanupAt,
          cleanupRemainingDays: cleanupRemainingDays,
          releaseStatus: releaseStatus,
          seasonReleaseStatus: seasonReleaseStatus,
          canManualCleanup: canManualCleanup,
          status: status ?? this.status,
          totalEpisodes: totalEpisodes ?? this.totalEpisodes,
          obtainedCount: obtainedCount ?? this.obtainedCount,
          storageId: storageId ?? this.storageId,
          posterPath: posterPath ?? this.posterPath,
          missingAired: missingAired ?? this.missingAired);
}
