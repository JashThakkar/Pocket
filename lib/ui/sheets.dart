import 'package:material_ui/material_ui.dart';

import '../data/adder.dart';
import '../data/links.dart';
import '../data/models.dart';
import 'scope.dart';
import 'widgets.dart';

class _Option extends StatelessWidget {
  const _Option(this.icon, this.label, this.onTap, {this.selected = false, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = danger ? t.colorScheme.error : (selected ? t.colorScheme.primary : t.colorScheme.onSurface);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      minTileHeight: 54,
      leading: Icon(icon, color: color),
      title: Text(label, style: t.textTheme.titleMedium!.copyWith(color: color)),
      trailing: selected ? Icon(Icons.check_rounded, color: color) : null,
      onTap: onTap,
    );
  }
}

Future<T?> _sheet<T>(BuildContext context, Widget Function(BuildContext) build) => showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SafeArea(top: false, child: build(sheet)),
      ),
    );

/// Everything that can be done with one song.
Future<void> songSheet(BuildContext context, Song song, {Playlist? inside}) async {
  final pocket = Pocket.of(context);
  final action = await _sheet<String>(context, (sheet) {
    void pick(String s) => Navigator.pop(sheet, s);
    return SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Row(children: [
            Cover(song, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Text(song.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(sheet).textTheme.titleLarge),
            ),
          ]),
        ),
        _Option(Icons.playlist_play_rounded, 'Play next', () => pick('next')),
        _Option(Icons.queue_music_rounded, 'Add to queue', () => pick('queue')),
        _Option(Icons.playlist_add_rounded, 'Add to playlist', () => pick('playlist')),
        if (inside != null) _Option(Icons.playlist_remove_rounded, 'Remove from this playlist', () => pick('remove')),
        _Option(Icons.edit_rounded, 'Edit title and artist', () => pick('edit')),
        _Option(Icons.delete_outline_rounded, 'Delete from phone', () => pick('delete'), danger: true),
        const SizedBox(height: 8),
      ]),
    );
  });
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'next':
      await pocket.player.playNext(song);
      if (context.mounted) say(context, 'Playing next');
    case 'queue':
      await pocket.player.addToQueue(song);
      if (context.mounted) say(context, 'Added to queue');
    case 'playlist':
      await playlistSheet(context, [song.id]);
    case 'remove':
      pocket.library.removeFromPlaylist(inside!.id, song.id);
    case 'edit':
      await editSheet(context, song);
    case 'delete':
      final sure = await confirm(context,
          title: 'Delete this song?', body: '“${song.title}” will be removed from your phone and every playlist.', action: 'Delete');
      if (sure) await pocket.library.deleteSong(song.id);
  }
}

Future<void> playlistSheet(BuildContext context, List<String> songIds) async {
  final library = Pocket.of(context).library;
  final to = (await _choosePlaylist(context, 'Add to playlist'))?.id;
  if (to == null || !context.mounted) return;
  final added = library.addToPlaylist(to, songIds);
  final name = library.playlist(to)?.name;
  say(context, added == 0 ? 'Already in $name' : 'Added to $name');
}

/// Null when closed without choosing. The id is null for [without].
Future<({String? id})?> _choosePlaylist(BuildContext context, String title, {String? without}) async {
  final library = Pocket.of(context).library;
  final chosen = await _sheet<String>(
    context,
    (sheet) => ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 8), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Text(title, style: Theme.of(sheet).textTheme.titleLarge),
      ),
      _Option(Icons.add_rounded, 'New playlist', () => Navigator.pop(sheet, 'new')),
      for (final p in library.playlists) _Option(Icons.queue_music_rounded, p.name, () => Navigator.pop(sheet, 'to ${p.id}')),
      if (without != null) _Option(Icons.music_note_rounded, without, () => Navigator.pop(sheet, 'none')),
    ]),
  );
  if (chosen == null || !context.mounted) return null;
  if (chosen == 'none') return (id: null);
  if (chosen != 'new') return (id: chosen.substring(3));
  final name = await nameSheet(context, title: 'New playlist', action: 'Create playlist');
  return name == null ? null : (id: library.createPlaylist(name).id);
}

/// Adds every link in [text], asking for a playlist when there are several.
/// [added] is false when nothing was started, with a [problem] if there was one.
Future<({bool added, String? problem})> addLinks(BuildContext context, String text) async {
  final Pocket(:adder, :library) = Pocket.of(context);
  final ids = youtubeIds(text);
  if (ids.length < 2) {
    final problem = switch (adder.add(text)) {
      AddResult.started => null,
      AddResult.notALink => 'That isn’t a link to a YouTube video.',
      AddResult.alreadySaved => 'You already have this song.',
      AddResult.alreadyAdding => 'This song is already being added.',
    };
    return (added: problem == null, problem: problem);
  }
  final to = await _choosePlaylist(context, 'Add ${ids.length} songs to', without: 'Just Songs, no playlist');
  if (to == null) return (added: false, problem: null);
  adder.addAll(ids, playlistId: to.id);
  if (context.mounted) say(context, 'Adding ${ids.length} songs to ${library.playlist(to.id ?? '')?.name ?? 'Songs'}');
  return (added: true, problem: null);
}

Future<String?> nameSheet(BuildContext context, {required String title, required String action, String start = ''}) async {
  final values = await _fields(context, title, action, [('Name', start)]);
  return values?.first;
}

Future<void> editSheet(BuildContext context, Song song) async {
  final library = Pocket.of(context).library;
  final values = await _fields(context, 'Edit song', 'Save changes', [('Title', song.title), ('Artist', song.artist)]);
  if (values != null) await library.editSong(song.id, title: values[0], artist: values[1]);
}

