import 'dart:async';

import '../../layout/compact_layout.dart';

import 'package:flutter/material.dart';

import '../../layout/adaptation.dart';
import '../../layout/page_format.dart';
import '../../theme.dart';
import '../../widgets/slate_rail.dart' show SlateRail, SlateRailPlaceholder;
import '../homepage/slate_schedule.dart';
import '../loading/load_model.dart';
import '../loading/loading_surface.dart';
import '../live/live_feed.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'explorer_repository.dart';
import 'game_switcher.dart';

/// Peer destinations open games through the existing reader and controller.
class GameNavigationScope extends InheritedNotifier<ExplorerController> {
  const GameNavigationScope({
    super.key,
    required ExplorerController controller,
    required this.onOpen,
    required super.child,
  }) : super(notifier: controller);
  final ValueChanged<ExplorerMember> onOpen;
  static GameNavigationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GameNavigationScope>();
}

/// The game's own schedule, loading and selection behavior on every inner page.
/// A tap goes to the Games page for that game from every page; a review also
/// follows the same game when the reader comes back to it.
class InnerGamesBar extends StatefulWidget {
  const InnerGamesBar({
    super.key,
    this.repository,
    this.selectedGameId,
    this.onSelect,
    this.enabled = true,
    this.forwardOnly = false,
    this.onLoaded,
    this.publishedMembers = const [],
    this.followSelection = false,
    this.marks = true,
  });
  final List<ExplorerMember> publishedMembers;
  final ExplorerRepository? repository;
  final String? selectedGameId;
  final ValueChanged<ExplorerMember>? onSelect;
  final bool enabled;

  /// The bar shows the week of the game it marks rather than the current
  /// one: What happened reads earlier weeks, and the bar above it names the
  /// week the page is on, never another.
  final bool followSelection;

  /// Whether the bar marks a game as the one open: a game's page does; the
  /// week, where no game is open, marks none (owner 2026-10-17: "this week
  /// page lands with the tile selected which it should not as nothing is").
  final bool marks;

  /// The season calendar the bar shows, in its order, once loaded: the shell
  /// steps through it when the reader swipes the Games page.
  final ValueChanged<List<ExplorerMember>>? onLoaded;

  /// Kept for callers; the bar now shows the current week alone on every
  /// page.
  final bool forwardOnly;
  @override
  State<InnerGamesBar> createState() => _InnerGamesBarState();
}

class _InnerGamesBarState extends State<InnerGamesBar> {
  ExplorerRepository? repository;

  /// The season's calendar, read once per repository: the wait and the
  /// failure the bar shows are the read's own state.
  LoadModel<List<ExplorerMember>>? games;

  /// The catalog and the season schedule, merged into one calendar.
  Future<List<ExplorerMember>> load(ExplorerRepository repository) async {
    final catalog = await repository.catalog();
    final schedule = await repository.schedule();
    final season = SlateSchedule.season(catalog, schedule);
    if (mounted) widget.onLoaded?.call(season);
    return season;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next =
        widget.repository ??
        GameNavigationScope.maybeOf(context)?.notifier?.repository ??
        repository ??
        ExplorerRepository();
    if (next != repository) {
      repository = next;
      games?.dispose();
      games = LoadModel(({required retry}) => load(next));
    }
  }

  @override
  void dispose() {
    games?.dispose();
    super.dispose();
  }

  void open(ExplorerMember member) async {
    final action =
        widget.onSelect ?? GameNavigationScope.maybeOf(context)?.onOpen;
    if (action != null) {
      action(member);
      return;
    }
    // Outside the shell there is no game page to push: the game page is a
    // section of the shell (the translation-layer port archived the old
    // standalone Games page), so a bar with no shell opens nothing.
  }

