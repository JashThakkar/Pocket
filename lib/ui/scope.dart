import 'package:flutter/widgets.dart';

import '../data/adder.dart';
import '../data/library.dart';
import '../player/player.dart';

/// Hands the library, player and add queue to every screen.
class Pocket extends InheritedWidget {
  const Pocket({super.key, required this.library, required this.player, required this.adder, required super.child});

  final Library library;
  final PocketPlayer player;
  final Adder adder;

  static Pocket of(BuildContext context) => context.getInheritedWidgetOfExactType<Pocket>()!;

  @override
  bool updateShouldNotify(Pocket old) => false;
}

const navHeight = 64.0;
const lipHeight = 74.0;

/// Space a list needs at the end so its last row clears the pocket.
double bottomSpace(BuildContext context) =>
    navHeight + lipHeight + 64 + MediaQuery.viewPaddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom;
