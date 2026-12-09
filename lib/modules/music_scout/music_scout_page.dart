import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/network/network_exceptions.dart';
import '../../core/storage/prefs_store.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/tactile_card.dart';
import 'music_api.dart';

class MusicScoutPage extends ConsumerStatefulWidget {
  const MusicScoutPage({super.key, required this.url});
  final String url;

  @override
  ConsumerState<MusicScoutPage> createState() => _MusicScoutPageState();
}

class _MusicScoutPageState extends ConsumerState<MusicScoutPage> {
  final _query = TextEditingController();
  final _filter = TextEditingController();
  final _sending = <String>{};
  final _staged = <String, String>{};
  final _retrying = <String>{};
  final _deleting = <String>{};
  AudioPlayer? _player;
  MusicTrack? _playing;
  Timer? _poll, _filterTimer;
  List<String> _sources = [], _history = [];
  List<MusicTrack> _results = [], _library = [];
  List<MusicJob> _jobs = [];
  Object? _searchError, _libraryError, _jobsError;
  String? _source;
  bool _searching = false, _loadingLibrary = false, _loadingJobs = false;
  bool _searched = false;
  int _tab = 0, _searchRequest = 0, _libraryRequest = 0, _playRequest = 0;

  MusicApi get _api => ref.read(musicApiProvider(widget.url));
  String get _historyKey => 'music-scout:search:${widget.url}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initialize();
      _loadJobs();
    });
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
      if (mounted &&
          ModalRoute.of(context)?.isCurrent != false &&
          (_tab == 2 ||
              _staged.containsValue('downloading') ||
              _jobs.any((job) => job.active))) {
        _loadJobs();
      }
    });
  }

  Future<void> _initialize() async {
    final prefs = ref.read(prefsStoreProvider);
    final history = await prefs.readJson(_historyKey);
    if (mounted) {
      setState(() => _history = jsonList(history).whereType<String>().toList());
    }
    if (!mounted) return;
    try {
      final sources = await _api.sources();
      if (mounted) setState(() => _sources = sources);
    } catch (_) {
      // Aggregate search remains available when the source catalogue is offline.
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _filter.dispose();
    _poll?.cancel();
    _filterTimer?.cancel();
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _search([String? text]) async {
    final query = (text ?? _query.text).trim();
    if (query.isEmpty) return;
    if (text != null) _query.text = query;
    final request = ++_searchRequest;
    setState(() {
      _searched = _searching = true;
      _searchError = null;
    });
    try {
      final results = await _api.search(query, _source);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _results = results;
        _history = [query, ..._history.where((word) => word != query)]
            .take(8)
            .toList();
        for (final track in results) {
          _staged.remove(track.token);
        }
      });
      unawaited(ref.read(prefsStoreProvider).writeJson(_historyKey, _history));
    } catch (error) {
      if (mounted && request == _searchRequest) {
        setState(() => _searchError = error);
      }
    } finally {
      if (mounted && request == _searchRequest) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _loadLibrary() async {
    final request = ++_libraryRequest;
    setState(() {
      _loadingLibrary = true;
      _libraryError = null;
    });
    try {
      final items = await _api.library(_filter.text.trim());
      if (mounted && request == _libraryRequest) {
        setState(() => _library = items);
      }
    } catch (error) {
      if (mounted && request == _libraryRequest) {
        setState(() => _libraryError = error);
      }
    } finally {
      if (mounted && request == _libraryRequest) {
        setState(() => _loadingLibrary = false);
      }
    }
  }

  Future<void> _loadJobs() async {
    if (_loadingJobs) return;
    setState(() => _loadingJobs = true);
    try {
      final jobs = await _api.jobs();
      if (!mounted) return;
      final finished = jobs
          .where((job) => job.status == 'done')
          .map((job) => job.id)
          .toSet();
      final known = _jobs
          .where((job) => job.status == 'done')
          .map((job) => job.id)
          .toSet();
      setState(() {
        _jobs = jobs;
        _jobsError = null;
        for (final track in _results) {
          if (_staged[track.token] != 'downloading') continue;
          final job = _latestJob(track);
          if (job?.status == 'done' || job?.status == 'failed') {
            _staged[track.token] = job!.status == 'done' ? 'acquired' : 'none';
          }
        }
      });
      if (_tab == 1 && !known.containsAll(finished)) unawaited(_loadLibrary());
    } catch (error) {
      if (mounted) setState(() => _jobsError = error);
    } finally {
      if (mounted) setState(() => _loadingJobs = false);
    }
  }

  MusicJob? _latestJob(MusicTrack track) => _jobs
      .where((job) =>
          job.token == track.token ||
          (track.libraryKey.isNotEmpty && job.libraryKey == track.libraryKey))
      .firstOrNull;

  String _trackStatus(MusicTrack track) {
    final staged = _staged[track.token];
    if (staged != null) return staged;
    final job = _latestJob(track);
    if (job?.active == true) return 'downloading';
    if (job?.status == 'done' && track.status == 'downloading') {
      return 'acquired';
    }
    if (job?.status == 'failed' && track.status == 'downloading') return 'none';
    return track.status;
  }

  Future<void> _acquire(MusicTrack track) async {
    if (!_sending.add(track.token)) return;
    setState(() {});
    try {
      final response = await _api.acquire(track.token);
      if (mounted) {
        setState(() => _staged[track.token] =
            response['status'] == 'done' ? 'acquired' : 'downloading');
        unawaited(_loadJobs());
      }
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _sending.remove(track.token));
    }
  }

  Future<void> _delete(MusicTrack track) async {
    if (!await confirmAction(context, '删除歌曲', '将同步删除夸克网盘中的音频、歌词和变空的专辑或歌手目录。',
            action: '删除') ||
        !mounted ||
        !_deleting.add(track.id)) {
      return;
    }
    setState(() {});
    try {
      await _api.delete(track.id);
      if (!mounted) return;
      if (_playing?.id == track.id) await _closePlayer();
      if (!mounted) return;
      showMessage(context, '已从音乐库移除。');
      await _loadLibrary();
      if (_searched && mounted) unawaited(_search());
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _deleting.remove(track.id));
    }
  }

  Future<void> _retry(MusicJob job) async {
    if (!_retrying.add(job.id)) return;
    setState(() {});
    try {
      await _api.retry(job.id);
      if (mounted) {
        setState(() => _staged[job.token] = 'downloading');
        await _loadJobs();
      }
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _retrying.remove(job.id));
    }
  }

  Future<void> _play(MusicTrack track) async {
    final request = ++_playRequest;
    final player = _player ??= AudioPlayer();
    setState(() => _playing = track);
    try {
      await player.setUrl(_api.stream(track).toString());
      if (mounted && request == _playRequest) await player.play();
    } catch (_) {
      if (mounted && request == _playRequest) {
        showMessage(context, '暂时无法播放此音源。');
      }
    }
  }

  Future<void> _closePlayer() async {
    _playRequest++;
    setState(() => _playing = null);
    await _player?.stop();
  }

  Future<void> _togglePlayer(AudioPlayer player) async {
    try {
      if (player.playing &&
          player.processingState != ProcessingState.completed) {
        await player.pause();
      } else {
        if (player.processingState == ProcessingState.completed) {
          await player.seek(Duration.zero);
        }
        await player.play();
      }
    } catch (_) {
      if (mounted) showMessage(context, '暂时无法播放此音源。');
    }
  }

  Future<void> _showLyrics(MusicTrack track) async {
    final lyrics = _api.lyric(track);
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) {
          return SafeArea(
              child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(track.title,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Expanded(
                      child: FutureBuilder<String>(
                          future: lyrics,
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Center(
                                  child: Text(NetworkException.describeRequest(
                                      snapshot.error!)));
                            }
                            if (!snapshot.hasData) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            final plain = snapshot.data!
                                .replaceAll(
                                    RegExp(r'^\[\d+:\d+[^\]]*\]',
                                        multiLine: true),
                                    '')
                                .trim();
                            return SingleChildScrollView(
                                child: SelectableText(
                                    plain.isEmpty ? '暂无歌词' : plain));
                          })),
                ]),
          ));
        });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(musicApiProvider(widget.url));
    return Scaffold(
      appBar: AppBar(title: const Text('巡音')),
      body: Column(children: [
        Expanded(
            child: IndexedStack(
                index: _tab,
                children: [_searchPanel(), _libraryPanel(), _activityPanel()])),
        if (_playing case final track?)
          _MiniPlayer(
            track: track,
            player: _player!,
            showLyrics: () => _showLyrics(track),
            toggle: () => _togglePlayer(_player!),
            close: _closePlayer,
          ),
      ]),
      bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) {
            FocusScope.of(context).unfocus();
            setState(() => _tab = index);
            if (index == 1) unawaited(_loadLibrary());
            if (index == 2) unawaited(_loadJobs());
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.search), label: '搜索'),
            NavigationDestination(
                icon: Icon(Icons.library_music_outlined), label: '音乐库'),
            NavigationDestination(icon: Icon(Icons.history), label: '活动'),
          ]),
    );
  }

  Widget _searchPanel() => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      decoration:
                          const InputDecoration(labelText: '搜索歌曲、歌手或专辑'),
                      onSubmitted: (_) => _search())),
              IconButton(
                  onPressed: _search,
                  tooltip: '提交音乐搜索',
                  icon: const Icon(Icons.search)),
            ])),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              const Icon(Icons.tune, size: 18),
              const SizedBox(width: 8),
              Expanded(
                  child: DropdownButton<String>(
                value: _source ?? '',
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: '', child: Text('聚合音源')),
                  for (final source in _sources)
                    DropdownMenuItem(
                        value: source,
                        child: Text(_label(source),
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) {
                  setState(
                      () => _source = value?.isEmpty != false ? null : value);
                  if (_query.text.trim().isNotEmpty) unawaited(_search());
                },
              )),
            ])),
        if (_history.isNotEmpty)
          SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final word in _history)
                    Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                            label: Text(word), onPressed: () => _search(word))),
                ],
              )),
        if (_searching) const LinearProgressIndicator(),
        Expanded(
            child: _searchError != null
                ? _message(
                    NetworkException.describeRequest(_searchError!), _search)
                : _results.isEmpty
                    ? Center(
                        child: Text(_searched
                            ? (_searching ? '正在搜索…' : '没有找到歌曲')
                            : '输入关键词搜索音源'))
                    : _list(_results.length, (trackIndex) {
                        final track = _results[trackIndex];
                        final status = _trackStatus(track);
                        final acquired = status == 'acquired';
                        final busy = _sending.contains(track.token) ||
                            status == 'downloading';
                        return _trackRow(track,
                            onTap: () => _play(track),
                            actions: [
                              IconButton(
                                  tooltip: '试听 ${track.title}',
                                  onPressed: () => _play(track),
                                  icon: const Icon(Icons.play_arrow)),
                              FilledButton(
                                key: ValueKey('music-acquire:${track.token}'),
                                onPressed: acquired || busy
                                    ? null
                                    : () => _acquire(track),
                                style: FilledButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 9),
                                  backgroundColor:
                                      Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.green.shade300
                                          : Colors.green.shade800,
                                  foregroundColor:
                                      Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.black87
                                          : Colors.white,
                                ),
                                child: busy
                                    ? const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                            SizedBox.square(
                                                dimension: 13,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2)),
                                            SizedBox(width: 5),
                                            Text('获取中…'),
                                          ])
                                    : Text(acquired ? '已获取' : '获取'),
                              ),
                            ]);
                      })),
      ]);

  Widget _libraryPanel() => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: TextField(
              controller: _filter,
              decoration: const InputDecoration(
                  labelText: '过滤音乐库', prefixIcon: Icon(Icons.search)),
              onChanged: (_) {
                _filterTimer?.cancel();
                _filterTimer =
                    Timer(const Duration(milliseconds: 250), _loadLibrary);
              },
            )),
        if (_loadingLibrary) const LinearProgressIndicator(),
        Expanded(
            child: _libraryError != null
                ? _message(NetworkException.describeRequest(_libraryError!),
                    _loadLibrary)
                : _library.isEmpty
                    ? const Center(child: Text('音乐库暂无匹配歌曲'))
                    : RefreshIndicator(
                        onRefresh: _loadLibrary,
                        child: _list(_library.length, (index) {
                          final track = _library[index];
                          return _trackRow(track,
                              onTap: () => _play(track),
                              actions: [
                                IconButton(
                                    tooltip: '查看歌词',
                                    onPressed: () => _showLyrics(track),
                                    icon: const Icon(Icons.lyrics_outlined)),
                                IconButton(
                                    tooltip: '删除 ${track.title}',
                                    color: Theme.of(context).colorScheme.error,
                                    onPressed: _deleting.contains(track.id)
                                        ? null
                                        : () => _delete(track),
                                    icon: const Icon(Icons.delete_outline)),
                              ]);
                        }))),
      ]);

  Widget _activityPanel() => Column(children: [
        Row(children: [
          const SizedBox(width: 16),
          const Expanded(child: Text('下载与夸克上传')),
          IconButton(
              onPressed: _loadJobs,
              tooltip: '刷新队列',
              icon: const Icon(Icons.refresh)),
        ]),
        Expanded(
            child: _jobs.isEmpty
                ? _jobsError != null
                    ? _message(NetworkException.describeRequest(_jobsError!),
                        _loadJobs)
                    : Center(child: Text(_loadingJobs ? '正在加载…' : '暂无获取任务'))
                : RefreshIndicator(
                    onRefresh: _loadJobs,
                    child: _list(_jobs.length, (index) {
                      final task = _jobs[index];
                      return TactileCard(
                          child: Column(children: [
                        ListTile(
                            title: Text(task.title),
                            subtitle: Text([
                              task.label,
                              task.singers,
                              task.error
                            ].where((value) => value.isNotEmpty).join(' · ')),
                            trailing: task.status == 'failed'
                                ? TextButton(
                                    key: ValueKey('music-retry:${task.id}'),
                                    onPressed: _retrying.contains(task.id)
                                        ? null
                                        : () => _retry(task),
                                    child: const Text('重试'))
                                : task.active
                                    ? Text('${task.progress}%')
                                    : null),
                        if (task.active)
                          LinearProgressIndicator(value: task.progress / 100),
                      ]));
                    }))),
      ]);

  Widget _trackRow(MusicTrack track,
      {required VoidCallback onTap, required List<Widget> actions}) {
    final theme = Theme.of(context);
    return TactileCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Row(children: [
            _MusicCover(track.cover),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall),
                  if (track.attribution.isNotEmpty)
                    Text(track.attribution,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall),
                  Wrap(spacing: 5, runSpacing: 3, children: [
                    if (track.quality.isNotEmpty)
                      DecoratedBox(
                        decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(5)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 1),
                            child: Text(track.quality,
                                style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme
                                        .colorScheme.onSecondaryContainer))),
                      ),
                    for (final label in [
                      _label(track.source),
                      track.duration,
                      track.fileSize
                    ])
                      if (label.isNotEmpty)
                        Text(label, style: theme.textTheme.labelSmall),
                  ]),
                ])),
            ...actions,
          ]),
        ));
  }

  Widget _list(int count, Widget Function(int) child) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        physics: const AlwaysScrollableScrollPhysics(),
        addRepaintBoundaries: false,
        itemCount: count,
        itemBuilder: (_, index) => RepaintBoundary(
            child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: child(index),
        )),
      );

  Widget _message(String message, VoidCallback retry) => Center(
          child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: retry, child: const Text('重试')),
        ]),
      ));

  static String _label(String source) =>
      const {
        'MiguMusicClient': '咪咕',
        'NeteaseMusicClient': '网易云',
        'QQMusicClient': 'QQ 音乐',
        'KuwoMusicClient': '酷我',
        'GDStudioMusicClient': 'GD Studio',
      }[source] ??
      source.replaceFirst(RegExp(r'MusicClient$'), '');
}

