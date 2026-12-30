import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/adder.dart';
import 'data/converter.dart';
import 'data/library.dart';
import 'player/player.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final home = await getApplicationDocumentsDirectory();
  final library = Library(Directory('${home.path}/pocket'));
  await library.load();
  final player = await AudioService.init(
    builder: () => PocketPlayer(library),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.jash.pocket.playback',
      androidNotificationChannelName: 'Playing music',
      androidNotificationIcon: 'drawable/ic_note',
      androidNotificationOngoing: true,
    ),
  );
  await player.init();
  final adder = Adder(library, AndroidConverter(), measure: _measure)..resume();
  runApp(PocketApp(library: library, player: player, adder: adder));
}

/// Opens a file just long enough to learn its length. Fails if it isn't audio.
Future<Duration?> _measure(String path) async {
  final probe = AudioPlayer();
  try {
    return await probe.setFilePath(path);
  } finally {
    await probe.dispose();
  }
}
