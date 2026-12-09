import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/widgets/scroll_field.dart';

void main() {
  for (final (platform, expected) in [
    (TargetPlatform.iOS, isA<BouncingScrollPhysics>()),
    (TargetPlatform.android, isA<ClampingScrollPhysics>()),
  ]) {
    testWidgets('scrolling keeps the platform\'s physics on $platform', (
      tester,
    ) async {
      late ScrollPhysics physics;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(platform),
          scrollBehavior: const QuantlayScrollBehavior(),
          theme: ThemeData(platform: platform),
          home: Builder(
            builder: (context) {
              physics = ScrollConfiguration.of(context)
                  .getScrollPhysics(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(physics, expected);
    });
  }
}