  @override
  Widget build(BuildContext context) {
    final presentation = QuantlayPresentation.of(context);
    // The same short-window rule leaves room for reading on landscape phones.
    if (!QCompact.of(context) &&
        presentation.compact &&
        presentation.shortWindow) {
      return const SizedBox.shrink();
    }
    final shared = GameNavigationScope.maybeOf(context)?.notifier;
    final rail = ListenableBuilder(
      listenable: weekStateOverride,
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([games!, games!.load]),
        builder: (context, _) {
          final model = games!;
          if (model.failed) {
            return TextButton(
              onPressed: model.retry,
              child: const Text('Saved games unavailable · Try again'),
            );
          }
          if (model.value == null) {
            // The strip's own tiles, empty, at its height and in its frame.
            return GamesBand(
              selectedGameId: null,
              onSelect: open,
              maxWidth: QuantlayPageFormat.maxWidth,
              loading: LoadingSurface(
                label: 'Saved games',
                height: SlateRail.height(context),
                skeleton: const SlateRailPlaceholder(),
                card: false,
                onRetry: model.retry,
              ),
            );
          }
          final feed = QuantlayLiveScope.maybeOf(context);
          final scores = feed?.preview == true
              ? const <LiveScore>[]
              : feed?.scores ?? const <LiveScore>[];
          final publishedIds = widget.publishedMembers
              .map((m) => m.gameId)
              .toSet();
          final members = [
            for (final m in model.value!)
              if (!publishedIds.contains(m.gameId)) m,
            ...widget.publishedMembers,
          ];
          if (members.isEmpty) {
            // Compact: only chrome is sticky, and an empty bar is no bar.
            if (QCompact.of(context)) return const SizedBox.shrink();
            return SizedBox(
              height:
                  QCompact.ticker *
                  MediaQuery.textScalerOf(context)
                      .scale(1)
                      .clamp(1.0, double.infinity),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Next week’s games will appear when their saved forecasts are available.',
                  style: context.qlType.caption,
                ),
              ),
            );
          }
          // One week on the bar: the current one, so every game shown can
          // be opened; when it follows the selection, the marked game's.
          final selectedId = widget.selectedGameId ?? shared?.requestedGameId;
          final followed = widget.followSelection
              ? members.where((m) => m.gameId == selectedId).firstOrNull
              : null;
          final marked = widget.marks ? selectedId : null;
          // The week advances when the next one exists (the week cutover
          // board): a later slate the catalog can open replaces the published
          // week, which only the older production chain moves. The bar still
          // follows a game the reader opened, so it never cuts over mid-read.
          final latest = SlateSchedule.currentWeek(
            members,
            scores,
            DateTime.now().toUtc(),
          );
          int order(List<ExplorerMember> w) =>
              w.isEmpty ? -1 : w.first.season * 100 + w.first.week;
          final published = widget.publishedMembers;
          final week = followed != null
              ? [
                  for (final m in members)
                    if (m.season == followed.season && m.week == followed.week)
                      m,
                ]
              : published.isNotEmpty && order(published) >= order(latest)
              ? published
              : latest;
          return GamesBand(
            members: week,
            selectedGameId: marked,
            enabled: widget.enabled,
            onSelect: open,
            maxWidth: QuantlayPageFormat.maxWidth,
          );
        },
      ),
    );
    // One band at every width (owner 2026-10-13: "they all adopt the new
    // rail"): the strip between half margins above and below, with no rule
    // at its foot (owner 2026-10-16: "remove the border"); a phone keeps the
    // page margin at its sides, a wider page the page's own column.
    // The tiles' shadows take their room out of the band's own padding, so
    // the band keeps its height.
    final room = QuantlaySurfaces.of(context).tileLiftRoom;
    final band = Padding(
      padding: EdgeInsets.fromLTRB(
        QCompact.of(context) ? QCompact.margin : 0,
        QCompact.margin / 2 - room.top,
        QCompact.of(context) ? QCompact.margin : 0,
        QCompact.margin / 2 - room.bottom,
      ),
      child: QCompact.of(context) ? rail : QPageFrame(child: rail),
    );
    return band;
  }
}
