import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'converter.dart';
import 'library.dart';
import 'links.dart';
import 'models.dart';

enum JobState { waiting, preparing, downloading, saving, done, failed }

class AddJob {
  AddJob(this.videoId, {this.playlistId}) : id = newId();

  final String id;
  final String videoId;

  /// Where the song goes once it is saved, besides Songs.
  String? playlistId;
  JobState state = JobState.waiting;
  double percent = 0;
  String? title;
  String? problem;
  bool cancelled = false;

  bool get active => state != JobState.done && state != JobState.failed;
}

enum AddResult { started, notALink, alreadySaved, alreadyAdding }

/// The list on the Add page. Works through links one at a time and keeps the
/// downloader current, because YouTube regularly stops old versions working.
class Adder extends ChangeNotifier {
  Adder(this.library, this.converter, {required this.measure}) {
    _progress = converter.progress.listen(_onProgress);
  }

  final Library library;
  final Converter converter;
  final Future<Duration?> Function(String path) measure;
  final List<AddJob> jobs = [];
  late final StreamSubscription<Object?> _progress;
  bool _busy = false;
  bool updating = false;

  static const _freshFor = Duration(days: 7);

  String get format => library.setting<String>('format') ?? 'm4a';

  AddResult add(String text) {
    final videoId = youtubeId(text);
    if (videoId == null) return AddResult.notALink;
    if (library.byVideo(videoId) != null) return AddResult.alreadySaved;
    if (jobs.any((j) => j.active && j.videoId == videoId)) return AddResult.alreadyAdding;
    addAll([videoId]);
    return AddResult.started;
  }

  /// Lines up several videos, saved in this order. Ones that are already saved
  /// go straight into the playlist.
  void addAll(Iterable<String> videoIds, {String? playlistId}) {
    for (final videoId in videoIds) {
      final saved = library.byVideo(videoId);
      final adding = jobs.where((j) => j.active && j.videoId == videoId).firstOrNull;
      if (saved != null) {
        if (playlistId != null) library.addToPlaylist(playlistId, [saved.id]);
      } else if (adding != null) {
        adding.playlistId = playlistId ?? adding.playlistId;
      } else {
        jobs.removeWhere((j) => j.videoId == videoId);
        jobs.add(AddJob(videoId, playlistId: playlistId));
      }
    }
    _start();
  }

  /// Carries on with whatever was left when the app was last closed.
  void resume() {
    for (final p in library.setting<List<dynamic>>('pending') ?? const []) {
      addAll([p['video'] as String], playlistId: p['playlist'] as String?);
    }
  }

  void retry(Iterable<AddJob> failed) {
    for (final job in failed) {
      job
        ..state = JobState.waiting
        ..problem = null
        ..percent = 0;
    }
    _start();
  }

  void _start() {
    notifyListeners();
    unawaited(_remember());
    unawaited(_work());
  }

  Future<void> _remember() => library.set(
        'pending',
        [for (final j in jobs.where((j) => j.active)) {'video': j.videoId, 'playlist': j.playlistId}],
        quiet: true,
      );

