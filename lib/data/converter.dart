import 'package:flutter/services.dart';

class ConvertCancelled implements Exception {}

class ConvertFailed implements Exception {
  ConvertFailed(this.details);
  final String details;
}

/// Turns a link into an audio file. Android does it with yt-dlp on the phone;
/// another platform only needs its own version of this class.
abstract interface class Converter {
  /// Saves song.m4a or song.mp3, song.jpg and song.info.json into [dir].
  Future<void> convert({required String id, required String url, required String dir, required String format});
  Future<void> cancel(String id);
  Future<void> update();
  Future<String?> version();
  Stream<({String id, double percent})> get progress;
}

class AndroidConverter implements Converter {
  static const _calls = MethodChannel('pocket/converter');
  static const _events = EventChannel('pocket/converter/progress');

  @override
  late final progress = _events.receiveBroadcastStream().map((e) {
    final m = e as Map;
    return (id: m['id'] as String, percent: m['percent'] as double);
  });

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _calls.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw ConvertCancelled();
      throw ConvertFailed(e.message ?? '');
    }
  }

  @override
  Future<void> convert({required String id, required String url, required String dir, required String format}) =>
      _call<String>('convert', {'id': id, 'url': url, 'dir': dir, 'format': format});

  @override
  Future<void> cancel(String id) => _call<void>('cancel', {'id': id});

  @override
  Future<void> update() => _call<String>('update');

  @override
  Future<String?> version() => _call<String>('version');
}
