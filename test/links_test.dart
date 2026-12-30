import 'package:flutter_test/flutter_test.dart';
import 'package:pocket/data/links.dart';

void main() {
  test('finds the video in every kind of link', () {
    for (final link in [
      'https://www.youtube.com/watch?v=aqz-KE-bpKQ',
      'https://youtu.be/aqz-KE-bpKQ?si=abc123',
      'https://m.youtube.com/watch?app=desktop&v=aqz-KE-bpKQ&t=10s',
      'https://music.youtube.com/watch?v=aqz-KE-bpKQ&list=RDAMVM',
      'https://www.youtube.com/shorts/aqz-KE-bpKQ',
      'https://www.youtube.com/live/aqz-KE-bpKQ?feature=share',
      'youtube.com/watch?v=aqz-KE-bpKQ',
      'Watch this: https://youtu.be/aqz-KE-bpKQ thanks',
    ]) {
      expect(youtubeId(link), 'aqz-KE-bpKQ', reason: link);
    }
  });

  test('finds several links in order, without repeats', () {
    const a = 'https://youtu.be/zKC17254flc?is=KEgD-U1x', b = 'https://youtu.be/L-y1sr1qUlE?is=2o27', c = 'https://youtu.be/7uOgqaPhZ8g';
    for (final gap in [' ', '\n', '']) {
      expect(youtubeIds([a, b, a, c].join(gap)), ['zKC17254flc', 'L-y1sr1qUlE', '7uOgqaPhZ8g'], reason: 'gap "$gap"');
    }
  });

  test('refuses anything else', () {
    for (final link in [
      '',
      'hello',
      '--exec rm',
      'https://example.com/watch?v=aqz-KE-bpKQ',
      'https://youtube.com.evil.com/watch?v=aqz-KE-bpKQ',
      'https://www.youtube.com/playlist?list=PL123',
      'https://youtu.be/short',
      'http://[bad',
    ]) {
      expect(youtubeId(link), isNull, reason: link);
    }
  });

  test('tidies titles', () {
    ({String title, String artist}) names(String title, [String by = 'Some Channel']) => songNames({'title': title, 'uploader': by});
    expect(names('The Band - Big Song (Official Video)'), (title: 'Big Song', artist: 'The Band'));
    expect(names('Big Song [Lyrics]', 'The Band - Topic'), (title: 'Big Song', artist: 'The Band'));
    expect(names('Big Song (Live in Paris)'), (title: 'Big Song (Live in Paris)', artist: 'Some Channel'));
    expect(names('(Official Audio)').title, '(Official Audio)');
    expect(songNames({'title': 'x', 'track': 'Real', 'artist': 'Person'}), (title: 'Real', artist: 'Person'));
    expect(songNames({}), (title: 'Untitled', artist: ''));
  });
}