  /// Stops the job if it is running, then takes it off the list.
  void remove(AddJob job) {
    final running = job.active && job.state != JobState.waiting;
    job.cancelled = true;
    jobs.remove(job);
    if (running) unawaited(converter.cancel(job.id).catchError((_) {}));
    notifyListeners();
    unawaited(_remember());
  }

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      while (true) {
        final job = jobs.where((j) => j.state == JobState.waiting).firstOrNull;
        if (job == null) return;
        await _run(job);
        unawaited(_remember());
      }
    } finally {
      _busy = false;
    }
  }

  DateTime? get lastUpdate => DateTime.tryParse(library.setting<String>('updated') ?? '');
  bool _olderThan(Duration age) => lastUpdate == null || DateTime.now().difference(lastUpdate!) > age;

  /// Returns whether the update worked.
  Future<bool> updateDownloader() async {
    updating = true;
    notifyListeners();
    try {
      await converter.update();
      await library.set('updated', DateTime.now().toIso8601String(), quiet: true);
      return true;
    } on ConvertFailed catch (e) {
      debugPrint('Downloader update failed: ${e.details}');
      return false;
    } finally {
      updating = false;
      notifyListeners();
    }
  }

  void _set(AddJob job, JobState state) {
    job.state = state;
    notifyListeners();
  }

  Future<void> _run(AddJob job) async {
    final dir = library.songDir(job.id);
    try {
      _set(job, JobState.preparing);
      if (_olderThan(_freshFor)) await updateDownloader();
      _check(job);
      try {
        await _convert(job, dir);
      } on ConvertFailed catch (e) {
        // Most failures are YouTube changing something, so update and try once more.
        if (_isPermanent(e.details) || !_olderThan(const Duration(hours: 1))) rethrow;
        if (!await updateDownloader()) rethrow;
        _check(job);
        await _convert(job, dir);
      }
      _check(job);
      _set(job, JobState.saving);
      final song = await _save(job, dir);
      _check(job);
      await library.addSong(song);
      if (job.playlistId case final to?) library.addToPlaylist(to, [song.id]);
      job.title = song.title;
      _set(job, JobState.done);
    } on ConvertCancelled {
      await _discard(dir);
    } catch (e) {
      debugPrint('Adding failed: ${e is ConvertFailed ? e.details : e}');
      await _discard(dir);
      if (job.cancelled) return;
      job.problem = explain(e is ConvertFailed ? e.details : '$e');
      _set(job, JobState.failed);
    }
  }

  void _check(AddJob job) {
    if (job.cancelled) throw ConvertCancelled();
  }

  Future<void> _discard(Directory dir) async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> _convert(AddJob job, Directory dir) async {
    job.percent = 0;
    await _discard(dir);
    await dir.create(recursive: true);
    await converter.convert(id: job.id, url: youtubeUrl(job.videoId), dir: dir.path, format: format);
  }

  void _onProgress(({String id, double percent}) p) {
    final job = jobs.where((j) => j.id == p.id && j.active).firstOrNull;
    if (job == null || job.state == JobState.saving) return;
    if (p.percent > 0) job.state = JobState.downloading;
    if (p.percent > job.percent) job.percent = p.percent.clamp(0, 100);
    if (job.title == null) unawaited(_readTitle(job));
    notifyListeners();
  }

  Future<void> _readTitle(AddJob job) async {
    try {
      final file = File('${library.songDir(job.id).path}/song.info.json');
      job.title = songNames(jsonDecode(await file.readAsString()) as Map<String, dynamic>).title;
      notifyListeners();
    } catch (_) {
      // Not written yet. The next progress step tries again.
    }
  }

  Future<Song> _save(AddJob job, Directory dir) async {
    final names = await dir.list().map((f) => f.uri.pathSegments.last).toList();
    final audio = names.where((n) => n == 'song.m4a' || n == 'song.mp3').firstOrNull;
    if (audio == null) throw ConvertFailed('no audio: is_live');
    final infoFile = File('${dir.path}/song.info.json');
    final info = jsonDecode(await infoFile.readAsString()) as Map<String, dynamic>;
    await infoFile.delete();
    final cover = File('${dir.path}/song.jpg');
    final hasCover = await cover.exists();
    final tidy = songNames(info);
    return Song(
      id: job.id,
      title: tidy.title,
      artist: tidy.artist,
      file: 'songs/${job.id}/$audio',
      cover: hasCover ? 'songs/${job.id}/song.jpg' : null,
      seconds: (info['duration'] as num?)?.round() ?? 0,
      videoId: job.videoId,
      added: DateTime.now(),
    );
  }

  /// Copies an audio file from the phone into the library.
  Future<void> importFile(String name, Future<void> Function(File target) copy) async {
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : 'mp3';
    final id = newId();
    final dir = library.songDir(id);
    await dir.create(recursive: true);
    final file = File('${dir.path}/song.$ext');
    try {
      await copy(file);
      final length = await measure(file.path);
      final tidy = songNames({'title': dot > 0 ? name.substring(0, dot) : name});
      await library.addSong(Song(
        id: id,
        title: tidy.title,
        artist: tidy.artist,
        file: 'songs/$id/song.$ext',
        seconds: length?.inSeconds ?? 0,
        added: DateTime.now(),
      ));
    } catch (_) {
      await _discard(dir);
      rethrow;
    }
  }

  static bool _isPermanent(String details) => RegExp(
        'unavailable|private video|removed|confirm your age|members-only|copyright|not available in your country|is_live|resolve|No address',
        caseSensitive: false,
      ).hasMatch(details);

  /// Says what went wrong and what to do, instead of showing yt-dlp's output.
  static String explain(String details) {
    bool has(String pattern) => RegExp(pattern, caseSensitive: false).hasMatch(details);
    if (has('resolve|No address|Network is unreachable|timed out')) {
      return 'No internet connection. Reconnect, then try again.';
    }
    if (has('private video')) return 'This video is private, so it can’t be saved.';
    if (has('confirm your age')) return 'This video is age restricted, so it can’t be saved.';
    if (has('members-only')) return 'This video is for channel members only.';
    if (has('is_live')) return 'Live videos can’t be saved. Try again after it ends.';
    if (has('not available in your country')) return 'This video is blocked in your country.';
    if (has('unavailable|removed|copyright')) return 'This video is no longer on YouTube.';
    if (has('No space left')) return 'Your phone is out of storage. Free some space, then try again.';
    return 'YouTube refused this link. Try again in a few minutes.';
  }

  @override
  void dispose() {
    _progress.cancel();
    super.dispose();
  }
}
