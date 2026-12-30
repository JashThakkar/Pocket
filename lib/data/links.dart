/// Finds the videos in any kind of YouTube links, including text shared from
/// the YouTube app. Keeps their order and leaves out repeats.
List<String> youtubeIds(String text) {
  final found = <String>{};
  // Links pasted without a gap between them still count separately.
  text = text.replaceAllMapped(RegExp('https?://', caseSensitive: false), (m) => ' ${m[0]}');
  final valid = RegExp(r'^[A-Za-z0-9_-]{11}$');
  for (final m in RegExp(r'(?:https?://)?[^\s<>"]+', caseSensitive: false).allMatches(text)) {
    var raw = m[0]!;
    if (!raw.toLowerCase().startsWith('http')) raw = 'https://$raw';
    final uri = Uri.tryParse(raw);
    if (uri == null) continue;
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|music)\.'), '');
    final parts = uri.pathSegments;
    String? id;
    if (host == 'youtu.be' && parts.isNotEmpty) {
      id = parts.first;
    } else if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
      if (parts.length > 1 && const {'shorts', 'embed', 'live', 'v'}.contains(parts.first)) {
        id = parts[1];
      } else {
        id = uri.queryParameters['v'];
      }
    }
    if (id != null && valid.hasMatch(id)) found.add(id);
  }
  return found.toList();
}

String? youtubeId(String text) => youtubeIds(text).firstOrNull;

String youtubeUrl(String id) => 'https://www.youtube.com/watch?v=$id';

/// Turns yt-dlp's video details into a tidy song title and artist.
({String title, String artist}) songNames(Map<String, dynamic> info) {
  String text(String key) => (info[key] as String? ?? '').trim();
  // Official music uploads carry proper track details.
  if (text('track').isNotEmpty && text('artist').isNotEmpty) {
    return (title: text('track'), artist: text('artist'));
  }
  var uploader = text('uploader').isNotEmpty ? text('uploader') : text('channel');
  uploader = uploader.replaceFirst(RegExp(r'\s+-\s+Topic$'), '');
  final noise = RegExp(
    r'\s*[\(\[][^\)\]]*\b(official|lyrics?|audio|video|visuali[sz]er|hd|hq|4k|mv|m/v)\b[^\)\]]*[\)\]]',
    caseSensitive: false,
  );
  final original = text('title');
  var title = original.replaceAll(noise, '').trim();
  if (title.isEmpty) title = original.isEmpty ? 'Untitled' : original;
  final split = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(title);
  if (split != null) return (title: split[2]!.trim(), artist: split[1]!.trim());
  return (title: title, artist: uploader);
}
