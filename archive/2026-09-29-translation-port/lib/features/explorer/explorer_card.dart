import '../loading/loading_surface.dart';
import '../../layout/page_format.dart';
import '../../layout/game_fan_layout.dart';
import '../../widgets/chart_card.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../homepage/returning_home.dart';
import '../homepage/featured_game.dart';
import '../homepage/calibrated_gap.dart';
import '../homepage/home_analysis.dart';
import 'explorer_motion.dart';
import '../briefing/briefing_item.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';

class ExplorerLeadCard extends StatefulWidget {
  const ExplorerLeadCard({
    super.key,
    required this.controller,
    this.active = true,
    this.briefingRepository,
    this.onOpenGame,
    this.belowHero,
    this.afterHero,
    this.showHero = true,
    this.weekEyebrow = '',
    this.selectionFromPublication = false,
  });
  final bool selectionFromPublication;
  final Widget? afterHero;
  final bool showHero;
  final String weekEyebrow;
  final BriefingRepository? briefingRepository;
  final Future<void> Function(ExplorerMember, BriefingItem?)? onOpenGame;
  final bool active;
  final Widget? belowHero;
  final ExplorerController controller;
  @override
  State<ExplorerLeadCard> createState() => _ExplorerLeadCardState();
}

class _ExplorerLeadCardState extends State<ExplorerLeadCard> {
  bool routeOpen = false;
  List<BriefingItem> stories = const [];
  FeaturedGame? featured;
  CalibratedGapSlate? gapSlate;
  bool gapFailed = false;
  Timer? gapExpiry;
  int observedQuestionCount = 0;
  void questionChanged() {
    final count = widget.controller.userQuestionCount;
    if (count == observedQuestionCount) return;
    observedQuestionCount = count;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(questionChanged);
    (widget.briefingRepository ??
            BriefingRepository(assets: widget.controller.repository.assets))
        .load()
        .then((value) {
          if (mounted) setState(() => stories = value);
        })
        .catchError((Object _) {});
    loadSelection();
  }

