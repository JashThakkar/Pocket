# Pocket

An Android music player for songs saved on the phone, made with Flutter. Paste or share a YouTube link and
the phone turns it into an audio file with yt-dlp, with no server or PC involved.

## Where things are
- `lib/data/`: the library (one JSON file plus a backup), link and title handling, the add queue, the converter interface
- `lib/player/`: playback, notification, headphone buttons, sleep timer
- `lib/ui/`: screens. `pocket_view.dart` is the player, `tone.dart` holds the colours (black, grey and white with one blue accent)
- `android/.../Converter.kt`: runs yt-dlp. The only part another platform would need to replace

## Build and test (PowerShell)
Set `JAVA_HOME` to `C:\dev\jdk-21` and `ANDROID_HOME` to `C:\dev\android-sdk`. Flutter is in `C:\dev\flutter\bin`.
- Tests: `flutter test`
- Phone version: `flutter build apk --release --split-per-abi --target-platform android-arm64`
- Emulator: `pocket` (use `--target-platform android-x64`)

## Good to know
- The yt-dlp that ships in the app is old and YouTube refuses it. The app updates it before the first song, weekly,
  and again when a link fails (`lib/data/adder.dart`).
- Release builds are signed with this PC's debug key (`~/.android/debug.keystore`). A build signed with another key
  can't install over the app, and uninstalling deletes the saved songs. Keep a copy of that file.
- Raise `version` in `pubspec.yaml` for each new build.
- youtubedl-android is GPL-3.0, so sharing the app means sharing its source too.
