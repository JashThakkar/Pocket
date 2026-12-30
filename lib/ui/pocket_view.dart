import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:flutter/physics.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../player/player.dart';
import 'scope.dart';
import 'sheets.dart';
import 'widgets.dart';

final _pull = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: .86);
final _lift = SpringDescription.withDampingRatio(mass: 1, stiffness: 260, ratio: .6);

/// The player. The cover sits in a pocket at the bottom of the app; pulling it
/// up opens the full screen. [open] runs from 0 (in the pocket) to 1.
class PocketView extends StatefulWidget {
  const PocketView({super.key, required this.open});
  final AnimationController open;

  static void move(BuildContext context, AnimationController open, double to, [double velocity = 0]) {
    if (MediaQuery.disableAnimationsOf(context)) {
      open.value = to;
    } else {
      open.animateWith(SpringSimulation(_pull, open.value, to, velocity, snapToEnd: true));
    }
  }

  @override
  State<PocketView> createState() => _PocketViewState();
}

class _PocketViewState extends State<PocketView> with SingleTickerProviderStateMixin {
  late final risen = AnimationController.unbounded(vsync: this);
  late final PocketPlayer player = Pocket.of(context).player;
  bool? wasPlaying;
  double travel = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (wasPlaying == null) {
      player.addListener(_react);
      _react();
    }
  }

  @override
  void dispose() {
    player.removeListener(_react);
    risen.dispose();
    super.dispose();
  }

  void _react() {
    if (player.playing == wasPlaying) return;
    wasPlaying = player.playing;
    final to = player.playing ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      risen.value = to;
    } else {
      risen.animateWith(SpringSimulation(_lift, risen.value, to, 0, snapToEnd: true));
    }
  }

  void _dragEnd(DragEndDetails d) {
    final v = -(d.primaryVelocity ?? 0) / travel;
    final up = v.abs() > .6 ? v > 0 : widget.open.value > .5;
    PocketView.move(context, widget.open, up ? 1 : 0, v);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final song = player.current;
          if (song == null) return const SizedBox();
          return LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: Listenable.merge([widget.open, risen]),
              builder: (context, _) => _layout(context, box.biggest, song),
            ),
          );
        },
      );

  Widget _layout(BuildContext context, Size screen, Song song) {
    final t = Theme.of(context);
    final safe = MediaQuery.viewPaddingOf(context);
    final open = widget.open.value.clamp(0.0, 1.0);
    double mix(double a, double b) => lerpDouble(a, b, open)!;

    final bigCover = min(min(screen.width - 72, 420.0), screen.height * .4);
    final bigTop = safe.top + 64 + max(0.0, (screen.height - 780) * .12);
    final cover = mix(76, bigCover);
    final miniLip = screen.height - safe.bottom - navHeight - lipHeight;
    final lip = mix(miniLip, bigTop + bigCover * .9);
    final left = mix(20, (screen.width - bigCover) / 2);
    // Playing music lifts the cover out of the pocket a little.
    final top = mix(miniLip - 22, bigTop + 14) - risen.value * mix(14, 14);
    travel = max(1, miniLip - (bigTop + bigCover * .9));

    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onVerticalDragUpdate: (d) => widget.open.value = (widget.open.value - d.primaryDelta! / travel).clamp(0, 1),
      onVerticalDragEnd: _dragEnd,
      child: Stack(children: [
        if (open > 0)
          Positioned.fill(child: ColoredBox(color: t.colorScheme.surface.withValues(alpha: min(1, open * 1.6)))),
        if (open > .5)
          Positioned(
            top: safe.top + 4,
            left: 8,
            right: 8,
            child: Opacity(
              opacity: (open - .5) * 2,
              child: Row(children: [
                IconButton(
                  tooltip: 'Close player',
                  onPressed: () => PocketView.move(context, widget.open, 0),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Song options',
                  onPressed: () => songSheet(context, song),
                  icon: const Icon(Icons.more_vert_rounded),
                ),
              ]),
            ),
          ),
        Positioned(
          left: left,
          top: top,
          child: GestureDetector(
            onTap: open < .5 ? () => PocketView.move(context, widget.open, 1) : null,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 200) return;
              HapticFeedback.selectionClick();
              v < 0 ? player.skipToNext() : player.skipToPrevious();
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(mix(8, 14)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: mix(10, 34), offset: Offset(0, mix(2, 12)))],
              ),
              // Always decoded at full size, so it never blurs while growing.
              child: SizedBox.square(
                dimension: cover,
                child: FittedBox(child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: Cover(song, key: ValueKey(song.id), size: bigCover, radius: mix(8 * bigCover / 76, 14)),
                )),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: lip,
          bottom: mix(safe.bottom + navHeight, 0),
          child: StreamBuilder(
            stream: player.positions,
            builder: (context, _) {
              final length = player.length.inMilliseconds;
              final done = length == 0 ? 0.0 : (player.position.inMilliseconds / length).clamp(0.0, 1.0);
              return CustomPaint(
                painter: LipPainter(
                  fill: t.colorScheme.surfaceContainer,
                  thread: t.colorScheme.onSurfaceVariant.withValues(alpha: .38),
                  lit: Color.lerp(t.colorScheme.secondary, t.colorScheme.onSurfaceVariant.withValues(alpha: .38), open)!,
                  done: done,
                  center: left + cover / 2,
                  width: cover * mix(1.35, 1.12),
                  depth: mix(7, 16),
                ),
                child: child(context, song, open),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget child(BuildContext context, Song song, double open) => Material(
        type: MaterialType.transparency,
        child: Stack(children: [
          if (open < .4)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: lipHeight,
              child: Opacity(opacity: 1 - open / .4, child: _Mini(song: song, player: player, onOpen: () => PocketView.move(context, widget.open, 1))),
            ),
          if (open > .3)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: open < .9,
                child: Opacity(opacity: ((open - .3) / .7).clamp(0, 1), child: _Full(song: song, player: player)),
              ),
            ),
        ]),
      );
}

/// The front of the pocket: a hem with a thumb cut where the cover sits.
class LipPainter extends CustomPainter {
  LipPainter({
    required this.fill,
    required this.thread,
    required this.lit,
    required this.done,
    required this.center,
    required this.width,
    required this.depth,
  });

  final Color fill, thread, lit;
  final double done, center, width, depth;

  Path _hem(double w, double inset, double side) {
    final a = center - width / 2, b = center + width / 2, soft = width * .22;
    final path = Path();
    if (a > side) {
      path
        ..moveTo(side, inset)
        ..lineTo(a, inset);
    } else {
      path.moveTo(a, inset);
    }
    return path
      ..cubicTo(a + soft, inset, a + soft, inset + depth, center, inset + depth)
      ..cubicTo(b - soft, inset + depth, b - soft, inset, b, inset)
      ..lineTo(w - side, inset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, -40, size.width, size.height + 40));
    final front = _hem(size.width, 0, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(front.shift(const Offset(0, -3)), Paint()
      ..color = Colors.black.withValues(alpha: .28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawPath(front, Paint()..color = fill);
    paintStitches(canvas, _hem(size.width, 9, 14), base: thread, lit: lit, done: done);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LipPainter old) =>
      old.fill != fill || old.lit != lit || old.done != done || old.center != center || old.width != width || old.depth != depth;
}

class _Mini extends StatelessWidget {
  const _Mini({required this.song, required this.player, required this.onOpen});
  final Song song;
  final PocketPlayer player;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Semantics(
        label: 'Open player',
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 8, 0),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleMedium!.copyWith(height: 1.15)),
                  if (song.artist.isNotEmpty)
                    Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall),
                ]),
              ),
              _PlayButton(player: player, size: 34),
              IconButton(tooltip: 'Next song', onPressed: player.skipToNext, icon: const Icon(Icons.skip_next_rounded, size: 30)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.player, required this.size, this.filled = false});
  final PocketPlayer player;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: player.playing ? 'Pause' : 'Play',
      style: filled
          ? IconButton.styleFrom(
              backgroundColor: c.secondary,
              foregroundColor: c.onSecondary,
              fixedSize: const Size.square(80),
              // Round while playing, squarer when stopped.
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(player.playing ? 40 : 26)),
            )
          : null,
      onPressed: () {
        HapticFeedback.lightImpact();
        player.playing ? player.pause() : player.play();
      },
      icon: Icon(player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: size),
    );
  }
}

