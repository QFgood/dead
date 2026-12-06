import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

@immutable
class ScoutAniListSeason {
  const ScoutAniListSeason({
    required this.seasonNumber,
    required this.anilistId,
    required this.title,
    this.episodeCount,
    this.tracked = false,
    this.obtained = false,
  });

  final int seasonNumber, anilistId;
  final String title;
  final int? episodeCount;
  final bool tracked, obtained;

  factory ScoutAniListSeason.fromJson(Json json) => ScoutAniListSeason(
        seasonNumber: jsonInt(json['seasonNumber']) ?? 0,
        anilistId: jsonInt(json['anilistId']) ?? 0,
        title: jsonString(json['title']),
        episodeCount: jsonInt(json['episodeCount']),
        tracked: json['tracked'] == true,
        obtained: json['obtained'] == true,
      );
}
