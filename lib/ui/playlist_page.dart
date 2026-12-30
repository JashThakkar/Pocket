import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'scope.dart';
import 'sheets.dart';
import 'widgets.dart';

class PlaylistPage extends StatelessWidget {
  const PlaylistPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final Pocket(:library, :player) = Pocket.of(context);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: Listenable.merge([library, player]),
          builder: (context, _) {
            final playlist = library.playlist(id);
            if (playlist == null) return const SizedBox();
            final t = Theme.of(context);
            final songs = library.songsIn(playlist);
            final total = songs.fold(Duration.zero, (sum, s) => sum + Duration(seconds: s.seconds));
            return CustomScrollView(slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                      child: Row(children: [
                        IconButton(
                            tooltip: 'Back', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Add songs',
                          onPressed: () => pickSongsSheet(context, playlist),
                          icon: const Icon(Icons.add_rounded, size: 28),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Playlist options',
                          icon: const Icon(Icons.more_vert_rounded),
                          color: t.colorScheme.surfaceContainerHigh,
                          onSelected: (choice) => _choose(context, choice, playlist),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
                          ],
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(playlist.name, style: t.textTheme.displaySmall),
                    ),
                    if (songs.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                        child: Text('${countSongs(songs.length)}, ${clock(total)}', style: t.textTheme.bodyMedium),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                        child: Row(children: [
                          FilledButton.icon(
                            onPressed: () => player.playSongs(songs, shuffle: false),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play'),
                          ),
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            onPressed: () => player.playSongs(songs, shuffle: true),
                            style: FilledButton.styleFrom(
                              backgroundColor: t.colorScheme.surfaceContainerHigh,
                              foregroundColor: t.colorScheme.onSurface,
                            ),
                            icon: const Icon(Icons.shuffle_rounded),
                            label: const Text('Shuffle'),
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ),
              ),
              if (songs.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyNote(
                    title: 'Empty for now',
                    body: 'Choose songs you’ve already saved.',
                    action: 'Add songs',
                    onAction: () => pickSongsSheet(context, playlist),
                  ),
                ),
              SliverReorderableList(
                itemCount: songs.length,
                onReorderItem: (from, to) => library.moveInPlaylist(id, from, to),
                proxyDecorator: (child, _, _) => Material(color: t.colorScheme.surfaceContainerHigh, elevation: 6, child: child),
                itemBuilder: (context, i) => Material(
                  key: ValueKey(songs[i].id),
                  type: MaterialType.transparency,
                  child: SongRow(
                    song: songs[i],
                    current: player.current?.id == songs[i].id,
                    onTap: () => player.playSongs(songs, start: i, shuffle: false),
                    onMore: () => songSheet(context, songs[i], inside: playlist),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Options for ${songs[i].title}',
                        onPressed: () => songSheet(context, songs[i], inside: playlist),
                        icon: Icon(Icons.more_vert_rounded, color: t.colorScheme.onSurfaceVariant),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: SizedBox.square(
                          dimension: 48,
                          child: Icon(Icons.drag_handle_rounded, semanticLabel: 'Drag to reorder', color: t.colorScheme.outline),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: bottomSpace(context))),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _choose(BuildContext context, String choice, Playlist playlist) async {
    final library = Pocket.of(context).library;
    if (choice == 'rename') {
      final name = await nameSheet(context, title: 'Rename playlist', action: 'Save name', start: playlist.name);
      if (name != null) library.renamePlaylist(id, name);
      return;
    }
    final sure = await confirm(context,
        title: 'Delete ${playlist.name}?', body: 'The songs stay on your phone.', action: 'Delete playlist');
    if (!sure || !context.mounted) return;
    Navigator.pop(context);
    library.deletePlaylist(id);
  }
}
