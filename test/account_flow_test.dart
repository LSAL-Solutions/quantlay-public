import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/account/account_controller.dart';
import 'package:quantlay/features/account/account_entry.dart';
import 'package:quantlay/features/account/account_flow.dart';
import 'package:quantlay/features/account/account_intent.dart';
import 'package:quantlay/features/account/account_provider.dart';
import 'package:quantlay/features/account/account_scope.dart';
import 'package:quantlay/theme.dart';

/// A provider whose answers the test scripts, so every state the form can
/// show is reached from the service's side.
class ScriptedProvider implements AccountProvider {
  ScriptedProvider({this.available = true, this.createsAccounts = true});
  @override
  final bool available;
  @override
  final bool createsAccounts;
  @override
  String get method => 'Email code (test)';
  final requests = <String>[], verifications = <(String, String)>[];
  ChallengeResult? Function(String email)? onRequest;
  VerifyResult? Function(String id, String code)? onVerify;
  AccountPrincipal? session;
  int signOuts = 0;
  @override
  Future<AccountPrincipal?> restore() async => session;
  @override
  Future<ChallengeResult> requestCode(String email) async {
    requests.add(email);
    return onRequest?.call(email) ??
        ChallengeAccepted(
          challengeId: 'c${requests.length}',
          address: email,
          resendAfter: const Duration(seconds: 30),
        );
  }

  @override
  Future<VerifyResult> verify(String challengeId, String code) async {
    verifications.add((challengeId, code));
    return onVerify?.call(challengeId, code) ??
        VerifySucceeded(
          AccountPrincipal(id: 'p1', email: requests.last, isNew: true),
        );
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    session = null;
  }
}

