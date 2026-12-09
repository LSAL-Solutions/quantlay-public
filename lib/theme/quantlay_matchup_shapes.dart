import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Presentational identity, independent of probability, rank or list order.
enum MatchupSilhouette { roundOpposite, offsetCap }

/// The edge preview a game contracts into at the end of a rail: a chunky X
/// or a thick O. It carries no meaning — not offence or defence, winner or
/// loser, home or away, selected or not — only identity, so the same game is
/// the same glyph wherever and whenever it is met.
enum MatchupEdgeGlyph { x, o }

enum MatchupProminence { compact, card, featured }

abstract final class QuantlayMatchupShapes {
  static const familyVersion = 2;

  /// The glyph assignment's own salt and version, separate from the family's,
  /// so the two mappings never move together and neither reads the other.
  static const glyphVersion = 1;

  /// FNV-1a / UTF-8 / unsigned 32-bit. Shift-add multiplication keeps this
  /// identical on native Dart and JavaScript, without 53-bit rounding.
  static int stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(value)) {
      hash ^= byte;
      hash =
          (hash +
              (hash << 1) +
              (hash << 4) +
              (hash << 7) +
              (hash << 8) +
              (hash << 24)) &
          0xffffffff;
    }
    return hash;
  }

  static MatchupSilhouette variantFor(String gameKey) =>
      MatchupSilhouette.values[stableHash('$familyVersion:$gameKey') %
          MatchupSilhouette.values.length];

  /// X or O for a game, from the canonical id alone — never its place in a
  /// row, the current viewport, a probability or a selection.
  ///
  /// The choice is read from the hash's upper half. The low bit of an FNV-1a
  /// hash is the parity of the input's odd bytes — multiplying by an odd
  /// prime never changes it — so a low-bit choice would move in lockstep
  /// with the family's, whatever salt each carries.
  static MatchupEdgeGlyph glyphFor(String gameKey) =>
      MatchupEdgeGlyph.values[(stableHash('glyph:$glyphVersion:$gameKey') >>
              16) %
          MatchupEdgeGlyph.values.length];

  static BorderRadius radii({
    required String gameKey,
    required double width,
    required MatchupProminence prominence,
    required bool selected,
  }) {
    final (large, quiet) = switch (prominence) {
      MatchupProminence.card => (
        math.min(width * (selected ? .25 : .20), selected ? 80.0 : 64.0),
        math.min(20.0, width * .06),
      ),
      MatchupProminence.featured => (
        math.min(width * .19, 88.0),
        math.min(24.0, width * .045),
      ),
      MatchupProminence.compact => (
        math.min(width * (selected ? .105 : .085), selected ? 28.0 : 22.0),
        math.min(10.0, width * .035),
      ),
    };
    return switch (variantFor(gameKey)) {
      MatchupSilhouette.roundOpposite => BorderRadius.only(
        topLeft: Radius.circular(large),
        topRight: Radius.circular(quiet),
        bottomLeft: Radius.circular(quiet),
        bottomRight: Radius.circular(large),
      ),
      MatchupSilhouette.offsetCap => BorderRadius.only(
        topLeft: Radius.circular(quiet),
        topRight: Radius.circular(large),
        bottomLeft: Radius.circular(quiet * 1.25),
        bottomRight: Radius.circular(quiet),
      ),
    };
  }

  /// Fixed for both states: the strongest corner never crosses the text.
  static const captionInset = EdgeInsets.fromLTRB(24, 16, 24, 32);
}
