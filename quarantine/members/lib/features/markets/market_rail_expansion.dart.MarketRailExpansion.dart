// Cut from lib/features/markets/market_rail_expansion.dart on 2026-09-24 (stale-code quarantine).
// Symbols: MarketRailExpansion, _MarketRailExpansionState.
// Why stale: No caller (MarketRailCurveChart in the same file stays).
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/markets/market_rail_expansion.dart lines 15-149 (MarketRailExpansion, _MarketRailExpansionState) ----
/// The marker is the only control. Its question is the explorer's question, so
/// the rail count, field and finding stay attached to the same population.
class MarketRailExpansion extends StatefulWidget {
  const MarketRailExpansion({
    super.key,
    required this.controller,
    required this.anchor,
  });
  final ExplorerController controller;
  final GameMarketRow anchor;
  @override
  State<MarketRailExpansion> createState() => _MarketRailExpansionState();
}

class _MarketRailExpansionState extends State<MarketRailExpansion> {
  final focus = FocusNode(debugLabel: 'Market threshold');
  bool focused = false;
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  void move(MarketDefinition to) {
    final c = widget.controller, from = c.selectedDefinition;
    if (from == null || from.identity == to.identity) return;
    final clause = c.market.applied?.clauses
        .where((c) => c.definition.identity == from.identity)
        .firstOrNull;
    c.moveThreshold(
      clauseId: clause?.id ?? 'rail-threshold',
      from: from,
      to: to,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, type = context.qlType;
    final curve = MarketRailCurve(
      widget.anchor,
      selected: c.selectedDefinition,
    );
    final canMove = curve.high > curve.low && c.market.population != null;
    final count = '${(curve.chance * 100).round()} of 100';
    final caption =
        '${grouped(curve.count)} of ${grouped(curve.total)} games '
        '${curve.above ? 'clear' : 'fall below'} this line';
    final quote = widget.anchor.quote ?? widget.anchor.gap?.quote;
    final book = curve.bookChance == null
        ? 'No price found at the opening line.'
        : '${widget.anchor.sample ? 'Sample · ' : ''}${quote?.source ?? 'Book'} · '
              '${(curve.bookChance! * 100).round()} of 100 at ${marketNumber(curve.bookLine)} ${curve.unit.toLowerCase()} · '
              '${widget.anchor.marginRemoved ? 'margin removed' : 'before margin removal'}.';
    return QColumn(
      key: const ValueKey('market-rail-expansion'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        Text(
          caption,
          key: const ValueKey('market-curve-caption'),
          style: type.metadata,
        ),
        Focus(
          focusNode: focus,
          onFocusChange: (value) => setState(() => focused = value),
          onKeyEvent: (_, event) {
            if (!canMove || event is KeyUpEvent) return KeyEventResult.ignored;
            final direction = switch (event.logicalKey) {
              LogicalKeyboardKey.arrowLeft ||
              LogicalKeyboardKey.arrowDown => -1,
              LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
              _ => 0,
            };
            if (direction == 0) return KeyEventResult.ignored;
            move(
              curve.at(
                curve.advance(
                  direction *
                      (HardwareKeyboard.instance.isShiftPressed ? 5 : 1),
                ),
              ),
            );
            return KeyEventResult.handled;
          },
          child: Semantics(
            slider: canMove,
            focusable: canMove,
            focused: focused,
            liveRegion: true,
            label:
                '${marketQuestionLabel(curve.definition)}. Retained outcomes and count curve.',
            value: '$count at ${marketNumber(curve.line)}. $caption. $book',
            hint: canMove
                ? 'Drag or use arrow keys. Shift moves five steps. Double tap resets to the opening line.'
                : null,
            increasedValue: canMove ? marketNumber(curve.advance(1)) : null,
            decreasedValue: canMove ? marketNumber(curve.advance(-1)) : null,
            onIncrease: canMove ? () => move(curve.at(curve.advance(1))) : null,
            onDecrease: canMove
                ? () => move(curve.at(curve.advance(-1)))
                : null,
            child: MarketRailCurveChart(
              curve: curve,
              focused: focused,
              onThreshold: canMove
                  ? (line) {
                      focus.requestFocus();
                      move(curve.at(line));
                    }
                  : null,
              onReset: canMove
                  ? () {
                      focus.requestFocus();
                      move(widget.anchor.definition);
                    }
                  : null,
            ),
          ),
        ),
        Text(
          'BELOW · GAMES OUT OF 100 ${curve.above ? 'ABOVE' : 'BELOW'} THIS LINE',
          style: type.metadata,
        ),
        Text(book, style: type.caption),
        if (curve.moved && curve.bookChance != null)
          Text(
            'Book stays at its opening line; the gap uses that fixed reference.',
            style: type.caption,
          ),
      ],
    );
  }
}
