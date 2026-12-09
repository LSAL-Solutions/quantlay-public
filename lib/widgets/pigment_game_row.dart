import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../features/explorer/explorer_bundle.dart';
import '../features/live/live_feed.dart';
import '../theme.dart';
import 'pigment_game_card.dart';

/// A consistent card row in both appearances. Browsing never opens a game or
/// changes a forecast; activation is the only selection action.
class PigmentGameRow extends StatefulWidget {
  const PigmentGameRow({
    super.key,
    required this.bundles,
    required this.onOpen,
    this.title,
    this.compact,
    this.showAllAction = true,
    this.selectedGameId,
    this.leadingGameId,
    this.enabled = true,
  });
  final List<ExplorerBundle> bundles;
  final ValueChanged<ExplorerBundle> onOpen;
  final String? title;

  /// Override only for a design preview. Product rows share the same sizing.
  final bool? compact;
  final bool showAllAction, enabled;
  final String? selectedGameId;

  /// Initially reveal this game without activating it. A changed target seats
  /// the row again; ordinary browsing keeps its position.
  final String? leadingGameId;

  @override
  State<PigmentGameRow> createState() => _PigmentGameRowState();
}

class _PigmentGameRowState extends State<PigmentGameRow> {
  final scroll = ScrollController();
  bool all = false;
  int leading = 0;
  String? selected;
  double extent = 280;
  bool seatPending = true;

  @override
  void initState() {
    super.initState();
    scroll.addListener(track);
  }

  @override
  void didUpdateWidget(covariant PigmentGameRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.leadingGameId != widget.leadingGameId ||
        oldWidget.selectedGameId != widget.selectedGameId ||
        oldWidget.bundles.length != widget.bundles.length) {
      seatPending = true;
    }
  }

  void seat() {
    if (!mounted || !scroll.hasClients) return;
    final id = widget.leadingGameId ?? widget.selectedGameId;
    final index = widget.bundles.indexWhere((b) => b.member.gameId == id);
    if (index >= 0) {
      scroll.jumpTo(
        (index * extent).clamp(0.0, scroll.position.maxScrollExtent),
      );
    }
    track();
  }

  void track() {
    if (widget.bundles.isEmpty || !scroll.hasClients) return;
    final next = (scroll.offset / extent).round().clamp(
      0,
      widget.bundles.length - 1,
    );
    if (leading != next) setState(() => leading = next);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void page(int direction) {
    if (!scroll.hasClients) return;
    final target = (scroll.offset + extent * direction).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    if (reduced) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: QuantlayMotion.utilityDuration,
        curve: QuantlayMotion.standardCurve,
      );
    }
  }

  Widget card(ExplorerBundle b) {
    final scores =
        QuantlayLiveScope.maybeOf(context)?.scores ?? const <LiveScore>[];
    final matching = scores.where(
      (s) => s.gameId == b.member.gameId && s.season == b.season,
    );
    return PigmentGameCard(
      key: ValueKey('saved-pigment-${b.member.gameId}'),
      bundle: b,
      compact: widget.compact ?? MediaQuery.sizeOf(context).width < 840,
      selected: (widget.selectedGameId ?? selected) == b.member.gameId,
      score: matching.firstOrNull,
      onOpen: widget.enabled
          ? () {
              setState(() => selected = b.member.gameId);
              widget.onOpen(b);
            }
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bundles.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        const gap = 20.0;
        final columns = ((width + gap) / (248 * scale)).floor().clamp(1, 6);
        final fits = widget.bundles.length <= columns;
        final peek = fits || all ? 0.0 : 36.0;
        final cardWidth = math.max(
          0.0,
          (width - peek - gap * (columns - 1)) / columns,
        );
        extent = cardWidth + gap;
        if (seatPending && !all) {
          seatPending = false;
          WidgetsBinding.instance.addPostFrameCallback((_) => seat());
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (widget.title != null)
              Semantics(
                header: true,
                child: Text(
                  widget.title!,
                  style: context.qlText.headlineMedium,
                ),
              ),
            if (all)
              Wrap(
                spacing: gap,
                runSpacing: 24,
                children: [
                  for (final b in widget.bundles)
                    SizedBox(width: cardWidth, child: card(b)),
                ],
              )
            else
              SingleChildScrollView(
                key: const ValueKey('pigment-game-row'),
                controller: scroll,
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, b) in widget.bundles.indexed) ...[
                      if (index > 0) const SizedBox(width: gap),
                      SizedBox(width: cardWidth, child: card(b)),
                    ],
                  ],
                ),
              ),
            if (!fits || widget.showAllAction)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  if (widget.showAllAction)
                    TextButton(
                      onPressed: () => setState(() => all = !all),
                      child: Text(
                        all
                            ? 'Show fewer games'
                            : 'View all ${widget.bundles.length} games',
                      ),
                    ),
                  if (!all && !fits)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Previous games',
                          onPressed: leading == 0 ? null : () => page(-1),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Text(
                          '${leading + 1} / ${widget.bundles.length}',
                          style: context.qlText.labelMedium,
                        ),
                        IconButton(
                          tooltip: 'Next games',
                          onPressed: leading >= widget.bundles.length - columns
                              ? null
                              : () => page(1),
                          icon: const Icon(Icons.arrow_forward),
                        ),
                      ],
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