class _MusicCover extends StatelessWidget {
  const _MusicCover(this.url);
  final String url;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Icon(Icons.music_note, color: colors.onSurfaceVariant));
    final parsed = webUri(url);
    return ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: SizedBox.square(
          dimension: 46,
          child: parsed == null
              ? placeholder
              : CachedNetworkImage(
                  imageUrl: parsed.toString(),
                  fit: BoxFit.cover,
                  memCacheWidth: 120,
                  placeholder: (_, __) => placeholder,
                  errorWidget: (_, __, ___) => placeholder),
        ));
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer(
      {required this.track,
      required this.player,
      required this.showLyrics,
      required this.toggle,
      required this.close});
  final MusicTrack track;
  final AudioPlayer player;
  final VoidCallback showLyrics, toggle, close;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
        color: theme.colorScheme.surfaceContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 8, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              _MusicCover(track.cover),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall)),
              IconButton(
                  tooltip: '歌词',
                  onPressed: showLyrics,
                  icon: const Icon(Icons.lyrics_outlined)),
              StreamBuilder<PlayerState>(
                  stream: player.playerStateStream,
                  builder: (context, snapshot) {
                    final state = snapshot.data;
                    final playing = state?.playing == true &&
                        state?.processingState != ProcessingState.completed;
                    return IconButton(
                        tooltip: playing ? '暂停' : '播放',
                        onPressed: toggle,
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow));
                  }),
              IconButton(
                  tooltip: '关闭播放器',
                  onPressed: close,
                  icon: const Icon(Icons.close)),
            ]),
            StreamBuilder<Duration>(
                stream: player.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final total = player.duration ?? Duration.zero;
                  final maximum = total.inMilliseconds.toDouble();
                  return Row(children: [
                    Text(musicTime(position),
                        style: theme.textTheme.labelSmall),
                    Expanded(
                        child: Slider(
                      value: maximum > 0
                          ? position.inMilliseconds.toDouble().clamp(0, maximum)
                          : 0,
                      max: maximum > 0 ? maximum : 1,
                      onChanged: maximum > 0
                          ? (value) =>
                              player.seek(Duration(milliseconds: value.round()))
                          : null,
                    )),
                    Text(musicTime(total), style: theme.textTheme.labelSmall),
                  ]);
                }),
          ]),
        ));
  }
}
