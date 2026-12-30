import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket/data/library.dart';
import 'package:pocket/data/models.dart';

Song song(String id, {String? title, int day = 1}) =>
    Song(id: id, title: title ?? id, artist: 'Artist', file: 'songs/$id/song.m4a', added: DateTime(2026, 1, day));

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('pocket_test'));
  tearDown(() => root.delete(recursive: true));

  Future<Library> open() async {
    final l = Library(root);
    await l.load();
    return l;
  }

  test('songs, playlists and settings survive a restart', () async {
    final l = await open();
    await l.addSong(song('a'));
    await l.addSong(song('b', day: 2));
    final p = l.createPlaylist('Gym', ['a']);
    expect(l.addToPlaylist(p.id, ['a', 'b']), 1);
    l.moveInPlaylist(p.id, 0, 1);
    l.renamePlaylist(p.id, 'Car');
    await l.set('format', 'mp3');
    await l.editSong('a', title: 'New', artist: 'Me');

    final again = await open();
    expect(again.sorted(SongSort.newest).map((s) => s.id), ['b', 'a']);
    expect(again.playlists.single.name, 'Car');
    expect(again.playlists.single.songIds, ['b', 'a']);
    expect(again.setting<String>('format'), 'mp3');
    expect(again.song('a')!.title, 'New');
  });

  test('a damaged library file falls back to the backup', () async {
    final l = await open();
    await l.addSong(song('a'));
    await l.addSong(song('b'));
    await File('${root.path}/library.json').writeAsString('{"songs": [');
    expect((await open()).song('a'), isNotNull);
  });

  test('deleting a song removes its files and playlist entries', () async {
    final l = await open();
    await l.addSong(song('a'));
    final p = l.createPlaylist('Gym', ['a']);
    final file = File('${l.songDir('a').path}/song.m4a');
    await file.create(recursive: true);
    await l.deleteSong('a');
    expect(await file.exists(), isFalse);
    expect(l.playlist(p.id)!.songIds, isEmpty);
  });

  test('only unfinished downloads are cleared at start', () async {
    final l = await open();
    await l.addSong(song('keep'));
    await l.songDir('keep').create(recursive: true);
    await l.songDir('half').create(recursive: true);
    await open();
    expect(await l.songDir('keep').exists(), isTrue);
    expect(await l.songDir('half').exists(), isFalse);
  });
}
