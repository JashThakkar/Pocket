import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';

/// Every song, playlist and setting, kept in one small file next to the music.
class Library extends ChangeNotifier {
  Library(this.root);

  final Directory root;
  final Map<String, Song> _songs = {};
  List<Playlist> _playlists = [];
  Map<String, dynamic> _settings = {};
  Future<void> _saving = Future.value();

  File get _file => File('${root.path}/library.json');
  File get _backup => File('${root.path}/library.bak.json');
  Directory songDir(String id) => Directory('${root.path}/songs/$id');
  String path(String relative) => '${root.path}/$relative';

  List<Playlist> get playlists => List.unmodifiable(_playlists);
  int get length => _songs.length;
  Song? song(String id) => _songs[id];
  Playlist? playlist(String id) => _playlists.where((p) => p.id == id).firstOrNull;
  List<Song> songsIn(Playlist p) => [for (final id in p.songIds) ?_songs[id]];
  Song? byVideo(String videoId) => _songs.values.where((s) => s.videoId == videoId).firstOrNull;

  List<Song> sorted(SongSort sort) {
    int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    return _songs.values.toList()
      ..sort((a, b) => switch (sort) {
            SongSort.newest => b.added.compareTo(a.added),
            SongSort.title => text(a.title, b.title),
            SongSort.artist => text('${a.artist}\n${a.title}', '${b.artist}\n${b.title}'),
          });
  }

  Future<void> load() async {
    await root.create(recursive: true);
    for (final file in [_file, _backup]) {
      if (!await file.exists()) continue;
      try {
        _read(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
        await _clearLeftovers();
        return;
      } catch (e) {
        debugPrint('Could not read ${file.path}: $e');
        _songs.clear();
      }
    }
  }

  void _read(Map<String, dynamic> j) {
    for (final s in j['songs'] as List) {
      final song = Song.fromJson(s as Map<String, dynamic>);
      _songs[song.id] = song;
    }
    _playlists = [for (final p in j['playlists'] as List) Playlist.fromJson(p as Map<String, dynamic>)];
    _settings = (j['settings'] as Map<String, dynamic>?) ?? {};
  }

  /// Removes half-finished downloads from a session that was closed mid-way.
  Future<void> _clearLeftovers() async {
    final songs = Directory('${root.path}/songs');
    if (!await songs.exists()) return;
    await for (final dir in songs.list()) {
      if (dir is Directory && !_songs.containsKey(dir.uri.pathSegments.where((s) => s.isNotEmpty).last)) {
        await dir.delete(recursive: true);
      }
    }
  }

  Future<void> _changed() {
    notifyListeners();
    return save();
  }

  /// Writes to a side file first, so a crash never leaves a broken library.
  Future<void> save() {
    final text = jsonEncode({
      'songs': [for (final s in _songs.values) s.toJson()],
      'playlists': [for (final p in _playlists) p.toJson()],
      'settings': _settings,
    });
    return _saving = _saving.then((_) async {
      final next = File('${root.path}/library.new.json');
      await next.writeAsString(text, flush: true);
      if (await _file.exists()) await _file.copy(_backup.path);
      await next.rename(_file.path);
    }).catchError((Object e) => debugPrint('Could not save the library: $e'));
  }

  T? setting<T>(String key) => _settings[key] is T ? _settings[key] as T : null;

  Future<void> set(String key, Object? value, {bool quiet = false}) {
    _settings[key] = value;
    return quiet ? save() : _changed();
  }

  Future<void> addSong(Song song) {
    _songs[song.id] = song;
    return _changed();
  }

  Future<void> editSong(String id, {required String title, required String artist}) {
    final song = _songs[id];
    if (song == null) return Future.value();
    _songs[id] = song.copyWith(title: title, artist: artist);
    return _changed();
  }

  Future<void> deleteSong(String id) async {
    if (_songs.remove(id) == null) return;
    _playlists = [
      for (final p in _playlists) p.copyWith(songIds: p.songIds.where((s) => s != id).toList()),
    ];
    await _changed();
    final dir = songDir(id);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Playlist createPlaylist(String name, [List<String> songIds = const []]) {
    final p = Playlist(id: newId(), name: name, songIds: songIds);
    _playlists = [..._playlists, p];
    _changed();
    return p;
  }

  void _update(String id, Playlist Function(Playlist) change) {
    _playlists = [for (final p in _playlists) p.id == id ? change(p) : p];
    _changed();
  }

  void renamePlaylist(String id, String name) => _update(id, (p) => p.copyWith(name: name));

  /// Adds songs that aren't in the playlist yet and says how many were new.
  int addToPlaylist(String id, Iterable<String> songIds) {
    final have = playlist(id)?.songIds ?? const [];
    final fresh = songIds.where((s) => !have.contains(s)).toList();
    if (fresh.isNotEmpty) _update(id, (p) => p.copyWith(songIds: [...p.songIds, ...fresh]));
    return fresh.length;
  }

  void removeFromPlaylist(String id, String songId) =>
      _update(id, (p) => p.copyWith(songIds: p.songIds.where((s) => s != songId).toList()));

  /// [to] is the final position, after the song has been lifted out.
  void moveInPlaylist(String id, int from, int to) => _update(id, (p) {
        final ids = [...p.songIds];
        ids.insert(to, ids.removeAt(from));
        return p.copyWith(songIds: ids);
      });

  void deletePlaylist(String id) {
    _playlists = _playlists.where((p) => p.id != id).toList();
    _changed();
  }
}

int _last = 0;
String newId() {
  final now = DateTime.now().microsecondsSinceEpoch;
  _last = now > _last ? now : _last + 1;
  return _last.toRadixString(36);
}
