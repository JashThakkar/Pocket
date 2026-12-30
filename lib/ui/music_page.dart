import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'playlist_page.dart';
import 'scope.dart';
import 'sheets.dart';
import 'widgets.dart';

class MusicPage extends StatefulWidget {
  const MusicPage({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  bool lists = false;
  bool searching = false;
  final query = TextEditingController();

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void closeSearch() => setState(() {
        searching = false;
        query.clear();
      });

  @override
  Widget build(BuildContext context) {
    final pocket = Pocket.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([pocket.library, pocket.player, query]),
      builder: (context, _) => CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverSafeArea(bottom: false, sliver: SliverToBoxAdapter(child: _header(context))),
          ...lists ? _playlists(context) : _songs(context),
          SliverToBoxAdapter(child: SizedBox(height: bottomSpace(context))),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final t = Theme.of(context);
    if (searching) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: query,
              autofocus: true,
              style: t.textTheme.bodyLarge,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(hintText: 'Title or artist'),
            ),
          ),
          IconButton(tooltip: 'Close search', onPressed: closeSearch, icon: const Icon(Icons.close_rounded)),
        ]),
      );
    }
    Widget tab(String label, bool on) => Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => lists = label == 'Playlists'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Text(label,
                  style: t.textTheme.displaySmall!
                      .copyWith(fontSize: 32, color: on ? t.colorScheme.onSurface : t.colorScheme.outline)),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 20, 8, 12),
      child: Row(children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(children: [tab('Songs', !lists), const SizedBox(width: 10), tab('Playlists', lists)]),
          ),
        ),
        if (!lists)
          IconButton(
            tooltip: 'Search songs',
            onPressed: () => setState(() => searching = true),
            icon: const Icon(Icons.search_rounded, size: 28),
          )
        else
          IconButton(
            tooltip: 'New playlist',
            onPressed: () => _newPlaylist(context),
            icon: const Icon(Icons.add_rounded, size: 30),
          ),
      ]),
    );
  }

  Future<void> _newPlaylist(BuildContext context) async {
    final library = Pocket.of(context).library;
    final name = await nameSheet(context, title: 'New playlist', action: 'Create playlist');
    if (name == null || !context.mounted) return;
    _open(context, library.createPlaylist(name));
  }

  void _open(BuildContext context, Playlist p) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlaylistPage(id: p.id)));

  List<Widget> _songs(BuildContext context) {
    final Pocket(:library, :player) = Pocket.of(context);
    final t = Theme.of(context);
    if (library.length == 0) {
      return [
        SliverToBoxAdapter(
          child: EmptyNote(
            title: 'Nothing in your pocket yet',
            body: 'Paste a YouTube link and the song is saved here, ready to play without internet.',
            action: 'Add a song',
            onAction: widget.onAdd,
          ),
        ),
      ];
    }
    final sort = SongSort.values.asNameMap()[library.setting<String>('sort')] ?? SongSort.newest;
    final all = library.sorted(sort);
    final songs = searching ? all.where((s) => s.matches(query.text)).toList() : all;
    return [
      if (songs.isEmpty)
        const SliverToBoxAdapter(child: EmptyNote(title: 'No match', body: 'Check the spelling or try the artist’s name.')),
      if (!searching)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
            child: Row(children: [
              FilledButton.icon(
                onPressed: () => player.playSongs(all, shuffle: true),
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Shuffle all'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  final next = await sortSheet(context, sort);
                  if (next != null) await library.set('sort', next.name);
                },
                icon: const Icon(Icons.swap_vert_rounded),
                label: Text(switch (sort) { SongSort.newest => 'Newest', SongSort.title => 'Title', SongSort.artist => 'Artist' }),
                style: TextButton.styleFrom(foregroundColor: t.colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
      SliverList.builder(
        itemCount: songs.length,
        itemBuilder: (context, i) => SongRow(
          key: ValueKey(songs[i].id),
          song: songs[i],
          current: player.current?.id == songs[i].id,
          onTap: () {
            FocusScope.of(context).unfocus();
            player.playSongs(songs, start: i, shuffle: false);
          },
          onMore: () => songSheet(context, songs[i]),
        ),
      ),
    ];
  }

  List<Widget> _playlists(BuildContext context) {
    final library = Pocket.of(context).library;
    if (library.playlists.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: EmptyNote(
            title: 'No playlists yet',
            body: 'Make one for the gym, the car or falling asleep.',
            action: 'Create a playlist',
            onAction: () => _newPlaylist(context),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        sliver: SliverGrid.builder(
          gridDelegate:
              const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 240, mainAxisExtent: 196, mainAxisSpacing: 16, crossAxisSpacing: 16),
          itemCount: library.playlists.length,
          itemBuilder: (context, i) {
            final p = library.playlists[i];
            return PlaylistPocket(playlist: p, songs: library.songsIn(p), onTap: () => _open(context, p));
          },
        ),
      ),
    ];
  }
}

/// A playlist drawn as a small pocket with its first covers sticking out.
class PlaylistPocket extends StatelessWidget {
  const PlaylistPocket({super.key, required this.playlist, required this.songs, required this.onTap});

  final Playlist playlist;
  final List<Song> songs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shown = songs.take(3).toList();
    return Semantics(
      button: true,
      label: '${playlist.name}, ${countSongs(songs.length)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.maxWidth * .56;
          return Stack(clipBehavior: Clip.none, children: [
            for (final (i, song) in shown.indexed.toList().reversed)
              Positioned(
                left: switch (shown.length) { 1 => .22, 2 => .1 + i * .26, _ => .05 + i * .17 } * box.maxWidth,
                top: 6.0 + i * 12,
                child: Transform.rotate(angle: shown.length == 1 ? -.04 : (i - 1) * .09, child: Cover(song, size: size, radius: 6)),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 112,
              child: CustomPaint(
                painter: _PatchPainter(
                    t.colorScheme.surfaceContainerHigh, t.colorScheme.onSurfaceVariant.withValues(alpha: .45)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 26, 16, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(playlist.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.titleMedium!.copyWith(height: 1.15)),
                    ),
                    Text(countSongs(songs.length), style: t.textTheme.bodySmall),
                  ]),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

class _PatchPainter extends CustomPainter {
  _PatchPainter(this.fill, this.thread);
  final Color fill;
  final Color thread;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndCorners(Offset.zero & size,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
          bottomLeft: const Radius.circular(26),
          bottomRight: const Radius.circular(26)),
      Paint()..color = fill,
    );
    paintStitches(canvas, Path()..moveTo(12, 12)..lineTo(size.width - 12, 12), base: thread, lit: thread);
  }

  @override
  bool shouldRepaint(_PatchPainter old) => old.fill != fill || old.thread != thread;
}
