import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/quantlay_footer.dart';
import 'auth0_account_provider.dart';
import 'season_pass_sheet.dart';
import 'account_controller.dart';
import 'account_flow.dart';
import 'account_scope.dart';
import '../navigation/section_router.dart';
import 'sign_in_page.dart' deferred as sign_in_part;

/// The header's account utility. Signed out it is a person and the word
/// Sign in where the header has room, an icon with that name where it does
/// not; while the session is being checked it holds its slot quietly; signed
/// in it is the person's initials, opening a short menu.
class AccountEntry extends StatelessWidget {
  const AccountEntry({super.key, required this.labelled});
  final bool labelled;

  @override
  Widget build(BuildContext context) {
    final account = QuantlayAccountScope.maybeOf(context);
    final status = account?.status ?? AccountStatus.signedOut;
    switch (status) {
      case AccountStatus.checking:
        return Semantics(
          label: 'Checking your account',
          child: const SizedBox.square(
            dimension: 48,
            child: Center(child: Icon(Icons.person_outline)),
          ),
        );
      case AccountStatus.signedOut:
        if (labelled) {
          return TextButton.icon(
            key: const ValueKey('account-entry'),
            style: QuantlayComponentThemes.navigationAction(context),
            onPressed: () {
              // Auth0 behind the account: the account starts at the Season
              // Pass (owner 2026-09-30), whose sheet also signs in.
              if (account?.provider is RedirectAccountProvider) {
                showSeasonPass(context, account!);
                return;
              }
              final navigation = SectionNavigationScope.maybeOf(context);
              if (navigation != null) {
                unawaited(
                  sign_in_part.loadLibrary().then((_) {
                    if (context.mounted) {
                      sign_in_part.showSignIn(context, navigation);
                    }
                  }),
                );
              } else {
                showAccountEntry(context);
              }
            },
            icon: const Icon(Icons.person_outline, size: 20),
            label: const Text('Sign in'),
          );
        }
        return SizedBox.square(
          dimension: 48,
          child: IconButton(
            key: const ValueKey('account-entry'),
            tooltip: 'Sign in',
            style: QuantlayComponentThemes.navigationIcon(context),
            onPressed: () {
              // Auth0 behind the account: the account starts at the Season
              // Pass (owner 2026-09-30), whose sheet also signs in.
              if (account?.provider is RedirectAccountProvider) {
                showSeasonPass(context, account!);
                return;
              }
              final navigation = SectionNavigationScope.maybeOf(context);
              if (navigation != null) {
                unawaited(
                  sign_in_part.loadLibrary().then((_) {
                    if (context.mounted) {
                      sign_in_part.showSignIn(context, navigation);
                    }
                  }),
                );
              } else {
                showAccountEntry(context);
              }
            },
            icon: const Icon(Icons.person_outline),
          ),
        );
      case AccountStatus.signedIn:
        final who = account!.principal!;
        final pass = who.seasonPass;
        // Signed in without a pass: the account is the pass sheet.
        if (pass == null && account.provider is RedirectAccountProvider) {
          return SizedBox.square(
            dimension: 48,
            child: IconButton(
              key: const ValueKey('account-entry'),
              tooltip: 'Season Pass',
              style: QuantlayComponentThemes.navigationIcon(context),
              onPressed: () => showSeasonPass(context, account),
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: context.qlScheme.secondaryContainer,
                foregroundColor: context.qlScheme.onSecondaryContainer,
                child: Text(who.initials, style: context.qlText.labelLarge),
              ),
            ),
          );
        }
        return MenuAnchor(
          key: const ValueKey('account-menu'),
          consumeOutsideTap: true,
          menuChildren: [
            if (pass != null)
              MenuItemButton(
                key: const ValueKey('account-pass'),
                leadingIcon: const Icon(Icons.verified_outlined, size: 20),
                onPressed: null,
                child: Text(
                  'Season Pass · through ${MaterialLocalizations.of(context).formatMediumDate(pass.until)}',
                ),
              ),
            MenuItemButton(
              key: const ValueKey('account-details'),
              leadingIcon: const Icon(Icons.person_outline, size: 20),
              onPressed: () {
                final navigation = SectionNavigationScope.maybeOf(context);
                if (navigation != null) {
                  navigation.openAccount();
                } else {
                  showAccountDetails(context, account);
                }
              },
              child: const Text('Account'),
            ),
            MenuItemButton(
              key: const ValueKey('account-sign-out'),
              leadingIcon: const Icon(Icons.logout, size: 20),
              onPressed: () async {
                try {
                  await account.signOut();
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not sign out. Try again.'),
                      ),
                    );
                  }
                }
              },
              child: const Text('Sign out'),
            ),
          ],
          builder: (context, controller, _) => Semantics(
            button: true,
            label: 'Account',
            expanded: controller.isOpen,
            child: Tooltip(
              message: 'Account',
              excludeFromSemantics: true,
              child: SizedBox.square(
                dimension: 48,
                child: InkWell(
                  key: const ValueKey('account-avatar'),
                  customBorder: const CircleBorder(),
                  onTap: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  child: Center(
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: context.qlScheme.secondaryContainer,
                      foregroundColor: context.qlScheme.onSecondaryContainer,
                      child: Text(
                        who.initials,
                        style: context.qlText.labelLarge,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }
}

/// The account area: the address, the sign-in method, the interests a
/// member shares — editable, and interests only — and the way out. It is
/// not another cockpit, and it shows no plan, badge or total the app does
/// not hold authoritatively.
Future<void> showAccountDetails(
  BuildContext context,
  AccountController account,
) => quantlayInfo(context, 'Your account', [
  ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      final who = account.principal;
      if (who == null) {
        return Text('You are signed out.', style: context.qlText.bodyMedium);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text(who.email, style: context.qlText.bodyLarge),
          Text(
            'Signed in with ${account.provider.method}.',
            style: context.qlText.bodySmall,
          ),
          Text('What you bring', style: context.qlText.titleMedium),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in AccountController.interestOptions)
                FilterChip(
                  label: Text(option),
                  selected: account.interests.contains(option),
                  onSelected: (on) => account.setInterests({
                    ...account.interests.where((i) => i != option),
                    if (on) option,
                  }),
                ),
            ],
          ),
          Text(
            'Interests help the Guild point you to work you would enjoy. '
            'They are not permissions.',
            style: context.qlText.bodySmall,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('account-sign-out-detail'),
              onPressed: () {
                Navigator.pop(context);
                account.signOut();
              },
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign out'),
            ),
          ),
        ],
      );
    },
  ),
]);
