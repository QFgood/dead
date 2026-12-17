import '../../../../features/auth/presentation/auth_controller.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/models/scout_library_item.dart';
import '../../data/scout_api_client.dart';
import '../../data/scout_poster.dart';
import '../scout_providers.dart';

// The shell keeps the client alive. All proxy images share the same cookie path.
final _posterHeaders =
    FutureProvider.family<Map<String, String>, ScoutInstance>(
        (ref, instance) async {
  ref.watch(authProvider);
  ref.watch(scoutPosterAuthRevisionProvider(instance));
  final client = await ref.read(scoutClientProvider(instance).future);
  if (client is! ScoutApiClient) return const {};
  final base = Uri.parse(instance.url);
  return client.posterHeaders(base.replace(
      path: "${base.path.replaceFirst(RegExp(r'/+$'), '')}/api/tmdb-image"));
});

class MediaPoster extends ConsumerWidget {
  const MediaPoster(this.path,
      {super.key,
      required this.instance,
      this.prefix = tmdbPosterPrefix,
      this.cacheWidth = 240});
  final String path, prefix;
  final int cacheWidth;
  final ScoutInstance instance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final placeholder = ColoredBox(
        color: colors.bgSurfaceElevated,
        child: Center(
            child: Icon(Icons.movie_outlined, color: colors.textSecondary)));
    final urls = resolveScoutPoster(path, instance.url,
        highResolution: cacheWidth >= 500);
    Widget network(Uri url, {Map<String, String>? headers, Widget? fallback}) =>
        CachedNetworkImage(
          imageUrl: url.toString(),
          fadeInDuration: Duration.zero,
          fadeOutDuration: Duration.zero,
          placeholderFadeInDuration: Duration.zero,
          httpHeaders: headers,
          memCacheWidth: cacheWidth,
          filterQuality: FilterQuality.low,
          useOldImageOnUrlChange: true,
          fit: BoxFit.cover,
          placeholder: (_, __) => placeholder,
          errorWidget: (_, __, ___) => fallback ?? placeholder,
        );

    Widget content = placeholder;
    if (path.startsWith('assets/scout/')) {
      content = Image.asset(path,
          cacheWidth: cacheWidth,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => placeholder);
    } else if (urls.direct case final direct?) {
      final mirror = urls.proxy != null && prefix != tmdbPosterPrefix
          ? webUri(
              '${prefix.replaceFirst(RegExp(r'/+$'), '')}/${direct.pathSegments.last}')
          : null;
      final fallback =
          network(direct, fallback: mirror == null ? null : network(mirror));
      final proxy = urls.proxy;
      if (proxy == null) {
        content = fallback;
      } else {
        final credentials = ref.watch(_posterHeaders(instance));
        content = credentials.when(
            data: (headers) =>
                network(proxy, headers: headers, fallback: fallback),
            loading: () => placeholder,
            error: (_, __) => fallback);
      }
    }
    return RepaintBoundary(
        child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.hardEdge,
            child: AspectRatio(aspectRatio: 2 / 3, child: content)));
  }
}

class MediaPosterCard extends StatelessWidget {
  const MediaPosterCard(
      {super.key,
      required this.item,
      required this.instance,
      required this.onTap,
      required this.prefix,
      required this.heroTag});
  final ScoutLibraryItem item;
  final ScoutInstance instance;
  final Object heroTag;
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
    return TactileCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: SizedBox(
                    width: double.infinity,
                    child: Stack(fit: StackFit.expand, children: [
                      Hero(
                          tag: heroTag,
                          child: MediaPoster(item.media.poster,
                              instance: instance, prefix: prefix)),
                      Positioned(
                          top: 7,
                          left: 7,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: colors.bgSurface,
                                borderRadius: BorderRadius.circular(999)),
                            child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 4),
                                child: Text(item.reserved ? '预约中' : item.statusLabel,
                                    style: TextStyle(
                                        fontSize: 11, color: statusColor))),
                          )),
                    ]))),
            const SizedBox(height: 7),
            Text(item.media.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 5),
            if (!item.reserved)
              LinearProgressIndicator(value: item.progress, color: statusColor),
            Text(
                item.reserved
                    ? item.expectedRelease
                    : '${item.obtainedCount} / ${item.totalEpisodes}',
                style: Theme.of(context).textTheme.bodySmall),
          ]),
        ));
  }
}
