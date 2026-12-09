import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/navigation/section_router.dart';
import 'package:quantlay/widgets/destination_reader.dart';

class _Research extends StatefulWidget {
  const _Research();
  @override
  State<_Research> createState() => _ResearchState();
}

class _ResearchState extends State<_Research> {
  int count = 0;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    controller: scroll,
    children: [
      TextButton(
        onPressed: () => setState(() => count++),
        child: Text('Filter $count'),
      ),
      for (var i = 0; i < 40; i++)
        SizedBox(height: 60, child: Text('Research row $i')),
    ],
  );
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'navigation stays mounted and research survives section changes, reduced=$reduced',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final navigation = SectionNavigation()..show(1, game: 'saved-game');
        final reader = GlobalKey<QuantlayDestinationReaderState>();
        final router = SectionRouter(
          navigation: navigation,
          builder: (context) => AnimatedBuilder(
            animation: navigation,
            builder: (context, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: Scaffold(
                body: Column(
                  children: [
                    const SizedBox(
                      key: ValueKey('persistent-nav'),
                      height: 70,
                      child: Text('Quantlay navigation'),
                    ),
                    Expanded(
                      child: QuantlayDestinationReader(
                        key: reader,
                        initialDestination: 1,
                        destination: navigation.selected,
                        onHome: () => navigation.show(0),
                        builders: {
                          0: (_) => const Text('The week'),
                          1: (_) => const _Research(),
                          2: (_) => const Text('What if workspace'),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(
          MaterialApp.router(
            routerDelegate: router,
            routeInformationParser: const SectionRouteParser(),
          ),
        );
        navigation.show(1, game: 'saved-game');
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Quantlay navigation'), findsOneWidget);
        final nav = tester.element(
          find.byKey(const ValueKey('persistent-nav')),
        );
        final navBounds = tester.getRect(
          find.byKey(const ValueKey('persistent-nav')),
        );
        await tester.tap(find.text('Filter 0'));
        await tester.pump();
        final research = tester.state<_ResearchState>(find.byType(_Research));
        research.scroll.jumpTo(420);
        await tester.pump();
        navigation.show(2);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 48));
        expect(
          tester.element(find.byKey(const ValueKey('persistent-nav'))),
          same(nav),
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('persistent-nav'))),
          navBounds,
        );
        await tester.pumpAndSettle();
        expect(find.text('What if workspace'), findsOneWidget);
        await router.setNewRoutePath(Uri.parse('/games?game=saved-game'));
        await tester.pumpAndSettle();
        final returned = tester.state<_ResearchState>(find.byType(_Research));
        expect(returned, same(research));
        expect(returned.count, 1);
        expect(returned.scroll.offset, 420);
        expect(
          router.currentConfiguration.toString(),
          '/games?game=saved-game',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        navigation.dispose();
        semantics.dispose();
      },
    );
  }
}
