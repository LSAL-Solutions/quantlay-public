import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../navigation/section_router.dart';
import 'account_controller.dart';
import 'account_reading.dart';
import '../walkthrough/reading_guide.dart';
import 'account_flow.dart';
import 'account_intent.dart';
import 'account_scope.dart';
import 'account_widgets.dart';
import 'auth0_account_provider.dart';

/// Sign in as the page presents it: a sheet that fits its content on
/// compact, a modal over the page everywhere else. The route below stays
/// for direct links.
Future<void> showSignIn(BuildContext context, SectionNavigation navigation) {
  if (QCompact.of(context)) {
    return showQCompactSheet<void>(
      context,
      label: 'Sign in',
      fit: true,
      child: Builder(
        builder: (sheet) => SignInBody(
          navigation: navigation,
          onLeave: () => Navigator.of(sheet, rootNavigator: true).pop(),
        ),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierLabel: 'Close sign in',
    builder: (dialog) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: context.qlSpacing.sheetPadding,
          child: SignInBody(
            navigation: navigation,
            onLeave: () => Navigator.of(dialog).pop(),
          ),
        ),
      ),
    ),
  );
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.navigation});
  final SectionNavigation navigation;
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AccountFrame(
    title: 'Sign in',
    eyebrow: 'Your account · Reading stays free',
    navigation: widget.navigation,
    scroll: scroll,
    children: [
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: AccountPanel(
            label: 'Keep what you find',
            role: QSurfaceRole.sheet,
            inset: false,
            child: SignInBody(navigation: widget.navigation),
          ),
        ),
      ),
    ],
  );
}

/// The sign-in content itself, shared by the page, the modal and the sheet.
/// [onLeave] closes the presentation before an action moves the page on.
class SignInBody extends StatefulWidget {
  const SignInBody({super.key, required this.navigation, this.onLeave});
  final SectionNavigation navigation;
  final VoidCallback? onLeave;
  @override
  State<SignInBody> createState() => _SignInBodyState();
}

class _SignInBodyState extends State<SignInBody> {
  bool formOpen = false;

  void openAccount() {
    widget.onLeave?.call();
    widget.navigation.openAccount(afterSignIn: true);
  }

  Widget statements(String title, List<String> lines) => ReadingRegion(
    topic: switch (title) {
      'With your account' => signInKeep,
      'Stays free either way' => signInFree,
      _ => signInPrivacy,
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.qlSpacing.vertical(QSpace.tight),
      children: [
        Text(title, style: context.qlType.kicker),
        for (final line in lines) Text(line, style: context.qlType.body),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final account = QuantlayAccountScope.maybeOf(context)!;
    final available = account.provider.available;
    final signedIn = account.status == AccountStatus.signedIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: context.qlSpacing.vertical(QSpace.base),
      children: [
        Text('Keep what you find', style: context.qlType.headline),
        LayoutBuilder(
          builder: (context, bounds) {
            final kept = statements('With your account', const [
              'Keep your research builds under your account on this device.',
              'Return to the questions and conditions you saved.',
              'Choose the interests you bring to the Guild.',
            ]);
            final free = statements('Stays free either way', const [
              'Every published forecast and its counts.',
              'The track record, including misses.',
              'Published briefs, their evidence and settled games.',
            ]);
            final gap = context.qlSpacing.horizontal(QSpace.roomy);
            return bounds.maxWidth /
                        MediaQuery.textScalerOf(context).scale(1) >
                    480
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: kept),
                      SizedBox(width: gap),
                      Expanded(child: free),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: context.qlSpacing.vertical(QSpace.base),
                    children: [kept, free],
                  );
          },
        ),
        if (signedIn) ...[
          Text(
            'Signed in as ${account.principal!.email}.',
            style: context.qlType.bodyLarge,
          ),
          ReadingRegion(
            topic: signInMethods,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: openAccount,
                child: const Text('Open your account'),
              ),
            ),
          ),
        ] else ...[
          ReadingRegion(
            topic: signInMethods,
            child: Wrap(
              spacing: context.qlSpacing.horizontal(QSpace.snug),
              runSpacing: context.qlSpacing.vertical(QSpace.tight),
              children: [
                FilledButton.icon(
                  key: const ValueKey('sign-in-email-action'),
                  onPressed:
                      account.status == AccountStatus.checking || !available
                      ? null
                      // Auth0: straight to its sign-in page (owner
                      // 2026-09-30: "just open the auth0 thing"); the
                      // email-code service opens the form.
                      : switch (account.provider) {
                          final RedirectAccountProvider redirect =>
                            redirect.signInWithRedirect,
                          _ => () => setState(() => formOpen = !formOpen),
                        },
                  icon: const Icon(Icons.mail_outline),
                  label: const Text('Continue with email'),
                ),
                const OutlinedButton(
                  onPressed: null,
                  child: Text('Continue with GitHub'),
                ),
              ],
            ),
          ),
          if (formOpen && available)
            AccountForm(
              account: account,
              intent: AccountIntent.generic,
              embedded: true,
              onDone: (_) => openAccount(),
              onClose: () => setState(() => formOpen = false),
            ),
          Text(
            account.status == AccountStatus.checking
                ? 'Checking your account…'
                : !available
                ? 'Sign-in isn’t connected yet. Email and GitHub are unavailable; all published reading remains open.'
                : account.provider is RedirectAccountProvider
                ? 'You’ll sign in or create your account on a secure Auth0 page and come straight back. GitHub sign-in isn’t connected.'
                : 'An email code verifies your address. GitHub sign-in and email links aren’t connected.',
            key: const ValueKey('sign-in-method-note'),
            style: context.qlType.caption,
          ),
        ],
        const Divider(height: 1),
        statements('What stays on this device', const [
          'Your saved builds and reading preferences are stored in this browser. They do not sync across devices.',
          'Signing out keeps saved research in its account’s local storage. It does not delete the account.',
        ]),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: openAccount,
            child: const Text('Account & preferences'),
          ),
        ),
      ],
    );
  }
}
