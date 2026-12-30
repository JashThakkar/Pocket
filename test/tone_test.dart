import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket/ui/tone.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  test('text is readable on every background', () {
    const c = pocketColors;
    for (final back in [c.surface, c.surfaceContainer, c.surfaceContainerHigh]) {
      for (final front in [c.onSurface, c.onSurfaceVariant, c.primary, c.secondary, c.error]) {
        expect(contrast(front, back), greaterThanOrEqualTo(4.5), reason: '$front on $back');
      }
    }
    expect(contrast(c.onSecondary, c.secondary), greaterThanOrEqualTo(4.5));
    // Inactive heading, which is large text.
    expect(contrast(c.outline, c.surface), greaterThanOrEqualTo(3));
  });
}
