import 'package:flutter/material.dart';

enum QActionRole { primary, ask, pin, save, dismiss }

/// Material 3's shapes (the owner follows M3's guide), in the product's
/// hand: every action is an M3 Expressive square button (the small size's
/// 12 corner), so an action never reads as a pill; ask and save round one
/// corner to the extra-large step (28); a pill (full) means a selector: the
/// segmented buttons and the navigation indicator. Chips take M3's small
/// corner (8) in both states: a chosen chip is told by its fill and finish,
/// never its corners. Full round also belongs to the matchup cards and the
/// live pip. Text and hit areas stay inside a rectangular safe area; charts
/// never inherit these outlines.
@immutable
class QuantlayActionTokens extends ThemeExtension<QuantlayActionTokens> {
  const QuantlayActionTokens({
    this.primary = rectangle,
    this.ask = oneCorner,
    this.pin = rectangle,
    this.save = oneCorner,
    this.dismiss = rectangle,
    this.selector = const StadiumBorder(),
    // A chosen chip is told by its fill and finish, never its corners.
    this.unselected = chip,
    this.selected = chip,
  });
  final OutlinedBorder primary,
      ask,
      pin,
      save,
      dismiss,
      selector,
      unselected,
      selected;

  /// The corner every action has: M3 Expressive's square button, small
  /// size (12).
  static const corner = 12.0;

  /// M3's chip corner (small, 8).
  static const chipCorner = 8.0;

  /// The one rounded corner of ask and save: top left, at M3's extra-large
  /// step (28). At a 48 px action the arc reaches at most
  /// 28 × (1 − 1/√2) ≈ 8.2 px in along the diagonal, inside the label inset,
  /// and 28 + 12 ≤ 48 so Flutter never shrinks the other corners to fit. It
  /// is written as top left, not top start, because shapes are also resolved
  /// without a text direction (the safe-area test does).
  static const oneCornerRadius = 28.0;

  /// Primary, pin and dismiss.
  static const rectangle = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(corner)),
  );

  /// Chips, chosen or not.
  static const chip = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(chipCorner)),
  );

  /// Ask and save.
  static const oneCorner = RoundedRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(oneCornerRadius),
      topRight: Radius.circular(corner),
      bottomLeft: Radius.circular(corner),
      bottomRight: Radius.circular(corner),
    ),
  );

  /// An action that ends a field, as the composer's send ends its field:
  /// flush with the field's end, its outer side the field's own outline
  /// (the field clips it there), so the pair reads as one object with a
  /// notch. The notch, its inner side, takes the action corner. Written as
  /// left for the reason [oneCornerRadius] gives.
  static const fieldEnd = RoundedRectangleBorder(
    borderRadius: BorderRadius.horizontal(left: Radius.circular(corner)),
  );

  OutlinedBorder shape(QActionRole role) => switch (role) {
    QActionRole.primary => primary,
    QActionRole.ask => ask,
    QActionRole.pin => pin,
    QActionRole.save => save,
    QActionRole.dismiss => dismiss,
  };

  @override
  QuantlayActionTokens copyWith({
    OutlinedBorder? primary,
    OutlinedBorder? ask,
    OutlinedBorder? pin,
    OutlinedBorder? save,
    OutlinedBorder? dismiss,
    OutlinedBorder? selector,
    OutlinedBorder? unselected,
    OutlinedBorder? selected,
  }) => QuantlayActionTokens(
    primary: primary ?? this.primary,
    ask: ask ?? this.ask,
    pin: pin ?? this.pin,
    save: save ?? this.save,
    dismiss: dismiss ?? this.dismiss,
    selector: selector ?? this.selector,
    unselected: unselected ?? this.unselected,
    selected: selected ?? this.selected,
  );

  @override
  QuantlayActionTokens lerp(covariant QuantlayActionTokens? other, double t) {
    if (other == null) return this;
    OutlinedBorder blend(OutlinedBorder a, OutlinedBorder b) {
      final shape = ShapeBorder.lerp(a, b, t);
      return shape is OutlinedBorder ? shape : (t < .5 ? a : b);
    }

    return QuantlayActionTokens(
      primary: blend(primary, other.primary),
      ask: blend(ask, other.ask),
      pin: blend(pin, other.pin),
      save: blend(save, other.save),
      dismiss: blend(dismiss, other.dismiss),
      selector: blend(selector, other.selector),
      unselected: blend(unselected, other.unselected),
      selected: blend(selected, other.selected),
    );
  }
}
