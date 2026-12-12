import '../../../core/network/network_exceptions.dart';

const tmdbPosterPrefix = 'https://image.tmdb.org/t/p/w342';
final _tmdbFile = RegExp(r'^/?[a-zA-Z0-9_.-]+\.(jpg|jpeg|png|webp)$');

typedef ScoutPosterUrls = ({Uri? proxy, Uri? direct});

ScoutPosterUrls resolveScoutPoster(String value, String scoutBaseUrl,
    {bool highResolution = false}) {
  final path = value.trim();
  final full = webUri(path);
  if (full != null) return (proxy: null, direct: full);
  if (!_tmdbFile.hasMatch(path)) return (proxy: null, direct: null);
  final file = path.startsWith('/') ? path : '/$path';
  final size = highResolution ? 'w500' : 'w342';
  final base = webUri(scoutBaseUrl);
  return (
    proxy: base?.replace(
        path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/api/tmdb-image',
        queryParameters: {'path': file, 'size': size}),
    direct: Uri.parse('https://image.tmdb.org/t/p/$size$file'),
  );
}
