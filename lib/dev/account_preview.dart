import 'package:flutter/material.dart';

import '../features/account/account_controller.dart';
import '../features/account/account_entry.dart';
import '../features/account/account_flow.dart';
import '../features/account/account_intent.dart';
import '../features/account/account_provider.dart';
import '../features/account/account_scope.dart';
import '../theme.dart';

/// The account flow against the preview provider, in isolation: every entry
/// kind, the header states, one sample code. Nothing here sends an email,
/// creates an account, submits a contribution or takes a payment, and the
/// app's own provider is never this one.
class AccountFlowPreview extends StatefulWidget {
  const AccountFlowPreview({super.key});
  @override
  State<AccountFlowPreview> createState() => _AccountFlowPreviewState();
}

class _AccountFlowPreviewState extends State<AccountFlowPreview> {
  final provider = PreviewAccountProvider();
  late final account = AccountController(
    provider: provider,
    storedInterests: '',
  )..start();
  String? outcome;

  @override
  void dispose() {
    account.dispose();
    super.dispose();
  }

  Future<void> open(BuildContext context, AccountIntent intent) async {
    final result = await showAccountEntry(
      context,
      intent: AccountIntent(
        kind: intent.kind,
        objectTitle: intent.objectTitle,
        action: intent.action,
        onReturn: () {
          if (!mounted) return;
          setState(
            () => outcome =
                'Returned to ${intent.contextLine ?? 'the page'} after '
                '${intent.heading.toLowerCase()}. Nothing was submitted.',
          );
        },
      ),
    );
    if (result == null && mounted) {
      setState(
        () => outcome =
            'Closed without signing in. The page and any '
            'draft are untouched.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => QuantlayAccountScope(
    controller: account,
    child: Scaffold(
      appBar: AppBar(title: const Text('Account flow preview')),
      body: Builder(
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Text(
                'Preview · Sample details only · No email, account, '
                'contribution or payment is sent',
                style: context.qlText.labelMedium,
              ),
              Text(
                'The sample code is ${provider.sampleCode}. Any address is new '
                'the first time it verifies and returning after that. The '
                'app itself carries no sign-in service; its account entry '
                'says so.',
                style: context.qlText.bodyMedium,
              ),
              Row(
                spacing: 12,
                children: [
                  Text('Header utility', style: context.qlText.labelLarge),
                  const AccountEntry(labelled: true),
                  const AccountEntry(labelled: false),
                ],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => open(context, AccountIntent.generic),
                    child: const Text('Header sign in'),
                  ),
                  OutlinedButton(
                    onPressed: () => open(context, AccountIntent.join),
                    child: const Text('Join the Guild'),
                  ),
                  OutlinedButton(
                    onPressed: () => open(
                      context,
                      const AccountIntent(
                        kind: AccountEntryKind.contribution,
                        objectTitle: 'Player matchup views',
                        action: 'Offer help',
                      ),
                    ),
                    child: const Text('Sign in to contribute'),
                  ),
                  OutlinedButton(
                    onPressed: () => open(
                      context,
                      const AccountIntent(
                        kind: AccountEntryKind.signal,
                        objectTitle: 'Player matchup views',
                        action: 'I’d use this',
                      ),
                    ),
                    child: const Text('Add your voice'),
                  ),
                  OutlinedButton(
                    onPressed: () => open(
                      context,
                      const AccountIntent(
                        kind: AccountEntryKind.expired,
                        objectTitle: 'Player matchup views',
                        action: 'Proposal',
                      ),
                    ),
                    child: const Text('Expired session'),
                  ),
                  OutlinedButton(
                    onPressed: account.signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
              if (outcome != null)
                Text(
                  outcome!,
                  key: const ValueKey('account-preview-outcome'),
                  style: context.qlText.bodyMedium,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
