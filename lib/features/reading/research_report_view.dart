import 'dart:async';

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../loading/loading_surface.dart';
import 'research_article.dart';
import 'research_report.dart';
import '../../platform/quantlay_config.dart';

class PublishedResearchReport extends StatefulWidget {
  const PublishedResearchReport({super.key, required this.gameId, required this.fallback,
    this.asOf, this.onChoose, this.repository, this.numbers});
  final String gameId;
  final WidgetBuilder fallback;
  final String? asOf;
  final ValueChanged<String?>? onChoose;
  final ResearchReportRepository? repository;

  /// The game's numbers beside the report ([ResearchArticle.numbers]).
  final Widget Function(BuildContext context, bool rail)? numbers;

  @override
  State<PublishedResearchReport> createState() => _PublishedResearchReportState();
}

class _PublishedResearchReportState extends State<PublishedResearchReport> {
  late final ResearchReportRepository repository = widget.repository ?? ResearchReportRepository();
  // New editions arrive on the game's Realtime topic (`watch`); a socket the network won't carry still sees them here.
  static const safetyRefresh = Duration(minutes: 5);
  Timer? timer;
  Future<void> Function()? stopWatching;
  int watching = 0;
  Map<String, dynamic>? versions;
  ResearchReport? article;
  String? chosen, error;
  String? selection;
  bool loading = false;
  int generation = 0;
  bool get canFetch => widget.repository != null || QuantlayConfig.hosted;

  @override
  void initState() {
    super.initState();
    selection = widget.asOf;
    if (!canFetch) return;
    unawaited(refresh());
    unawaited(watch());
    timer = Timer.periodic(safetyRefresh, (_) => unawaited(refresh()));
  }

  /// Hears of the game's new editions (and, once joined, refreshes: one may have landed before).
  Future<void> watch() async {
    final token = ++watching, id = widget.gameId;
    unawaited(stopWatching?.call());
    stopWatching = null;
    try {
      final stop = await repository.watch(id, () { if (mounted && id == widget.gameId) unawaited(refresh()); });
      if (!mounted || token != watching) { unawaited(stop()); return; }
      stopWatching = stop;
    } catch (_) {
      // No socket: the safety refresh still brings new editions.
    }
  }

  @override
  void didUpdateWidget(PublishedResearchReport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameId != widget.gameId) {
      versions = null; article = null; chosen = null; generation++; loading = false;
      if (canFetch) unawaited(watch());
    }
    if (oldWidget.gameId != widget.gameId || oldWidget.asOf != widget.asOf) {
      selection = widget.asOf; generation++; loading = false;
      unawaited(refresh());
    }
  }

  Future<void> refresh({String? select}) async {
    if (!canFetch) return;
    if (select != null) { selection = select; generation++; loading = false; }
    if (loading) return;
    loading = true;
    final token = ++generation, id = widget.gameId;
    try {
      final catalog = await repository.catalog(id);
      final available = researchCheckpoints.where((c) => catalog?.containsKey(c) ?? false).toList();
      final requested = selection;
      // Honor an explicitly selected checkpoint; never show a later edition under its label.
      final next = requested ?? (available.isEmpty ? null : available.last);
      ResearchReport? report;
      if (next != null && catalog?[next] is Map) {
        report = await repository.report(id, next, Map<String, dynamic>.from(catalog![next] as Map));
      }
      if (mounted && token == generation) {
        setState(() {
          versions = catalog; article = report; chosen = next; error = null;
        });
      }
    } catch (_) {
      if (mounted && token == generation) {
        setState(() { error = 'The report could not be refreshed.'; });
      }
    } finally {
      if (token == generation) loading = false;
    }
  }

  @override
  void dispose() {
    generation++; watching++; timer?.cancel();
    unawaited(stopWatching?.call());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // During migration the existing published report remains available until this game
    // has its first research edition. No new report is substituted from another game.
    if (versions == null || versions!.isEmpty) {
      if (!canFetch) return widget.fallback(context);
      return QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.roomy, children: [
        Text('Game research', style: Theme.of(context).textTheme.titleSmall),
        Text(error ?? (loading ? 'Checking report availability…' : 'The research report has not been published yet.')),
        if (error != null) TextButton(onPressed: () => unawaited(refresh()), child: const Text('Retry report')),
        widget.fallback(context),
      ]);
    }
    final r = article;
    Widget editions(BuildContext context, bool rail) => _Editions(
      available: versions!.keys.toSet(),
      chosen: chosen,
      rail: rail,
      onChoose: (checkpoint) {
        widget.onChoose?.call(checkpoint);
        unawaited(refresh(select: checkpoint));
      },
    );
    return QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.roomy, children: [
      if (error != null) TextButton(onPressed: () => unawaited(refresh()), child: Text('$error Retry')),
      if (r == null) ...[
        editions(context, false),
        const LoadingSurface(label: 'This report has not been published yet.', height: 160),
      ] else
        ResearchArticle(report: r, editions: editions, numbers: widget.numbers),
    ]);
  }
}

/// The report's editions as a paper prints them through a game: the one shown in ink over the accent, the others
/// it has in the quieter ink, those not yet written faint. Down the rail beside the column; across it on a phone.
class _Editions extends StatelessWidget {
  const _Editions({required this.available, required this.chosen, required this.rail, required this.onChoose});
  final Set<String> available;
  final String? chosen;
  final bool rail;
  final ValueChanged<String> onChoose;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    Widget edition(String checkpoint) {
      final label = researchCheckpointLabels[checkpoint]!;
      final here = available.contains(checkpoint), shown = chosen == checkpoint;
      final style = shown ? rt.editionChosen : rt.edition;
      return Semantics(
        button: here,
        selected: shown,
        enabled: here,
        child: InkWell(
          onTap: here && !shown ? () => onChoose(checkpoint) : null,
          // Down the rail, a line each, the width of the rail; across a phone, each its own words' width.
          child: Container(
            constraints: rail ? const BoxConstraints(minHeight: 36) : null,
            alignment: rail ? Alignment.centerLeft : null,
            padding: rail ? null : const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: shown ? rt.accent : Colors.transparent, width: 2),
              ),
            ),
            child: Text(label, style: here ? style : style.copyWith(color: style.color?.withValues(alpha: .4))),
          ),
        ),
      );
    }
    final title = Text('Editions'.toUpperCase(), style: rt.pullLabel);
    if (rail) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [title, const SizedBox(height: 6), for (final c in researchCheckpoints) edition(c)],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 4),
        // Across the column, wrapping as a paper's edition line would, never scrolling sideways.
        Wrap(spacing: 14, children: [for (final c in researchCheckpoints) edition(c)]),
      ],
    );
  }
}
