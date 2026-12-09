import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/account/account_controller.dart';
import 'package:quantlay/features/account/account_provider.dart';
import 'package:quantlay/features/account/account_scope.dart';
import 'package:quantlay/features/account/account_page.dart';
import 'package:quantlay/features/account/sign_in_page.dart';
import 'package:quantlay/features/account/reader_preferences.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/navigation/section_router.dart';
import 'package:quantlay/widgets/equivalent_odds.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'account_flow_test.dart' show ScriptedProvider;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'utility return preserves research, account section and safe local URLs',
    () {
      final n = SectionNavigation()
        ..restore(Uri.parse('/games?game=den-kc&view=research'));
      n.openSignIn();
      expect(n.selected, 7);
      n.openAccount(afterSignIn: true);
      expect(n.selected, 8);
      expect(n.secondaryReturn.toString(), '/games?game=den-kc&view=research');
      n.restore(
        n.uri.replace(
          queryParameters: {...n.uri.queryParameters, 'section': 'profile'},
        ),
      );
      final account = n.uri;
      n.openSignIn();
      n.openAccount(afterSignIn: true);
      expect(n.uri, account);
      n.closeUtility();
      expect(n.uri.toString(), '/games?game=den-kc&view=research');
      for (final external in [
        'https://example.com',
        '//example.com',
        '/missing',
      ]) {
        n.restore(Uri(path: '/account', queryParameters: {'from': external}));
        expect(n.secondaryReturn.path, '/games');
      }
      n.dispose();
    },
  );
  test(
    'reader settings persist independently and report a storage failure',
    () {
      String? stored;
      final prefs = ReaderPreferences(
        stored: '{}',
        write: (_, value) {
          stored = value;
          return true;
        },
      );
      prefs.setEquivalentOdds(true);
      prefs.setReducedMotion(true);
      final reopened = ReaderPreferences(stored: stored);
      expect(reopened.equivalentOdds, true);
      expect(reopened.reducedMotion, true);
      reopened.setEquivalentOdds(false);
      expect(reopened.persistenceError, isNotNull);
      prefs.dispose();
      reopened.dispose();
    },
  );
  testWidgets('preferences change real odds and respect system motion', (
    tester,
  ) async {
    final prefs = ReaderPreferences(stored: '{}', write: (_, _) => true);
    addTearDown(prefs.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: ReaderPreferencesScope(
          controller: prefs,
          child: ReaderMotion(
            preferences: prefs,
            child: const Scaffold(body: EquivalentOdds(chance: .4)),
          ),
        ),
      ),
    );
    expect(find.textContaining('equivalent odds'), findsNothing);
    prefs.setEquivalentOdds(true);
    prefs.setReducedMotion(true);
    await tester.pump();
    expect(find.text('+150 equivalent odds · not a price'), findsOneWidget);
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.byType(EquivalentOdds)),
      ),
      true,
    );
    prefs.setReducedMotion(false);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.pump();
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.byType(EquivalentOdds)),
      ),
      true,
    );
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets(
      'account layout and real preferences fit $width with enlarged text',
      (tester) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final account = AccountController(
          provider: const UnconnectedAccountProvider(),
        )..status = AccountStatus.signedOut;
        final prefs = ReaderPreferences(stored: '{}', write: (_, _) => true);
        final nav = SectionNavigation()..restore(Uri.parse('/account'));
        final explorer = ExplorerController(
          repository: testExplorerRepository(),
        );
        addTearDown(account.dispose);
        addTearDown(prefs.dispose);
        addTearDown(nav.dispose);
        addTearDown(explorer.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: width == 390 ? QuantlayTheme.light : QuantlayTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 390 ? 1.3 : 1)),
              child: QuantlayAccountScope(
                controller: account,
                child: ReaderPreferencesScope(controller: prefs, child: child!),
              ),
            ),
            home: AccountPage(navigation: nav, explorer: explorer),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Your account'), findsWidgets);
        expect(find.text('NOT ISSUED'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Show equivalent odds'));
        final odds = find
            .ancestor(
              of: find.bySemanticsLabel('Show equivalent odds'),
              matching: find.byType(Semantics),
            )
            .first;
        final switches = find.byType(Switch);
        await tester.tap(switches.first);
        await tester.pumpAndSettle();
        expect(prefs.equivalentOdds, true);
        await tester.ensureVisible(find.text('Bars'));
        await tester.tap(find.text('Bars'));
        await tester.pumpAndSettle();
        expect(explorer.repository.mechanicalView.value, 'bars');
        expect(tester.takeException(), isNull);
        expect(odds, findsOneWidget);
      },
    );
  }
  testWidgets(
    'sign-in page does not invent GitHub or send mail without a provider',
    (tester) async {
      final account = AccountController(
        provider: const UnconnectedAccountProvider(),
      )..status = AccountStatus.signedOut;
      final nav = SectionNavigation()..restore(Uri.parse('/sign-in'));
      addTearDown(account.dispose);
      addTearDown(nav.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: QuantlayAccountScope(
            controller: account,
            child: SignInPage(navigation: nav),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sign-in isn’t connected yet.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('sign-in-email-action')),
            )
            .onPressed,
        isNull,
      );
      expect(find.byType(TextField), findsNothing);
      await tester.ensureVisible(find.text('Account & preferences'));
      await tester.tap(find.text('Account & preferences'));
      expect(nav.selected, 8);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'connected email flow verifies before account navigation and preserves return',
    (tester) async {
      final provider = ScriptedProvider();
      final account = AccountController(provider: provider)
        ..status = AccountStatus.signedOut;
      final nav = SectionNavigation()
        ..restore(Uri.parse('/games?game=kept&view=saved'));
      nav.openSignIn();
      addTearDown(account.dispose);
      addTearDown(nav.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: QuantlayAccountScope(
            controller: account,
            child: SignInPage(navigation: nav),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('sign-in-email-action')),
      );
      await tester.tap(find.byKey(const ValueKey('sign-in-email-action')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('account-email')),
        'reader@example.com',
      );
      await tester.ensureVisible(find.text('Continue with email').last);
      await tester.tap(find.text('Continue with email').last);
      await tester.pumpAndSettle();
      expect(provider.requests, ['reader@example.com']);
      expect(nav.selected, 7);
      await tester.enterText(
        find.byKey(const ValueKey('account-code')),
        '482913',
      );
      await tester.ensureVisible(find.text('Verify and continue'));
      await tester.tap(find.text('Verify and continue'));
      await tester.pumpAndSettle();
      expect(account.status, AccountStatus.signedIn);
      expect(nav.selected, 8);
      expect(nav.secondaryReturn.toString(), '/games?game=kept&view=saved');
      expect(tester.takeException(), isNull);
    },
  );
}
