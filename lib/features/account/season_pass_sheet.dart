import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'account_controller.dart';
import 'account_scope.dart';
import 'auth0_account_provider.dart';
import 'season_pass.dart';
import 'session_account_provider.dart';

/// The Season Pass, where the account starts (owner 2026-09-30: "if they
/// hit the account and no subscription they are prompted … with the
/// benefits"). The benefits, the price and one button: signed out it signs
/// in and goes on to Stripe Checkout, signed in it goes straight there.
Future<void> showSeasonPass(
  BuildContext context,
  AccountController account, {
  String? reason,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (context) => SeasonPassSheet(account: account, reason: reason),
);

/// Whether a pass feature (saved picks, What if…) may go ahead: with a pass,
/// or while the pass is not on sale (nothing is locked before it can be
/// bought). Otherwise it opens the Season Pass sheet with [reason] and says
/// no.
Future<bool> seasonPassAllows(
  BuildContext context, {
  required String reason,
}) async {
  final account = QuantlayAccountScope.maybeOf(context);
  if (account == null || account.provider is! RedirectAccountProvider) {
    return true;
  }
  if (account.principal?.seasonPass != null) return true;
  final offer = await PassRepository.shared.offer();
  if (offer == null || !offer.available) return true;
  if (context.mounted) await showSeasonPass(context, account, reason: reason);
  return false;
}

class SeasonPassSheet extends StatefulWidget {
  const SeasonPassSheet({super.key, required this.account, this.reason});
  final AccountController account;

  /// Why the sheet opened, when something asked for the pass (the free
  /// questions ran out).
  final String? reason;

  @override
  State<SeasonPassSheet> createState() => _SeasonPassSheetState();
}

class _SeasonPassSheetState extends State<SeasonPassSheet> {
  final offer = PassRepository.shared.offer();
  bool busy = false;
  String? error;

  Future<void> buy(PassOffer o) async {
    final provider = widget.account.provider;
    setState(() {
      busy = true;
      error = null;
    });
    if (widget.account.principal == null) {
      if (provider is SessionAccountProvider) return provider.signInToBuy();
      if (provider is RedirectAccountProvider) {
        return provider.signInWithRedirect();
      }
    }
    final failed = await PassRepository.shared.checkout();
    if (mounted) {
      setState(() {
        busy = false;
        error = failed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final signedIn = widget.account.principal != null;
    final provider = widget.account.provider;
    return FutureBuilder<PassOffer?>(
      future: offer,
      builder: (context, snap) {
        final o = snap.data;
        final season = o?.season ?? 2026;
        final free = o == null
            ? 'Free readers get a few questions.'
            : 'Free readers get ${o.freeAsks} '
                  '${o.freeAsks == 1 ? 'question' : 'questions'} a ${o.freeWindow}.';
        final benefits = [
          (Icons.forum_outlined, 'Ask the Desk, unlimited', free),
          (
            Icons.bookmark_outline,
            'Saved picks',
            'Keep your picks and follow them as the games move.',
          ),
          (Icons.tune, 'What if…', 'Rerun any game your way.'),
        ];
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.base,
            children: [
              Text('Season Pass', style: type.kicker),
              Text('Quantlay Season Pass', style: type.headline),
              Text(
                'The $season NFL season, through the Super Bowl.',
                style: type.body.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (widget.reason case final r?)
                Text(r, style: type.body.copyWith(color: scheme.primary)),
              for (final (icon, title, line) in benefits)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    Icon(icon, color: scheme.primary),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: type.label),
                          Text(line, style: type.caption),
                        ],
                      ),
                    ),
                  ],
                ),
              if (o?.price case final price?)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: price, style: type.dataStrong),
                      TextSpan(
                        text: '  one payment for the season',
                        style: type.caption,
                      ),
                    ],
                  ),
                ),
              FilledButton(
                key: const ValueKey('season-pass-buy'),
                onPressed: o == null || !o.available || busy
                    ? null
                    : () => buy(o),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: Text(
                  snap.connectionState != ConnectionState.done
                      ? 'Getting the price…'
                      : o == null || !o.available
                      ? 'On sale soon'
                      : 'Get the Season Pass',
                ),
              ),
              if (error case final e?)
                Text(e, style: type.caption.copyWith(color: scheme.error)),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  if (!signedIn && provider is RedirectAccountProvider)
                    TextButton(
                      onPressed: busy ? null : provider.signInWithRedirect,
                      child: const Text('Already have a pass? Sign in'),
                    ),
                  if (signedIn)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              Navigator.of(context).pop();
                              await widget.account.signOut();
                            },
                      child: const Text('Sign out'),
                    ),
                ],
              ),
              Text(
                'Payment by Stripe. Quantlay keeps nothing about you beyond '
                'your pass; all published reading stays free.',
                textAlign: TextAlign.center,
                style: type.caption,
              ),
            ],
          ),
        );
      },
    );
  }
}
