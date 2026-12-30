import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../data/library.dart';
import '../data/models.dart';

/// Plays songs and keeps the notification, lock screen and headphones in step.
class PocketPlayer extends BaseAudioHandler with SeekHandler, ChangeNotifier {
  PocketPlayer(this.library) {
    _audio.playbackEventStream.listen((_) => _publish(), onError: (Object e) => debugPrint('Playback: $e'));
    _audio.playingStream.listen((_) => _publish());
    _audio.currentIndexStream.listen((_) => _publish());
    _audio.shuffleModeEnabledStream.listen((_) => _publish());
    _audio.loopModeStream.listen((_) => _publish());
    _audio.errorStream.listen((_) => _skipBroken());
    library.addListener(_libraryChanged);
  }

  final Library library;
  final AudioPlayer _audio = AudioPlayer();
  List<String> _queue = [];
  Timer? _sleep;
  DateTime? sleepAt;
  int _errors = 0;
  String? _savedState;

  Future<void> init() async {
    await (await AudioSession.instance).configure(const AudioSessionConfiguration.music());
    await _restore();
  }

  bool get playing => _audio.playing && _audio.processingState != ProcessingState.completed;
  bool get shuffling => _audio.shuffleModeEnabled;
  LoopMode get loop => _audio.loopMode;
  Duration get position => _audio.position;
  Stream<Duration> get positions => _audio.positionStream;
  Duration get length => _audio.duration ?? Duration(seconds: current?.seconds ?? 0);

  Song? get current {
    final i = _audio.currentIndex;
    return i == null || i >= _queue.length ? null : library.song(_queue[i]);
  }

  /// The songs still to come, in the order they will really play.
  List<({int index, Song song})> get upNext {
    final order = _audio.effectiveIndices;
    final at = order.indexOf(_audio.currentIndex ?? -1);
    return [
      for (final i in order.skip(at + 1))
        if (i < _queue.length)
          if (library.song(_queue[i]) case final song?) (index: i, song: song),
    ];
  }

  AudioSource _source(Song s) => AudioSource.file(library.path(s.file), tag: s.id);

  Future<void> playSongs(List<Song> songs, {int start = 0, bool? shuffle}) async {
    if (songs.isEmpty) return;
    if (shuffle != null) await _audio.setShuffleModeEnabled(shuffle);
    if (shuffle == true) start = Random().nextInt(songs.length);
    await _load(songs, start, Duration.zero);
    unawaited(_audio.play());
  }

  Future<void> _load(List<Song> songs, int index, Duration at) async {
    _queue = [for (final s in songs) s.id];
    try {
      await _audio.setAudioSources([for (final s in songs) _source(s)], initialIndex: index, initialPosition: at);
      if (shuffling) await _audio.shuffle();
    } on PlayerInterruptedException {
      // Another song was picked while this one loaded.
    } on PlayerException catch (e) {
      debugPrint('Could not load: ${e.message}');
    }
    _publish();
  }

  Future<void> playNext(Song song) => _insert(song, (_audio.currentIndex ?? -1) + 1);
  Future<void> addToQueue(Song song) => _insert(song, _queue.length);

  Future<void> _insert(Song song, int at) async {
    if (_queue.isEmpty) return playSongs([song]);
    _queue.insert(at, song.id);
    await _audio.insertAudioSource(at, _source(song));
    _publish();
  }

  Future<void> jumpTo(int index) async {
    await _audio.seek(Duration.zero, index: index);
    unawaited(_audio.play());
  }

  Future<void> toggleShuffle() async {
    if (!shuffling) await _audio.shuffle();
    await _audio.setShuffleModeEnabled(!shuffling);
  }

  Future<void> cycleLoop() => _audio.setLoopMode(switch (loop) {
        LoopMode.off => LoopMode.all,
        LoopMode.all => LoopMode.one,
        LoopMode.one => LoopMode.off,
      });

  void sleepIn(Duration? after) {
    _sleep?.cancel();
    sleepAt = after == null ? null : DateTime.now().add(after);
    _sleep = after == null
        ? null
        : Timer(after, () {
            sleepAt = null;
            pause();
          });
    notifyListeners();
  }

  @override
  Future<void> play() async {
    if (_audio.processingState == ProcessingState.completed) {
      await _audio.seek(Duration.zero, index: _audio.effectiveIndices.firstOrNull);
    }
    unawaited(_audio.play());
  }

  @override
  Future<void> pause() async {
    await _audio.pause();
    _remember();
  }

  @override
  Future<void> seek(Duration position) => _audio.seek(position);

  @override
  Future<void> skipToNext() => _audio.seekToNext();

  /// Goes back to the start of the song first, as most players do.
  @override
  Future<void> skipToPrevious() => _audio.position.inSeconds >= 3 || !_audio.hasPrevious
      ? _audio.seek(Duration.zero)
      : _audio.seekToPrevious();

  @override
  Future<void> stop() async {
    _remember();
    await _audio.stop();
    await super.stop();
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!playing) await stop();
  }

  void _skipBroken() {
    // A missing or damaged file shouldn't stop the music, or loop forever.
    if (++_errors > 3 || !_audio.hasNext) return;
    _audio.seekToNext().then((_) => _audio.play());
  }

  void _libraryChanged() {
    for (var i = _queue.length - 1; i >= 0; i--) {
      if (library.song(_queue[i]) != null) continue;
      _queue.removeAt(i);
      unawaited(_audio.removeAudioSourceAt(i));
    }
    _publish();
  }

  void _publish() {
    final song = current;
    if (_audio.processingState == ProcessingState.ready) _errors = 0;
    if (song != null) {
      final item = MediaItem(
        id: song.id,
        title: song.title,
        artist: song.artist,
        duration: length,
        artUri: song.cover == null ? null : Uri.file(library.path(song.cover!)),
      );
      final last = mediaItem.value;
      if (last?.id != item.id || last?.duration != item.duration || last?.title != item.title || last?.artist != item.artist) {
        mediaItem.add(item);
      }
      if (last?.id != item.id) _remember();
    } else if (mediaItem.value != null) {
      mediaItem.add(null);
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: song == null
          ? AudioProcessingState.idle
          : switch (_audio.processingState) {
              ProcessingState.idle => AudioProcessingState.idle,
              ProcessingState.loading => AudioProcessingState.loading,
              ProcessingState.buffering => AudioProcessingState.buffering,
              ProcessingState.ready => AudioProcessingState.ready,
              ProcessingState.completed => AudioProcessingState.completed,
            },
      playing: playing,
      updatePosition: _audio.position,
      queueIndex: _audio.currentIndex,
    ));
    notifyListeners();
  }

  /// Remembers the queue so the app opens where it was left.
  void _remember() {
    if (_queue.isEmpty) return;
    final state = '${_queue.join(',')}|${_audio.currentIndex}|${_audio.position.inSeconds}';
    if (state == _savedState) return;
    _savedState = state;
    unawaited(library.set('session', {
      'queue': _queue,
      'index': _audio.currentIndex ?? 0,
      'seconds': _audio.position.inSeconds,
    }, quiet: true));
  }

  Future<void> _restore() async {
    final session = library.setting<Map<String, dynamic>>('session');
    if (session == null) return;
    final ids = (session['queue'] as List).cast<String>();
    final wanted = ids.elementAtOrNull(session['index'] as int);
    final songs = [for (final id in ids) ?library.song(id)];
    if (songs.isEmpty) return;
    final index = songs.indexWhere((s) => s.id == wanted);
    await _load(songs, max(index, 0), Duration(seconds: index < 0 ? 0 : session['seconds'] as int));
  }
}