Future<AccountController> host(
  WidgetTester tester, {
  required AccountProvider provider,
  double width = 1200,
  AccountIntent intent = AccountIntent.generic,
  bool header = false,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  final account = AccountController(provider: provider, storedInterests: '');
  addTearDown(account.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      builder: (context, child) =>
          QuantlayAccountScope(controller: account, child: child!),
      home: Scaffold(
        body: Builder(
          builder: (context) => Row(
            children: [
              if (header) const AccountEntry(labelled: true),
              TextButton(
                key: const ValueKey('open'),
                onPressed: () => showAccountEntry(context, intent: intent),
                child: const Text('open'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await account.start();
  await tester.pumpAndSettle();
  return account;
}

Future<void> open(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each entry kind has its own heading, support and context', () {
    expect(AccountIntent.generic.heading, 'Sign in to Quantlay');
    expect(AccountIntent.join.supportingLine, contains('a way to help'));
    const contribution = AccountIntent(
      kind: AccountEntryKind.contribution,
      objectTitle: 'Player matchup views',
      action: 'Offer help',
      draftId: 'd1',
    );
    expect(contribution.heading, 'Sign in to contribute');
    expect(contribution.contextLine, 'Player matchup views · Offer help');
    expect(contribution.holdsDraft, isTrue);
    expect(contribution.offersInterests, isFalse);
    expect(AccountIntent.join.offersInterests, isTrue);
    expect(AccountIntent.generic.contextLine, isNull);
  });

  testWidgets(
    'without a configured service the entry says so and sends nothing',
    (tester) async {
      final provider = ScriptedProvider(available: false);
      await host(
        tester,
        provider: provider,
        intent: const AccountIntent(
          kind: AccountEntryKind.contribution,
          objectTitle: 'Player matchup views',
          action: 'Offer help',
        ),
      );
      await open(tester);
      expect(find.text('Sign in to contribute'), findsOneWidget);
      expect(find.byKey(const ValueKey('account-context')), findsOneWidget);
      expect(find.byKey(const ValueKey('account-email')), findsNothing);
      expect(
        find.textContaining('Sign-in isn’t connected yet.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Your draft stays on this device'),
        findsOneWidget,
      );
      expect(
        find.text(
          'New here? We’ll create your account after you verify your email.',
        ),
        findsNothing,
      );
      await tester.tap(find.text('Back to your draft'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(provider.requests, isEmpty);
    },
  );

  testWidgets('email, code and return: the service decides every step', (
    tester,
  ) async {
    final provider = ScriptedProvider();
    var returned = 0;
    final account = await host(
      tester,
      provider: provider,
      header: true,
      intent: AccountIntent(
        kind: AccountEntryKind.contribution,
        objectTitle: 'Player matchup views',
        action: 'Offer help',
        onReturn: () => returned++,
      ),
    );
    expect(find.text('Sign in'), findsOneWidget, reason: 'labelled entry');
    await open(tester);
    expect(find.byType(AccountForm), findsOneWidget);
    expect(
      tester.getSize(find.byType(AccountForm)).width,
      lessThanOrEqualTo(460),
    );
    expect(
      find.text(
        'New here? We’ll create your account after you verify your email.',
      ),
      findsOneWidget,
    );
    // A malformed address is caught inline; nothing is requested.
    await tester.enterText(
      find.byKey(const ValueKey('account-email')),
      'reader',
    );
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-error')), findsOneWidget);
    expect(provider.requests, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('account-email')),
      'reader@example.com',
    );
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(provider.requests, ['reader@example.com']);
    expect(find.text('Check your email.'), findsOneWidget);
    expect(
      find.text('Enter the code sent to reader@example.com.'),
      findsOneWidget,
    );
    // The service refuses a resend for thirty seconds; the control waits.
    final resend = find.byKey(const ValueKey('account-resend'));
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    expect(find.textContaining('Send a new code in'), findsOneWidget);
    // A wrong code is the service's verdict, and the code field stays.
    provider.onVerify = (id, code) =>
        code == '482913' ? null : const VerifyWrongCode();
    await tester.enterText(
      find.byKey(const ValueKey('account-code')),
      '111111',
    );
    await tester.tap(find.text('Verify and continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('That code didn’t match. Check the email and try again.'),
      findsOneWidget,
    );
    expect(find.text('Sign in to contribute'), findsNothing);
    expect(account.status, AccountStatus.signedOut);
    expect(returned, 0);
    // The right code establishes the account and returns to the intent; a
    // contextual contribution asks no interests.
    provider.onVerify = null;
    await tester.enterText(
      find.byKey(const ValueKey('account-code')),
      '482913',
    );
    await tester.tap(find.text('Verify and continue'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(account.status, AccountStatus.signedIn);
    expect(account.principal!.email, 'reader@example.com');
    expect(returned, 1);
    expect(provider.verifications, hasLength(2));
    // The header now carries the initials, and the menu signs out.
    expect(find.text('Sign in'), findsNothing);
    expect(find.text('R'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-avatar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-sign-out')));
    await tester.pumpAndSettle();
    expect(account.status, AccountStatus.signedOut);
    expect(provider.signOuts, 1);
    expect(find.text('Sign in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new Guild member may say what they bring, or skip it', (
    tester,
  ) async {
    final provider = ScriptedProvider();
    final account = await host(
      tester,
      provider: provider,
      intent: AccountIntent.join,
    );
    await open(tester);
    expect(find.text('Join the Guild'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('account-email')),
      'new@example.com',
    );
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('account-code')),
      '482913',
    );
    await tester.tap(find.text('Verify and continue'));
    await tester.pumpAndSettle();
    expect(find.text('What would you like to bring?'), findsOneWidget);
    expect(account.status, AccountStatus.signedIn, reason: 'identity first');
    await tester.tap(find.byKey(const ValueKey('interest-Research')));
    await tester.tap(find.byKey(const ValueKey('interest-Data')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(account.interests, {'Research', 'Data'});
    // A returning member is not asked again.
    await account.signOut();
    await tester.pumpAndSettle();
    provider.onVerify = (id, code) => VerifySucceeded(
      AccountPrincipal(id: 'p1', email: 'new@example.com', isNew: false),
    );
    await open(tester);
    await tester.enterText(
      find.byKey(const ValueKey('account-email')),
      'new@example.com',
    );
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('account-code')),
      '482913',
    );
    await tester.tap(find.text('Verify and continue'));
    await tester.pumpAndSettle();
    expect(find.text('What would you like to bring?'), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(account.interests, {
      'Research',
      'Data',
    }, reason: 'skipping changes nothing');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'throttling and unavailability come from the service, not a clock',
    (tester) async {
      final provider = ScriptedProvider();
      provider.onRequest = (_) =>
          const ChallengeThrottled(Duration(seconds: 90));
      await host(tester, provider: provider);
      await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('account-email')),
        'reader@example.com',
      );
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();
      expect(
        find.text('Too many requests. Try again in 90 seconds.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('account-email')), findsOneWidget);
      provider.onRequest = (_) =>
          const ChallengeUnavailable('The sign-in service is offline.');
      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('The sign-in service is offline.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('account-email')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('change email keeps the address; close keeps the page', (
    tester,
  ) async {
    final provider = ScriptedProvider();
    var returned = 0;
    await host(
      tester,
      provider: provider,
      intent: AccountIntent(
        kind: AccountEntryKind.generic,
        onReturn: () => returned++,
      ),
    );
    await open(tester);
    await tester.enterText(
      find.byKey(const ValueKey('account-email')),
      'reader@example.com',
    );
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-change-email')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('account-email')))
          .controller!
          .text,
      'reader@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('account-close')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(returned, 0, reason: 'closing is not signing in');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a compact screen gets the same form full screen', (
    tester,
  ) async {
    final provider = ScriptedProvider();
    await host(tester, provider: provider, width: 390);
    await open(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(AccountForm), findsOneWidget);
    expect(find.text('Sign in to Quantlay'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the header holds its slot while the session is checked', (
    tester,
  ) async {
    final provider = ScriptedProvider()
      ..session = const AccountPrincipal(id: 'p1', email: 'kept@example.com');
    final account = AccountController(provider: provider, storedInterests: '');
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: QuantlayAccountScope(
          controller: account,
          child: const Scaffold(body: AccountEntry(labelled: true)),
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Checking your account'), findsOneWidget);
    expect(
      find.text('Sign in'),
      findsNothing,
      reason: 'no flash before the session is known',
    );
    await account.start();
    await tester.pumpAndSettle();
    expect(find.text('K'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
  });

  test('interests round-trip through their stored form and stay interests', () {
    final account = AccountController(
      provider: const UnconnectedAccountProvider(),
      storedInterests: 'Code|Nonsense|Design',
    );
    expect(account.interests, {'Code', 'Design'});
    account.setInterests({'Testing & review', 'Sport knowledge'});
    expect(account.interests, {'Sport knowledge', 'Testing & review'});
    expect(AccountController.interestOptions, hasLength(6));
    account.dispose();
  });
}
