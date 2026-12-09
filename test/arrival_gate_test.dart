import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/loading/arrival_gate.dart';
import 'package:quantlay/theme.dart';

void main() {
  testWidgets('reduced motion handles arrival and later size changes', (
    t,
  ) async {
    var ready = false;
    var height = 120.0;
    late StateSetter update;
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Align(
                alignment: Alignment.topCenter,
                child: QArrivalGate(
                  key: const ValueKey('arrival'),
                  identity: 'game',
                  ready: ready,
                  placeholder: const SizedBox(
                    height: 200,
                    child: Text('Loading'),
                  ),
                  child: SizedBox(
                    height: height,
                    child: const Text('Saved result'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('Loading'), findsOneWidget);
    update(() => ready = true);
    await t.pumpAndSettle();
    expect(find.text('Saved result'), findsOneWidget);
    expect(find.text('Loading'), findsNothing);
    expect(t.getSize(find.byKey(const ValueKey('arrival'))).height, 120);
    update(() => height = 260);
    await t.pump();
    await t.pump();
    expect(t.getSize(find.byKey(const ValueKey('arrival'))).height, 260);
    expect(t.takeException(), isNull);
  });

  testWidgets('the placeholder leaves as the block arrives: never laid over '
      'it while it fades in (owner 2026-10-18: "detach it not overlay")', (
    t,
  ) async {
    var ready = false;
    late StateSetter update;
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Align(
                alignment: Alignment.topCenter,
                child: QArrivalGate(
                  identity: 'week',
                  ready: ready,
                  placeholder: const SizedBox(
                    height: 200,
                    child: Text('Loading'),
                  ),
                  child: const SizedBox(height: 120, child: Text('The week')),
                ),
              );
            },
          ),
        ),
      ),
    );
    update(() => ready = true);
    // Frame by frame until the block shows: the placeholder is gone on the
    // very frame it does, the block still fading in alone.
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 16));
      final shown = find.text('The week').hitTestable().evaluate().isNotEmpty;
      if (shown) break;
    }
    expect(find.text('Loading'), findsNothing);
    final fading = t.widget<FadeTransition>(
      find.ancestor(of: find.text('The week'), matching: find.byType(FadeTransition)).first,
    );
    expect(fading.opacity.value, lessThan(1));
    await t.pumpAndSettle();
    expect(find.text('Loading'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('resizing, the slot clips only its top and foot: a block that '
      'runs past its column\'s sides keeps them (owner 2026-10-18: "side is '
      'still blinking")', (t) async {
    var height = 120.0;
    late StateSetter update;
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: QArrivalGate(
                  identity: 'week',
                  ready: true,
                  placeholder: const SizedBox(width: double.infinity, height: 200),
                  child: SizedBox(width: double.infinity, height: height),
                ),
              );
            },
          ),
        ),
      ),
    );
    update(() => height = 300);
    await t.pump(const Duration(milliseconds: 60));
    final sized = t.widget<AnimatedSize>(find.byType(AnimatedSize));
    expect(sized.clipBehavior, Clip.none);
    final clip = t.widget<ClipRect>(
      find.ancestor(of: find.byType(AnimatedSize), matching: find.byType(ClipRect)).first,
    );
    final box = t.getSize(find.byType(AnimatedSize));
    final rect = clip.clipper!.getClip(box);
    expect(rect.left, lessThan(0));
    expect(rect.right, greaterThan(box.width));
    expect(rect.top, 0);
    expect(rect.bottom, box.height);
    await t.pumpAndSettle();
  });
}
