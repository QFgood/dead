import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/scout_library_item.dart';

class MediaPoster extends StatelessWidget {
  const MediaPoster(this.path,
      {super.key, this.prefix = 'https://image.tmdb.org/t/p/w342'});
  final String path, prefix;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final placeholder = ColoredBox(
        color: colors.bgSurfaceElevated,
        child: Center(
            child: Icon(Icons.movie_outlined, color: colors.textSecondary)));
    final url = path.startsWith('/')
        ? '${prefix.replaceFirst(RegExp(r'/+$'), '')}$path'
        : path;
    return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: path.startsWith('assets/scout/')
              ? Image.asset(path,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => placeholder)
              : webUri(url) != null
                  ? CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => placeholder,
                      errorWidget: (context, url, error) => placeholder)
                  : placeholder,
        ));
  }
}

class MediaPosterCard extends StatelessWidget {
  const MediaPosterCard(
      {super.key,
      required this.item,
      required this.onTap,
      required this.prefix});
  final ScoutLibraryItem item;
  final VoidCallback onTap;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final statusColor = item.missingAired.isNotEmpty
        ? colors.statusWarning
        : item.complete
            ? colors.statusRunning
            : colors.primary;
    return Card(
        child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: SizedBox(
                            width: double.infinity,
                            child: Stack(fit: StackFit.expand, children: [
                              MediaPoster(item.media.poster, prefix: prefix),
                              Positioned(
                                  top: 7,
                                  left: 7,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                        color: colors.bgSurface,
                                        borderRadius:
                                            BorderRadius.circular(999)),
                                    child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 4),
                                        child: Text(item.statusLabel,
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: statusColor))),
                                  )),
                            ]))),
                    const SizedBox(height: 7),
                    Text(item.media.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                        value: item.progress, color: statusColor),
                    Text('${item.obtainedCount} / ${item.totalEpisodes}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
            )));
  }
}
