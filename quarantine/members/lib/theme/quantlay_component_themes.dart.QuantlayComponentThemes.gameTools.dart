// Cut from lib/theme/quantlay_component_themes.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayComponentThemes.chatSheetShape, QuantlayComponentThemes.gameToolsBorder, QuantlayComponentThemes.composerLeanAmount, QuantlayComponentThemes.toolsLean, QuantlayComponentThemes.composerLean, QuantlayComponentThemes.gameToolsEdge, QuantlayComponentThemes.gameToolsShape, QuantlayComponentThemes.gameTool, QuantlayComponentThemes.gameToolLabelled.
// Why stale: The chat sheet shape and the game tools bar / composer lean styles; no caller outside this group.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_component_themes.dart lines 521-587 (QuantlayComponentThemes.chatSheetShape, QuantlayComponentThemes.gameToolsBorder, QuantlayComponentThemes.composerLeanAmount, QuantlayComponentThemes.toolsLean, QuantlayComponentThemes.composerLean, QuantlayComponentThemes.gameToolsEdge, QuantlayComponentThemes.gameToolsShape, QuantlayComponentThemes.gameTool, QuantlayComponentThemes.gameToolLabelled) ----
  static ShapeBorder chatSheetShape(BuildContext context) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.qlShapes.lg),
        side: BorderSide(color: context.qlScheme.outlineVariant),
      );

  /// The tools lean: the same slanted surface Material's expressive shapes
  /// describe, at a shallow angle so a wide bar reads as deliberate rather
  /// than broken. The row inside keeps [SlantBorder.insetFor] clear of it.
  static SlantBorder gameToolsBorder(BuildContext context) => SlantBorder(
    // Straight edges are what make a shear visible, so the corners stay
    // modest: a near-pill would swallow the lean.
    radius: context.qlShapes.lg,
    slant: toolsLean,
    side: BorderSide(color: context.qlChat.barEdge),
  );

  /// The tools' lean and the composer's, stated once. Softened: the bar
  /// leans enough to be read as leaning and no more, and the composer's
  /// focus morph is a fraction of that.
  static const toolsLean = .36, composerLeanAmount = .1;

  /// The composer's morph. The tools bar leaves when the conversation opens
  /// and the composer stands where it stood; with focus it takes a slight
  /// lean — the tools' form at a fraction of their angle — and settles back
  /// upright when focus leaves. The radius is the composer's own, and its
  /// edge is stated by the composer, which says whether it is listening.
  static SlantBorder composerLean(BuildContext context) =>
      SlantBorder(radius: context.qlChat.radius, slant: composerLeanAmount);

  static ShapeDecoration gameToolsEdge(BuildContext context) =>
      ShapeDecoration(shape: gameToolsBorder(context));

  static NotchedShape gameToolsShape(BuildContext context) =>
      AutomaticNotchedShape(gameToolsBorder(context));

  /// A floating toolbar's action: a Material 3 icon button, 48 across, whose
  /// selected state fills with the next step of the bar's own plaster and
  /// leans with the container around it.
  static ButtonStyle gameTool(BuildContext context) =>
      IconButton.styleFrom(
        foregroundColor: context.qlChat.onBar,
        highlightColor: context.qlChat.barSelected,
        hoverColor: context.qlChat.barSelected.withValues(alpha: .4),
        focusColor: context.qlChat.barSelected.withValues(alpha: .6),
        minimumSize: const Size.square(48),
        shape: SlantBorder(radius: context.qlShapes.sm, slant: toolsLean),
      ).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? context.qlChat.barSelected
              : null,
        ),
      );

  /// A floating-toolbar action that wears its name: the same ink, plaster
  /// and lean as the icon-only tools, at least 80 wide.
  static ButtonStyle gameToolLabelled(
    BuildContext context, {
    required bool selected,
  }) => TextButton.styleFrom(
    foregroundColor: context.qlChat.onBar,
    backgroundColor: selected ? context.qlChat.barSelected : null,
    minimumSize: const Size(80, 48),
    textStyle: context.qlText.labelLarge,
    shape: SlantBorder(radius: context.qlShapes.sm, slant: toolsLean),
  );
