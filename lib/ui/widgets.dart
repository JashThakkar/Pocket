import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'scope.dart';
import 'tone.dart';

/// A song's cover, cropped square. Songs without one get a drawn record.
class Cover extends StatelessWidget {
  const Cover(this.song, {super.key, required this.size, this.radius = 8});

  final Song? song;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final song = this.song;
    final drawn = CustomPaint(size: Size.square(size), painter: _Record(song?.id.hashCode ?? 0));
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: song?.cover == null
            ? drawn
            : Image.file(
                File(Pocket.of(context).library.path(song!.cover!)),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                // Covers are wide, so height sets how sharp the square crop is.
                cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                errorBuilder: (_, _, _) => drawn,
              ),
      ),
    );
  }
}

class _Record extends CustomPainter {
  _Record(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF3A3A40));
    final c = Offset(size.width * .72, size.height * .68);
    for (final (r, color) in [
      (.62, const Color(0xFF0C0C0E)),
      (.46, const Color(0xFF1C1C20)),
      (.3, const Color(0xFF0C0C0E)),
      (.17, blue),
      (.035, const Color(0xFF0C0C0E)),
    ]) {
      canvas.drawCircle(c, size.width * r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Record old) => old.seed != seed;
}

class SongRow extends StatelessWidget {
  const SongRow({super.key, required this.song, required this.onTap, this.onMore, this.trailing, this.current = false});

  final Song song;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final Widget? trailing;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onMore,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(children: [
          Cover(song, size: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                semanticsLabel: current ? '${song.title}, current song' : null,
                style: t.textTheme.titleMedium!.copyWith(color: current ? t.colorScheme.secondary : null),
              ),
              const SizedBox(height: 2),
              Text(
                song.artist.isEmpty ? clock(Duration(seconds: song.seconds)) : song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.bodyMedium,
              ),
            ]),
          ),
          trailing ??
              IconButton(
                tooltip: 'Options for ${song.title}',
                onPressed: onMore,
                icon: Icon(Icons.more_vert_rounded, color: t.colorScheme.onSurfaceVariant),
              ),
        ]),
      ),
    );
  }
}

/// What an empty screen says, with the one thing to do next.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.title, required this.body, this.action, this.onAction});

  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.headlineSmall),
        const SizedBox(height: 8),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340), child: Text(body, style: t.bodyLarge)),
        if (action != null) ...[
          const SizedBox(height: 24),
          FilledButton(onPressed: onAction, child: Text(action!)),
        ],
      ]),
    );
  }
}

/// Dashes that follow [path]. The first [done] of them are lit.
void paintStitches(Canvas canvas, Path path, {required Color base, required Color lit, double done = 0}) {
  const stitch = 7.0, gap = 5.0;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += stitch + gap) {
      paint.color = at < metric.length * done ? lit : base;
      canvas.drawPath(metric.extractPath(at, min(at + stitch, metric.length)), paint);
    }
  }
}

void say(BuildContext context, String text) {
  final bar = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  bar.showSnackBar(SnackBar(
    content: Text(text),
    duration: const Duration(seconds: 3),
    margin: EdgeInsets.fromLTRB(16, 0, 16, navHeight + lipHeight + 48 + MediaQuery.viewInsetsOf(context).bottom),
  ));
}