/// The first field is required.
Future<List<String>?> _fields(BuildContext context, String title, String action, List<(String, String)> fields) =>
    _sheet<List<String>>(context, (_) => _FieldForm(title: title, action: action, fields: fields));

class _FieldForm extends StatefulWidget {
  const _FieldForm({required this.title, required this.action, required this.fields});
  final String title;
  final String action;
  final List<(String, String)> fields;

  @override
  State<_FieldForm> createState() => _FieldFormState();
}

class _FieldFormState extends State<_FieldForm> {
  late final inputs = [for (final (_, start) in widget.fields) TextEditingController(text: start)];

  @override
  void dispose() {
    for (final i in inputs) {
      i.dispose();
    }
    super.dispose();
  }

  void done() {
    if (inputs.first.text.trim().isEmpty) return;
    Navigator.pop(context, [for (final i in inputs) i.text.trim()]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(widget.title, style: t.textTheme.titleLarge),
        const SizedBox(height: 16),
        for (final (i, (label, _)) in widget.fields.indexed) ...[
          TextField(
            controller: inputs[i],
            autofocus: i == 0,
            textCapitalization: TextCapitalization.sentences,
            style: t.textTheme.bodyLarge,
            decoration: InputDecoration(labelText: label, fillColor: t.colorScheme.surfaceContainerHigh),
            textInputAction: i == inputs.length - 1 ? TextInputAction.done : TextInputAction.next,
            onSubmitted: i == inputs.length - 1 ? (_) => done() : null,
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 4),
        ValueListenableBuilder(
          valueListenable: inputs.first,
          builder: (_, value, _) =>
              FilledButton(onPressed: value.text.trim().isEmpty ? null : done, child: Text(widget.action)),
        ),
      ]),
    );
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final t = Theme.of(dialog);
        return AlertDialog(
          title: Text(title, style: t.textTheme.titleLarge),
          content: Text(body, style: t.textTheme.bodyLarge),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Keep')),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              style: TextButton.styleFrom(foregroundColor: t.colorScheme.error),
              child: Text(action),
            ),
          ],
        );
      },
    ) ??
    false;

/// Picks songs to put in a playlist.
Future<void> pickSongsSheet(BuildContext context, Playlist playlist) async {
  final library = Pocket.of(context).library;
  final songs = library.sorted(SongSort.title).where((s) => !playlist.songIds.contains(s.id)).toList();
  final picked = <String>{};
  final done = await _sheet<bool>(
    context,
    (sheet) => StatefulBuilder(
      builder: (sheet, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text('Add to ${playlist.name}', style: Theme.of(sheet).textTheme.titleLarge),
        ),
        if (songs.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Text('Every song you have is already here.', style: Theme.of(sheet).textTheme.bodyLarge),
          )
        else ...[
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: songs.length,
              itemBuilder: (_, i) {
                final id = songs[i].id;
                void flip() => set(() => picked.remove(id) || picked.add(id));
                return SongRow(
                  song: songs[i],
                  onTap: flip,
                  trailing: Checkbox(value: picked.contains(id), onChanged: (_) => flip()),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: FilledButton(
              onPressed: picked.isEmpty ? null : () => Navigator.pop(sheet, true),
              child: Text(picked.isEmpty ? 'Choose songs' : 'Add ${countSongs(picked.length)}'),
            ),
          ),
        ],
      ]),
    ),
  );
  if (done == true) library.addToPlaylist(playlist.id, picked);
}

Future<SongSort?> sortSheet(BuildContext context, SongSort now) => _sheet<SongSort>(
      context,
      (sheet) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (sort, icon, label) in const [
          (SongSort.newest, Icons.schedule_rounded, 'Newest first'),
          (SongSort.title, Icons.sort_by_alpha_rounded, 'By title'),
          (SongSort.artist, Icons.person_rounded, 'By artist'),
        ])
          _Option(icon, label, () => Navigator.pop(sheet, sort), selected: sort == now),
        const SizedBox(height: 8),
      ]),
    );

Future<void> sleepSheet(BuildContext context) async {
  final player = Pocket.of(context).player;
  final minutes = await _sheet<int>(
    context,
    (sheet) => Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Stop playing after', style: Theme.of(sheet).textTheme.titleLarge),
        ),
      ),
      for (final m in const [15, 30, 45, 60])
        _Option(Icons.bedtime_outlined, m == 60 ? '1 hour' : '$m minutes', () => Navigator.pop(sheet, m)),
      if (player.sleepAt != null) _Option(Icons.timer_off_outlined, 'Turn off timer', () => Navigator.pop(sheet, 0)),
      const SizedBox(height: 8),
    ]),
  );
  if (minutes != null) player.sleepIn(minutes == 0 ? null : Duration(minutes: minutes));
}

Future<void> queueSheet(BuildContext context) {
  final player = Pocket.of(context).player;
  return _sheet<void>(
    context,
    (sheet) => ListenableBuilder(
      listenable: player,
      builder: (sheet, _) {
        final next = player.upNext;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Up next', style: Theme.of(sheet).textTheme.titleLarge),
          ),
          if (next.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              child: Text('Nothing after this song.', style: Theme.of(sheet).textTheme.bodyLarge),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: next.length,
                itemBuilder: (_, i) => SongRow(
                  song: next[i].song,
                  onTap: () => player.jumpTo(next[i].index),
                  trailing: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(clock(Duration(seconds: next[i].song.seconds)), style: Theme.of(sheet).textTheme.bodySmall),
                  ),
                ),
              ),
            ),
        ]);
      },
    ),
  );
}
