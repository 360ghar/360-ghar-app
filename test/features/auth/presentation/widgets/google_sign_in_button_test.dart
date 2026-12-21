import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/design/app_design_theme.dart';
import 'package:ghar360/features/auth/presentation/widgets/google_sign_in_button.dart';
import '../../../../helpers/provider_test_app.dart';

void main() {
  // The shape that the button Material clips and paints in this frame.
  OutlinedBorder outline(WidgetTester tester) {
    final shape = tester.widget<PhysicalShape>(
      find.descendant(of: find.byType(OutlinedButton), matching: find.byType(PhysicalShape)),
    );
    return (shape.clipper as ShapeBorderClipper).shape as OutlinedBorder;
  }

  testWidgets('the sign-in outline keeps its own shape class while the theme changes', (
    tester,
  ) async {
    await tester.pumpProviderApp(
      GoogleSignInButton(onPressed: () {}),
      theme: AppDesignTheme.light(),
    );
    final light = outline(tester);
    expect(light.runtimeType, isNot(RoundedRectangleBorder));

    await tester.pumpProviderApp(
      GoogleSignInButton(onPressed: () {}),
      theme: AppDesignTheme.dark(),
    );
    // Record the outline of each frame until the change ends.
    final frames = <OutlinedBorder>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      frames.add(outline(tester));
    }
    await tester.pumpAndSettle();
    final dark = outline(tester);

    // Some frames have an outline colour between the two themes: the outline animates.
    expect(dark.side.color, isNot(light.side.color));
    final between = frames.where(
      (frame) => frame.side.color != light.side.color && frame.side.color != dark.side.color,
    );
    expect(between, isNotEmpty);
    // The single inset stroke paints in every frame, not only at the ends.
    expect(frames.map((frame) => frame.runtimeType).toSet(), {light.runtimeType});
    expect(dark.runtimeType, light.runtimeType);
  });
}