  int seenDataRevision = -1;
  @override
  void didUpdateWidget(covariant ExplorerLeadCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new controller takes the listener; the one handed back is let go.
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(questionChanged);
      widget.controller.addListener(questionChanged);
    }
    final revision = widget.controller.repository.dataRevision;
    if (seenDataRevision == revision) return;
    seenDataRevision = revision;
    (widget.briefingRepository ??
            BriefingRepository(assets: widget.controller.repository.assets))
        .load()
        .then((value) {
          if (mounted && seenDataRevision == revision) {
            setState(() => stories = value);
          }
        })
        .catchError((Object _) {});
  }

  Future<void> loadSelection() async {
    // Current weeks are selected by the registered 22-player ranking.
    // The archive's calibrated-gap fallback must not replace that selection.
    if (widget.selectionFromPublication) return;
    final controller = widget.controller;
    final initialGame = controller.bundle?.member.gameId ?? leadGameId;
    final initialQuestions = controller.userQuestionCount;
    final initialRevision = controller.selectionRevision;
    final home = HomepageRepository(assets: controller.repository.assets);
    final results = await Future.wait<Object?>([
      loadFeaturedGame(
        home,
        controller.repository,
      ).catchError((Object _) => null),
      loadCalibratedGapSlate(
        home,
        controller.repository,
      ).catchError((Object _) {
        gapFailed = true;
        return null;
      }),
    ]);
    if (!mounted) return;
    setState(() {
      featured = results[0] as FeaturedGame?;
      gapSlate = results[1] as CalibratedGapSlate?;
    });
    final slate = gapSlate;
    controller.acceptGapSlate(slate);
    if (slate != null && !slate.isMock && slate.currentAt(DateTime.now())) {
      gapExpiry = Timer(slate.validUntil.difference(DateTime.now()), () {
        if (mounted) setState(() {});
      });
    }
    final selected = slate?.currentAt(DateTime.now()) == true
        ? slate!.winner?.bundle
        : null;
    final next = selected ?? featured?.current;
    // An asynchronous shortlist must never replace a game or question the
    // reader has already chosen while its evidence was loading.
    if (next != null &&
        !routeOpen &&
        !controller.loading &&
        controller.userQuestionCount == initialQuestions &&
        controller.selectionRevision == initialRevision &&
        !controller.market.hasApplied &&
        !controller.market.dirty &&
        controller.bundle?.member.gameId == initialGame &&
        controller.question == ExplorerQuestion.all) {
      if (controller.bundle?.snapshotKey != next.snapshotKey) {
        await controller.load(
          next.member.gameId,
          expectedDigest: next.member.digest,
        );
      }
      await controller.selectDefaultGap();
    }
  }

  @override
  void dispose() {
    gapExpiry?.cancel();
    widget.controller.removeListener(questionChanged);
    super.dispose();
  }

  Future<void> open(ExplorerMember member, BriefingItem? story) async {
    if (story != null && !story.snapshot.matches(member)) {
      throw const FormatException('Snapshot mismatch.');
    }
    if (widget.controller.cardIdentity?.member.digest != member.digest) {
      await widget.controller.load(
        member.gameId,
        expectedDigest: member.digest,
      );
    }
    if (!mounted) return;
    if (widget.controller.cardIdentity?.member.digest != member.digest) {
      throw const FormatException('Saved version unavailable.');
    }
    if (widget.onOpenGame != null) {
      await widget.onOpenGame!(member, story);
      return;
    }
    // Outside the shell there is no game page to push (the old standalone
    // Games page is archived): the shell's onOpenGame opens the game.
  }

  @override
  Widget build(BuildContext context) => CoordinatedExplorer(
    controller: widget.controller,
    detailOpen: false,
    child: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final controller = widget.controller;
          // No edges of its own: the page frame sets the site's inset, so the
          // title and cards sit where every other page puts theirs.
          return ReturningHome(
              controller: controller,
              featured: featured,
              gapSlate: gapSlate,
              gapFailed: gapFailed,
              belowHero: widget.belowHero,
              afterHero: widget.afterHero,
              showHero: widget.showHero,
              weekEyebrow: widget.weekEyebrow,
              onExploreGame: (member) => open(
                member,
                stories.where((s) => s.snapshot.matches(member)).firstOrNull,
              ),
              stories: stories,
              active: widget.active && !routeOpen,
              onExplore: () {
                final member = controller.cardIdentity?.member;
                if (member == null) return;
                open(
                  member,
                  stories.where((s) => s.snapshot.matches(member)).firstOrNull,
                );
              },
          );
        },
      ),
    ),
  );
}

class ExplorerLoadState extends StatelessWidget {
  const ExplorerLoadState({
    super.key,
    required this.controller,
    this.hero = false,
  });
  final ExplorerController controller;
  final bool hero;
  @override
  Widget build(BuildContext context) {
    final fit = QuantlayPageFormat.of(context);
    if (hero) {
      return LoadingSurface(
        label: 'Saved game',
        height: MediaQuery.sizeOf(context).width < 760
            ? 730
            : fit.plotHeight + 346,
        layout: SkeletonLayout.hero,
        error: controller.error,
        onRetry: controller.retry,
      );
    }
    return QChartCard(
      key: const ValueKey('game-loading-card'),
      joinsScene: true,
      fitViewport: MediaQuery.sizeOf(context).width >= 760,
      footer: const SizedBox(height: 48),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final layout = GameFanLayout.of(context, bounds.maxWidth);
          return LoadingSurface(
            label: 'Saved game',
            height: layout.height,
            fanLayout: layout,
            layout: SkeletonLayout.gameField,
            error: controller.error,
            onRetry: controller.retry,
          );
        },
      ),
    );
  }
}