class _Full extends StatelessWidget {
  const _Full({required this.song, required this.player});
  final Song song;
  final PocketPlayer player;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    Widget toggle(IconData icon, String tip, bool on, VoidCallback tap) =>
        IconButton(tooltip: tip, onPressed: tap, icon: Icon(icon, color: on ? c.primary : c.onSurfaceVariant));
    Widget extra(IconData icon, String label, VoidCallback tap, {bool on = false}) => Expanded(
          child: TextButton(
            onPressed: tap,
            style: TextButton.styleFrom(foregroundColor: on ? c.primary : c.onSurfaceVariant),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, style: t.textTheme.bodySmall!.copyWith(color: on ? c.primary : c.onSurfaceVariant)),
            ]),
          ),
        );
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: EdgeInsets.fromLTRB(28, 40, 28, 12 + MediaQuery.viewPaddingOf(context).bottom),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(song.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  _SeekBar(key: ValueKey(song.id), player: player),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    toggle(Icons.shuffle_rounded, player.shuffling ? 'Turn shuffle off' : 'Turn shuffle on', player.shuffling, player.toggleShuffle),
                    IconButton(tooltip: 'Previous song', onPressed: player.skipToPrevious, icon: const Icon(Icons.skip_previous_rounded, size: 40)),
                    _PlayButton(player: player, size: 44, filled: true),
                    IconButton(tooltip: 'Next song', onPressed: player.skipToNext, icon: const Icon(Icons.skip_next_rounded, size: 40)),
                    toggle(
                      player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                      switch (player.loop) {
                        LoopMode.off => 'Repeat all songs',
                        LoopMode.all => 'Repeat this song',
                        LoopMode.one => 'Turn repeat off',
                      },
                      player.loop != LoopMode.off,
                      player.cycleLoop,
                    ),
                  ]),
                  const SizedBox(height: 18),
                  Row(children: [
                    extra(Icons.queue_music_rounded, 'Up next', () => queueSheet(context)),
                    extra(Icons.playlist_add_rounded, 'Playlist', () => playlistSheet(context, [song.id])),
                    extra(
                      Icons.bedtime_outlined,
                      player.sleepAt == null ? 'Timer' : 'Until ${TimeOfDay.fromDateTime(player.sleepAt!).format(context)}',
                      () => sleepSheet(context),
                      on: player.sleepAt != null,
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({super.key, required this.player});
  final PocketPlayer player;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? held;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final length = widget.player.length;
    final max = length.inMilliseconds.toDouble();
    final at = held ?? widget.player.position.inMilliseconds.toDouble().clamp(0, max);
    String spoken(double ms) => clock(Duration(milliseconds: ms.round()));
    return Column(children: [
      SliderTheme(
        data: SliderThemeData(
          trackHeight: 5,
          overlayShape: SliderComponentShape.noOverlay,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: held == null ? 7 : 11),
          activeTrackColor: t.colorScheme.secondary,
          inactiveTrackColor: t.colorScheme.surfaceContainerHighest,
          thumbColor: t.colorScheme.secondary,
        ),
        child: SizedBox(
          height: 48,
          child: Slider(
            max: max == 0 ? 1 : max,
            value: max == 0 ? 0 : at,
            semanticFormatterCallback: spoken,
            onChanged: max == 0 ? null : (v) => setState(() => held = v),
            onChangeEnd: (v) async {
              await widget.player.seek(Duration(milliseconds: v.round()));
              if (mounted) setState(() => held = null);
            },
          ),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final d in [Duration(milliseconds: at.round()), length])
          Text(clock(d), style: t.textTheme.bodySmall!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    ]);
  }
}
