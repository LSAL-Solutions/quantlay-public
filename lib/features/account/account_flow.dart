import '../../layout/adaptation.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import 'account_controller.dart';
import 'account_intent.dart';
import 'account_provider.dart';
import 'auth0_account_provider.dart';
import 'account_scope.dart';

/// What the flow hands back once the account is established.
class AccountOutcome {
  const AccountOutcome({required this.principal, required this.intent});
  final AccountPrincipal principal;
  final AccountIntent intent;
}

AccountController? _unconnected;

/// Opens the account entry for [intent]: one compact dialog on a wide
/// screen, the same form full-screen on a compact one. Resolves with the
/// outcome once the account is established — after running the intent's
/// return — or with null when the person closes it. Nothing is submitted
/// on the way: the intent is resumed for review and an explicit step.
Future<AccountOutcome?> showAccountEntry(
  BuildContext context, {
  AccountIntent intent = AccountIntent.generic,
}) async {
  final account =
      QuantlayAccountScope.maybeOf(context) ??
      (_unconnected ??= AccountController(
        provider: const UnconnectedAccountProvider(),
      )..status = AccountStatus.signedOut);
  final outcome = await showDialog<AccountOutcome>(
    context: context,
    builder: (_) => _AccountPage(account: account, intent: intent),
  );
  if (outcome != null) intent.onReturn?.call();
  return outcome;
}

