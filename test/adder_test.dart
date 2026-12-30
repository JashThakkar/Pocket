import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket/data/adder.dart';
import 'package:pocket/data/converter.dart';
import 'package:pocket/data/library.dart';

class FakeConverter implements Converter {
  final log = <String>[];
  final failures = <String>[];
  bool updateFails = false;
  bool writesAudio = true;
  Completer<void>? hold;
  @override
  final progress = const Stream.empty();

  @override
  Future<void> convert({required String id, required String url, required String dir, required String format}) async {
    log.add('convert');
    if (hold != null) await hold!.future;
    if (failures.isNotEmpty) throw ConvertFailed(failures.removeAt(0));
    if (writesAudio) await File('$dir/song.$format').writeAsString('x');
    await File('$dir/song.info.json').writeAsString(jsonEncode({'title': 'Band - Tune', 'duration': 61.4}));
  }

  @override
  Future<void> cancel(String id) async {
    log.add('cancel');
    hold?.completeError(ConvertCancelled());
  }

  @override
  Future<void> update() async {
    log.add('update');
    if (updateFails) throw ConvertFailed('offline');
  }

  @override
  Future<String?> version() async => 'test';
}

void main() {
  late Directory root;
  late Library library;
  late FakeConverter fake;
  late Adder adder;
  const link = 'https://youtu.be/aqz-KE-bpKQ';

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pocket_test');
    library = Library(root);
    await library.load();
    fake = FakeConverter();
    adder = Adder(library, fake, measure: (_) async => const Duration(seconds: 5));
  });
  tearDown(() async {
    await library.save();
    await root.delete(recursive: true);
  });

  Future<AddJob> finish() async {
    final job = adder.jobs.first;
    final limit = DateTime.now().add(const Duration(seconds: 5));
    while (job.active && !job.cancelled && DateTime.now().isBefore(limit)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return job;
  }

  Future<void> updatedAgo(Duration d) => library.set('updated', DateTime.now().subtract(d).toIso8601String());

  test('first song updates the downloader, then saves', () async {
    expect(adder.add(link), AddResult.started);
    expect((await finish()).state, JobState.done);
    expect(fake.log, ['update', 'convert']);
    final song = library.byVideo('aqz-KE-bpKQ')!;
    expect((song.title, song.artist, song.seconds), ('Tune', 'Band', 61));
    expect(File(library.path(song.file)).existsSync(), isTrue);
    expect(adder.add(link), AddResult.alreadySaved);
  });

  test('updates and retries when YouTube breaks the downloader', () async {
    await updatedAgo(const Duration(days: 1));
    fake.failures.add('HTTP Error 403: Forbidden');
    adder.add(link);
    expect((await finish()).state, JobState.done);
    expect(fake.log, ['convert', 'update', 'convert']);
  });

  test('does not retry a video that is gone, and leaves nothing behind', () async {
    await updatedAgo(const Duration(days: 1));
    fake.failures.add('ERROR: This video is unavailable');
    adder.add(link);
    final job = await finish();
    expect(job.state, JobState.failed);
    expect(job.problem, contains('no longer on YouTube'));
    expect(fake.log, ['convert']);
    expect(library.songDir(job.id).existsSync(), isFalse);
  });

  test('a failed update still tries the link', () async {
    fake.updateFails = true;
    adder.add(link);
    expect((await finish()).state, JobState.done);
  });

  test('live videos are explained', () async {
    fake.writesAudio = false;
    adder.add(link);
    expect((await finish()).problem, contains('Live videos'));
  });

  test('cancelling saves nothing and the next link still runs', () async {
    fake.hold = Completer();
    adder.add(link);
    while (!fake.log.contains('convert')) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    adder.remove(adder.jobs.first);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(library.length, 0);
    fake.hold = null;
    adder.add('https://youtu.be/BaW_jenozKc');
    expect((await finish()).state, JobState.done);
  });

  test('imports a file, and cleans up one that is not audio', () async {
    await adder.importFile('Band - Mine.mp3', (f) => f.writeAsString('x'));
    expect(library.length, 1);
    final bad = Adder(library, fake, measure: (_) async => throw 'not audio');
    await expectLater(bad.importFile('x.mp3', (f) => f.writeAsString('x')), throwsA(anything));
    expect(Directory('${root.path}/songs').listSync(), hasLength(1));
  });

  Future<void> finishAll(Adder a) async {
    final limit = DateTime.now().add(const Duration(seconds: 5));
    while (a.jobs.any((j) => j.active) && DateTime.now().isBefore(limit)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  const three = ['aqz-KE-bpKQ', 'BaW_jenozKc', 'zKC17254flc'];
  List<String?> videosIn(String playlist) =>
      [for (final s in library.songsIn(library.playlist(playlist)!)) s.videoId];

  test('several links fill a playlist in order, and a failed one can be retried', () async {
    await updatedAgo(const Duration(minutes: 5));
    fake.failures.add('ERROR: Unable to resolve host');
    final list = library.createPlaylist('Evening').id;
    adder.addAll(three, playlistId: list);
    await finishAll(adder);
    expect(videosIn(list), three.sublist(1));
    adder.retry(adder.jobs.where((j) => j.state == JobState.failed).toList());
    await finishAll(adder);
    expect(videosIn(list), unorderedEquals(three));
    // Songs already on the phone only need to join the playlist.
    final other = library.createPlaylist('Other').id;
    adder.addAll(three, playlistId: other);
    expect(videosIn(other), three);
  });

  test('carries on after the app is closed part way', () async {
    fake.hold = Completer();
    final list = library.createPlaylist('Evening').id;
    adder.addAll(three, playlistId: list);
    await library.save();
    library = Library(root);
    await library.load();
    final again = Adder(library, FakeConverter(), measure: (_) async => null)..resume();
    await finishAll(again);
    expect(videosIn(list), three);
    await library.save();
    expect(library.setting<List<dynamic>>('pending'), isEmpty);
  });
}
