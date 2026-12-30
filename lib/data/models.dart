/// A song saved on this phone.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.file,
    required this.added,
    this.cover,
    this.seconds = 0,
    this.videoId,
  });

  final String id;
  final String title;
  final String artist;

  /// Paths are relative to the library folder, which can move between installs.
  final String file;
  final String? cover;
  final int seconds;
  final String? videoId;
  final DateTime added;

  Song copyWith({String? title, String? artist}) => Song(
        id: id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        file: file,
        cover: cover,
        seconds: seconds,
        videoId: videoId,
        added: added,
      );

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return title.toLowerCase().contains(q) || artist.toLowerCase().contains(q);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'file': file,
        'cover': cover,
        'seconds': seconds,
        'videoId': videoId,
        'added': added.toIso8601String(),
      };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String? ?? '',
        file: j['file'] as String,
        cover: j['cover'] as String?,
        seconds: j['seconds'] as int? ?? 0,
        videoId: j['videoId'] as String?,
        added: DateTime.parse(j['added'] as String),
      );
}

class Playlist {
  const Playlist({required this.id, required this.name, this.songIds = const []});

  final String id;
  final String name;
  final List<String> songIds;

  Playlist copyWith({String? name, List<String>? songIds}) =>
      Playlist(id: id, name: name ?? this.name, songIds: songIds ?? this.songIds);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'songIds': songIds};

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: j['name'] as String,
        songIds: (j['songIds'] as List).cast<String>(),
      );
}

enum SongSort { newest, title, artist }

String clock(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  final m = d.inMinutes % 60;
  return d.inHours > 0 ? '${d.inHours}:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

String countSongs(int n) => n == 1 ? '1 song' : '$n songs';