/// The compact presentation: the same form, full screen, with Back and the
/// safe area, scrolling when the keyboard needs the room.
class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.account, required this.intent});
  final AccountController account;
  final AccountIntent intent;
  @override
  Widget build(BuildContext context) {
    final layout = QuantlayPresentation.of(context);
    return Scaffold(
      backgroundColor: layout.focusedDetail
          ? context.qlScheme.surface
          : Colors.transparent,
      body: SafeArea(
        child: Align(
          alignment: layout.focusedDetail
              ? Alignment.topCenter
              : Alignment.center,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(layout.focusedDetail ? 0 : 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: layout.focusedDetail ? double.infinity : 460,
              ),
              child: Material(
                color: context.qlScheme.surface,
                borderRadius: BorderRadius.circular(
                  layout.focusedDetail ? 0 : 12,
                ),
                child: AccountForm(
                  account: account,
                  intent: intent,
                  onDone: (result) => Navigator.pop(context, result),
                  onClose: () => Navigator.pop(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Step { email, unavailable, code, interests }

/// The account form: one email field and one primary action, then the code
/// the service sent, then — for a new Guild member only — optional
/// interests. Every state comes from the provider's answer; the form never
/// claims an email went out or a code was right on its own.
class AccountForm extends StatefulWidget {
  const AccountForm({
    super.key,
    required this.account,
    required this.intent,
    required this.onDone,
    required this.onClose,
    this.embedded = false,
  });
  final bool embedded;
  final AccountController account;
  final AccountIntent intent;
  final ValueChanged<AccountOutcome> onDone;
  final VoidCallback onClose;

  /// The dialog's inner padding and the field-to-action rhythm.
  static const inset = 28.0;

  @override
  State<AccountForm> createState() => AccountFormState();
}

class AccountFormState extends State<AccountForm> {
  late _Step _step = widget.account.provider.available
      ? _Step.email
      : _Step.unavailable;
  final email = TextEditingController(), code = TextEditingController();
  final emailFocus = FocusNode(debugLabel: 'Account email'),
      codeFocus = FocusNode(debugLabel: 'Account code');
  String? error, notice;
  bool busy = false;
  ChallengeAccepted? challenge;
  DateTime? resendAt;
  Timer? resendTimer;
  AccountPrincipal? principal;
  late Set<String> picks = {...widget.account.interests};

  static final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  AccountProvider get provider => widget.account.provider;

  @override
  void dispose() {
    resendTimer?.cancel();
    email.dispose();
    code.dispose();
    emailFocus.dispose();
    codeFocus.dispose();
    super.dispose();
  }

  void _go(_Step next, {FocusNode? focus}) {
    setState(() {
      _step = next;
      error = null;
      busy = false;
    });
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focus.requestFocus();
      });
    }
  }

  String _retry(Duration wait) {
    final s = wait.inSeconds;
    return s >= 120 ? '${(s / 60).round()} minutes' : '$s seconds';
  }

  /// The service may take another send once its own time has passed; the
  /// form only re-enables the control then, it never runs a clock of its own.
  void _armResend(Duration? after) {
    resendTimer?.cancel();
    resendAt = after == null ? null : DateTime.now().add(after);
    if (after != null) {
      resendTimer = Timer(after, () {
        if (mounted) setState(() {});
      });
    }
  }

  bool get canResend =>
      !busy && (resendAt == null || !DateTime.now().isBefore(resendAt!));

  /// Auth0: the sign-in page is the service's own; the app comes back
  /// signed in and the controller restores the session on load.
  Future<void> continueElsewhere(RedirectAccountProvider redirect) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await redirect.signInWithRedirect();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not reach the sign-in page. Please try again.';
        });
      }
    }
  }

  Future<void> submitEmail({bool resend = false}) async {
    if (provider case final RedirectAccountProvider redirect) {
      return continueElsewhere(redirect);
    }
    if (busy) return;
    final address = email.text.trim();
    if (!_emailShape.hasMatch(address)) {
      setState(() => error = 'Enter an email address like name@example.com.');
      emailFocus.requestFocus();
      return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    final ChallengeResult result;
    try {
      result = await provider.requestCode(address);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error =
            'The sign-in service could not be reached. Your address is '
            'still here; try again.';
      });
      return;
    }
    if (!mounted) return;
    switch (result) {
      case final ChallengeAccepted accepted:
        challenge = accepted;
        code.clear();
        _armResend(accepted.resendAfter);
        if (resend) {
          setState(() {
            busy = false;
            notice = 'A new code was sent to ${accepted.address}.';
          });
        } else {
          _go(_Step.code, focus: codeFocus);
        }
      case final ChallengeUnavailable unavailable:
        setState(() {
          busy = false;
          notice = unavailable.message;
          _step = _Step.unavailable;
        });
      case final ChallengeRejected rejected:
        setState(() {
          busy = false;
          error = rejected.message;
        });
        emailFocus.requestFocus();
      case final ChallengeThrottled throttled:
        _armResend(throttled.retryAfter);
        setState(() {
          busy = false;
          error =
              'Too many requests. Try again in ${_retry(throttled.retryAfter)}.';
        });
    }
  }

  Future<void> verifyCode() async {
    if (busy) return;
    final entered = code.text.trim();
    final current = challenge;
    if (current == null) return _go(_Step.email, focus: emailFocus);
    if (entered.isEmpty) {
      setState(() => error = 'Enter the code from the email.');
      codeFocus.requestFocus();
      return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    final VerifyResult result;
    try {
      result = await provider.verify(current.challengeId, entered);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error =
            'The sign-in service could not be reached. Your code is '
            'still here; try again.';
      });
      return;
    }
    if (!mounted) return;
    switch (result) {
      case final VerifySucceeded verified:
        principal = verified.principal;
        widget.account.established(verified.principal);
        if (widget.intent.offersInterests && verified.principal.isNew) {
          _go(_Step.interests);
        } else {
          finish();
        }
      case VerifyWrongCode():
        setState(() {
          busy = false;
          error = 'That code didn’t match. Check the email and try again.';
        });
        codeFocus.requestFocus();
      case VerifyExpired():
        setState(() {
          busy = false;
          error = 'That code has expired. Send a new one.';
        });
      case final VerifyThrottled throttled:
        _armResend(throttled.retryAfter);
        setState(() {
          busy = false;
          error =
              'Too many attempts. Try again in ${_retry(throttled.retryAfter)}.';
        });
      case final VerifyFailed failed:
        setState(() {
          busy = false;
          error = failed.message;
        });
    }
  }

  void finish() {
    widget.onDone(AccountOutcome(principal: principal!, intent: widget.intent));
  }

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final scheme = context.qlScheme;
    final intent = widget.intent;
    final quiet = text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant);

    Widget heading(String title, String support) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: text.headlineMedium)),
        const SizedBox(height: 12),
        Text(support, style: text.bodyLarge),
      ],
    );

    Widget primary(String label, VoidCallback? onPressed) => FilledButton.icon(
      onPressed: busy ? null : onPressed,
      iconAlignment: IconAlignment.end,
      // No spinner: the disabled button is the waiting state.
      icon: const Icon(Icons.arrow_forward, size: 18),
      label: Text(label),
    );

    Widget fieldError() => error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              key: const ValueKey('account-error'),
              style: text.bodySmall!.copyWith(color: scheme.error),
            ),
          );

    final body = switch (_step) {
      _Step.email => Column(
        key: const ValueKey('account-step-email'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.embedded) heading(intent.heading, intent.supportingLine),
          if (intent.contextLine case final line?) ...[
            const SizedBox(height: 20),
            Text(line, key: const ValueKey('account-context'), style: quiet),
          ],
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 24),
          if (provider is RedirectAccountProvider) ...[
            Text(
              'You’ll sign in or create your account on a secure Auth0 page '
              'and come straight back here.',
              key: const ValueKey('account-redirect-note'),
              style: text.bodyMedium,
            ),
            fieldError(),
            const SizedBox(height: 20),
            primary('Continue', submitEmail),
          ] else ...[
            Text('Email address', style: text.bodyMedium),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('account-email'),
              controller: email,
              focusNode: emailFocus,
              autofocus: !widget.embedded,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.go,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              onSubmitted: (_) => submitEmail(),
              decoration: const InputDecoration(hintText: 'name@example.com'),
            ),
            fieldError(),
            const SizedBox(height: 20),
            primary('Continue with email', submitEmail),
          ],
          if (provider.createsAccounts) ...[
            const SizedBox(height: 14),
            Text(
              'New here? We’ll create your account after you verify your '
              'email.',
              style: text.bodySmall,
            ),
          ],
        ],
      ),
      _Step.unavailable => Column(
        key: const ValueKey('account-step-unavailable'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.embedded) heading(intent.heading, intent.supportingLine),
          if (intent.contextLine case final line?) ...[
            const SizedBox(height: 20),
            Text(line, key: const ValueKey('account-context'), style: quiet),
          ],
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 24),
          Text(
            '${notice ?? UnconnectedAccountProvider.notice} '
            '${intent.holdsDraft ? 'Your draft stays on this device; nothing has been submitted.' : 'Reading stays open to everyone.'}',
            key: const ValueKey('account-unavailable'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 20),
          // Leaving is a text button, by the site's button ruling, at the
          // column's start as Skip for now is.
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.onClose,
              child: Text(intent.holdsDraft ? 'Back to your draft' : 'Close'),
            ),
          ),
        ],
      ),
      _Step.code => Column(
        key: const ValueKey('account-step-code'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(
            'Check your email.',
            'Enter the code sent to ${challenge?.address ?? email.text.trim()}.',
          ),
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 24),
          Text('Verification code', style: text.bodyMedium),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('account-code'),
            controller: code,
            focusNode: codeFocus,
            enabled: !busy,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => verifyCode(),
            style: QuantlayTypography.codeEntry(Theme.of(context)),
          ),
          fieldError(),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                notice!,
                key: const ValueKey('account-notice'),
                style: text.bodySmall,
              ),
            ),
          const SizedBox(height: 20),
          primary('Verify and continue', verifyCode),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                key: const ValueKey('account-change-email'),
                onPressed: busy
                    ? null
                    : () => _go(_Step.email, focus: emailFocus),
                child: const Text('Change email'),
              ),
              TextButton(
                key: const ValueKey('account-resend'),
                onPressed: canResend ? () => submitEmail(resend: true) : null,
                child: Text(
                  canResend || resendAt == null
                      ? 'Send a new code'
                      : 'Send a new code in ${_retry(resendAt!.difference(DateTime.now()))}',
                ),
              ),
            ],
          ),
        ],
      ),
      _Step.interests => Column(
        key: const ValueKey('account-step-interests'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(
            'What would you like to bring?',
            'Choose any. You can change this later.',
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in AccountController.interestOptions)
                FilterChip(
                  key: ValueKey('interest-$option'),
                  label: Text(option),
                  selected: picks.contains(option),
                  onSelected: (on) => setState(() {
                    if (on) {
                      picks.add(option);
                    } else {
                      picks.remove(option);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 24),
          primary('Continue', () {
            widget.account.setInterests(picks);
            finish();
          }),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('account-skip'),
              onPressed: finish,
              child: const Text('Skip for now'),
            ),
          ),
        ],
      ),
    };

    return Padding(
      padding: widget.embedded
          ? EdgeInsets.zero
          : const EdgeInsets.all(AccountForm.inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.embedded)
            Row(
              children: [
                Expanded(child: Text('Your account', style: text.labelSmall)),
                IconButton(
                  key: const ValueKey('account-close'),
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          if (!widget.embedded) const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: context.qlMotion,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: body,
          ),
        ],
      ),
    );
  }
}
