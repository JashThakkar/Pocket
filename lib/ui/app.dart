import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/adder.dart';
import '../data/library.dart';
import '../player/player.dart';
import 'add_page.dart';
import 'music_page.dart';
import 'pocket_view.dart';
import 'scope.dart';
import 'sheets.dart';
import 'tone.dart';
import 'widgets.dart';

class PocketApp extends StatelessWidget {
  const PocketApp({super.key, required this.library, required this.player, required this.adder});

  final Library library;
  final PocketPlayer player;
  final Adder adder;

  @override
  Widget build(BuildContext context) => Pocket(
        library: library,
        player: player,
        adder: adder,
        child: MaterialApp(
          title: 'Pocket',
          debugShowCheckedModeBanner: false,
          theme: pocketTheme(),
          home: const Shell(),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  static const share = MethodChannel('pocket/share');
  late final open = AnimationController(vsync: this);
  final music = GlobalKey<NavigatorState>();
  late final adder = Pocket.of(context).adder;
  int page = 0;
  bool awake = false;

  @override
  void initState() {
    super.initState();
    share.setMethodCallHandler((call) async => _shared(call.arguments as String?));
    unawaited(share.invokeMethod<String>('initial').then(_shared).catchError((_) {}));
    adder.addListener(_keepAwake);
    _keepAwake();
  }

  @override
  void dispose() {
    adder.removeListener(_keepAwake);
    open.dispose();
    super.dispose();
  }

  /// A link sent with Share from YouTube goes straight to the Add page.
  void _shared(String? text) {
    if (text == null || !mounted) return;
    setState(() => page = 1);
    PocketView.move(context, open, 0);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final problem = (await addLinks(context, text)).problem;
      if (problem != null && mounted) say(context, problem);
    });
  }

  /// The screen stays on while songs are being added, so Android doesn't pause them.
  void _keepAwake() {
    final now = adder.jobs.any((j) => j.active);
    if (now == awake) return;
    awake = now;
    unawaited(share.invokeMethod<void>('awake', now).catchError((_) {}));
  }

  void _back() {
    if (open.value > .1) {
      PocketView.move(context, open, 0);
    } else if (page == 1) {
      setState(() => page = 0);
    } else if (music.currentState?.canPop() ?? false) {
      music.currentState!.pop();
    } else {
      SystemNavigator.pop();
    }
  }

  void _go(int to) {
    if (to == page && to == 0) music.currentState?.popUntil((r) => r.isFirst);
    FocusScope.of(context).unfocus();
    setState(() => page = to);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final safe = MediaQuery.viewPaddingOf(context).bottom;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent, systemNavigationBarContrastEnforced: false),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) => popped ? null : _back(),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            Positioned.fill(
              child: IndexedStack(index: page, children: [
                Navigator(
                  key: music,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => MusicPage(onAdd: () => _go(1))),
                ),
                const AddPage(),
              ]),
            ),
            // Stays put behind the pocket and slides away as the player opens.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: open,
                builder: (_, child) => FractionalTranslation(translation: Offset(0, open.value), child: child),
                child: Material(
                  color: t.colorScheme.surfaceContainer,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: safe),
                    child: SizedBox(
                      height: navHeight,
                      child: Row(children: [
                        _Tab(icon: Icons.music_note_rounded, label: 'Music', on: page == 0, onTap: () => _go(0)),
                        _Tab(icon: Icons.add_link_rounded, label: 'Add', on: page == 1, onTap: () => _go(1)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(child: PocketView(open: open)),
          ]),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = on ? t.colorScheme.primary : t.colorScheme.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(label, style: t.textTheme.labelLarge!.copyWith(fontSize: 16, color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}
