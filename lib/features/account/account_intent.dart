import 'package:flutter/foundation.dart';

/// Where an account entry was opened from. The kind decides the heading and
/// the supporting line; a contextual kind also names the object and action
/// the person came to do, so they can be brought back to it.
enum AccountEntryKind { generic, join, contribution, signal, expired }

/// What the person came to do, kept across sign-in and returned to after it.
/// It is a record of intent, never an instruction to submit anything: the
/// action it names is resumed for review and an explicit step.
@immutable
class AccountIntent {
  const AccountIntent({
    required this.kind,
    this.objectTitle,
    this.action,
    this.objectId,
    this.draftId,
    this.onReturn,
  });
  final AccountEntryKind kind;

  /// The real object's title and the intended action, for the quiet context
  /// line — `Player matchup views · Offer help`.
  final String? objectTitle, action;

  /// Opaque references the caller resolves on return; never draft text.
  final String? objectId, draftId;

  /// Runs once the account is established, to restore the intended place.
  final VoidCallback? onReturn;

  static const generic = AccountIntent(kind: AccountEntryKind.generic);
  static const join = AccountIntent(kind: AccountEntryKind.join);

  String get heading => switch (kind) {
    AccountEntryKind.generic => 'Sign in to Quantlay',
    AccountEntryKind.join => 'Join the Guild',
    AccountEntryKind.contribution => 'Sign in to contribute',
    AccountEntryKind.signal => 'Sign in to add your voice',
    AccountEntryKind.expired => 'Sign in to continue',
  };

  String get supportingLine => switch (kind) {
    AccountEntryKind.generic => 'Continue to your account.',
    AccountEntryKind.join => 'Bring a question, an idea, or a way to help.',
    AccountEntryKind.contribution =>
      'We’ll bring you back to your contribution.',
    AccountEntryKind.signal => 'Review your selected signal after signing in.',
    AccountEntryKind.expired => 'Your draft is still here.',
  };

  /// The object and action, when the entry is contextual.
  String? get contextLine => objectTitle == null
      ? null
      : [objectTitle!, if (action != null) action!].join(' · ');

  /// Only a generic Guild join offers the optional interests step; a
  /// contextual action already supplies its context.
  bool get offersInterests => kind == AccountEntryKind.join;

  /// Whether there is unsent work waiting on this device.
  bool get holdsDraft =>
      draftId != null ||
      kind == AccountEntryKind.contribution ||
      kind == AccountEntryKind.expired;
}
