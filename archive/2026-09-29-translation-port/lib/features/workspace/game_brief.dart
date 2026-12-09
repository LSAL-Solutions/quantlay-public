import '../../layout/compact_layout.dart';
import '../../layout/adaptation.dart';
import '../players/player_controller.dart';
import '../matchup_signature/matchup_signature.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/edge_transition.dart';
import '../../widgets/scroll_field.dart';
import '../../widgets/player_portrait.dart';
import '../../widgets/team_identity_mark.dart';
import 'attack_evidence.dart';

enum GameBriefMode { market, attack, path, matchup, player, players, questions }

/// One game-bound evidence surface. Dismissal never clears filters or drafts.
class GameBriefController extends ChangeNotifier {
  String? snapshotKey;
  bool open = false;
  GameBriefMode mode = GameBriefMode.market;
  final List<GameBriefMode> _back = [];
  int marketTab = 0;
  int? pathOrdinal;
  AttackEvidence? attack;
  MatchupEvidence? matchup;
  PlayerAnalysisController? player;
  String playerSearch = '';
  double playerListOffset = 0;

  /// The sheet's sort: by position unless the reader asks for the gap.
  bool playerSortByGap = false;
  void showPlayers() {
    if (mode == GameBriefMode.player && open) {
      _back.removeWhere(
        (m) => m == GameBriefMode.players || m == GameBriefMode.player,
      );
      mode = GameBriefMode.players;
      notifyListeners();
    } else {
      _show(GameBriefMode.players);
    }
  }

  // Retain recent tabs and reading anchors, with a fixed per-snapshot budget.
  static const retainedPlayers = 8;
  final Map<String, PlayerAnalysisController> players = {};
  Object? _playerLayer;
  void playerLayerChanged() {
    final layer = (
      player?.editing,
      player?.selectedBin != null,
      player?.expanded,
    );
    if (layer == _playerLayer) return;
    _playerLayer = layer;
    if (open && mode == GameBriefMode.player) notifyListeners();
  }

  void showPlayer(PlayerAnalysisController value) {
    if (value.facts.bundle.snapshotKey != snapshotKey) return;
    player?.removeListener(playerLayerChanged);
    player = value;
    _playerLayer = (value.editing, value.selectedBin != null, value.expanded);
    value.addListener(playerLayerChanged);
    final key = '${value.player.id}:${value.player.teamCode}';
    players.remove(key);
    players[key] = value;
    while (players.length > retainedPlayers) {
      players.remove(players.keys.first)!.dispose();
    }
    _show(GameBriefMode.player);
  }

  bool playerEscape() {
    final p = player;
    if (mode != GameBriefMode.player || p == null) return false;
    if (p.selectedBin != null) {
      p.inspect(null);
      return true;
    }
    if (p.editing) {
      p.cancel();
      return true;
    }
    return false;
  }

  void clearPlayers() {
    player?.removeListener(playerLayerChanged);
    for (final p in players.values) {
      p.dispose();
    }
    players.clear();
    player = null;
  }

  @override
  void dispose() {
    clearPlayers();
    super.dispose();
  }

  bool get canGoBack => _back.isNotEmpty;
  bool get canReturnToAttack => _back.lastOrNull == GameBriefMode.attack;
  String get backLabel => switch (_back.lastOrNull) {
    GameBriefMode.player => 'Back to player analysis',
    GameBriefMode.players => 'Back to all players',
    GameBriefMode.questions => 'Back to all questions',
    GameBriefMode.matchup => 'Back to matchup brief',
    GameBriefMode.attack => 'Back to attack brief',
    GameBriefMode.path => 'Back to simulated game',
    _ => 'Back to market readout',
  };
  void bind(String? key) {
    if (key == snapshotKey) return;
    snapshotKey = key;
    open = false;
    _back.clear();
    clearPlayers();
    playerSearch = '';
    playerListOffset = 0;
    playerSortByGap = false;
    marketTab = 0;
    attack = null;
    matchup = null;
    pathOrdinal = null;
    notifyListeners();
  }

  void _show(GameBriefMode next) {
    if (open && mode != next) {
      _back.remove(next);
      _back.add(mode);
    } else if (!open) {
      _back.clear();
    }
    if (next == GameBriefMode.player &&
        _back.lastOrNull != GameBriefMode.players) {
      _back.remove(GameBriefMode.players);
      _back.add(GameBriefMode.players);
    }
    mode = next;
    open = true;
    notifyListeners();
  }

  void showMatchup(MatchupEvidence evidence) {
    if (evidence.snapshotKey != snapshotKey) return;
    matchup = evidence;
    _show(GameBriefMode.matchup);
  }

  void showMarket() => _show(GameBriefMode.market);
  void showQuestions() => _show(GameBriefMode.questions);
  void showPath(int ordinal) {
    pathOrdinal = ordinal;
    _show(GameBriefMode.path);
  }

  void showAttack(AttackEvidence evidence) {
    if (evidence.snapshotKey != snapshotKey) return;
    attack = evidence;
    _show(GameBriefMode.attack);
  }

  void updateAttack(AttackEvidence evidence) {
    if (evidence.snapshotKey == snapshotKey) attack = evidence;
  }

  void back() {
    if (_back.isEmpty) return;
    mode = _back.removeLast();
    notifyListeners();
  }

  void tab(int value) {
    marketTab = value;
    notifyListeners();
  }

  void close() {
    if (!open) return;
    open = false;
    notifyListeners();
  }
}

/// Keeps an exiting sheet mounted until its edge transition finishes. Modal
/// presentations supply their route animation, so the same panel never animates
/// once in the route and a second time in its contents.
class GameBriefPresence extends StatefulWidget {
  const GameBriefPresence({
    super.key,
    required this.open,
    required this.builder,
    this.routeAnimation,
  });
  final bool open;
  final Widget Function(Animation<double>) builder;
  final Animation<double>? routeAnimation;
  @override
  State<GameBriefPresence> createState() => _GameBriefPresenceState();
}

class _GameBriefPresenceState extends State<GameBriefPresence>
    with SingleTickerProviderStateMixin {
  late final entrance = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  Widget? retained;
  bool initialized = false;
  CurvedAnimation? routeCurve;
  Animation<double> get progress => routeCurve ?? entrance;
  void configureRoute() {
    routeCurve?.dispose();
    routeCurve = widget.routeAnimation == null
        ? null
        : CurvedAnimation(
            parent: widget.routeAnimation!,
            curve: QuantlayMotion.enterCurve,
            reverseCurve: QuantlayMotion.exitCurve,
          );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      initialized = true;
      configureRoute();
      move();
    }
  }

  @override
  void didUpdateWidget(GameBriefPresence old) {
    super.didUpdateWidget(old);
    if (old.routeAnimation != widget.routeAnimation) configureRoute();
    if (old.open != widget.open) move();
  }

  void move() {
    if (widget.routeAnimation != null) return;
    entrance.animateTo(
      widget.open ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? QuantlayMotion.reducedDuration
          : widget.open
          ? QuantlayMotion.enterDuration
          : QuantlayMotion.exitDuration,
      curve: widget.open ? QuantlayMotion.enterCurve : QuantlayMotion.exitCurve,
    );
  }

  @override
  void dispose() {
    routeCurve?.dispose();
    entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.open) retained = widget.builder(progress);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        if (!widget.open && progress.value == 0) {
          retained = null;
          return const SizedBox.shrink();
        }
        return ExcludeSemantics(
          excluding: !widget.open,
          child: ExcludeFocus(
            excluding: !widget.open,
            child: IgnorePointer(ignoring: !widget.open, child: retained),
          ),
        );
      },
    );
  }
}

class GameBriefSheet extends StatelessWidget {
  const GameBriefSheet({
    super.key,
    required this.controller,
    required this.title,
    required this.child,
    required this.onClose,
    required this.onEdit,
    required this.onMarket,
    this.focusNode,
    this.panelKey,
    this.showScrim = true,
    this.animation = const AlwaysStoppedAnimation(1),
  });
  final GameBriefController controller;
  final String title;
  final Widget child;
  final VoidCallback onClose, onEdit, onMarket;
  final FocusScopeNode? focusNode;
  final Key? panelKey;
  final bool showScrim;
  final Animation<double> animation;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final layout = QuantlayPresentation.of(context, bounds);
      final wide = !QCompact.of(context) && !layout.focusedDetail;
      final isPlayer = controller.mode == GameBriefMode.player;
      final isPlayers = controller.mode == GameBriefMode.players;
      final isQuestions = controller.mode == GameBriefMode.questions;
      final reader = QuantlayReaderTheme.of(context);
      // Every brief is the site's one side sheet: the reader's sheet width
      // on the trailing edge, wider only for a player opened out.
      final width = !wide
          ? bounds.maxWidth
          : (isPlayer && controller.player?.expanded == true
                    ? reader.expandedWidth
                    : reader.sheetWidth)
                .clamp(0.0, bounds.maxWidth);
      final height = bounds.maxHeight;
      return AnimatedBuilder(
        animation: animation,
        builder: (context, panel) => Stack(
          children: [
            // The page remains a scroll surface: an outside vertical gesture
            // closes the sheet without swallowing the gesture or changing data.
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  key: const ValueKey('game-brief-scrim'),
                  color: context.qlScheme.scrim.withValues(
                    alpha: showScrim
                        ? reader.scrimOpacity * animation.value
                        : 0,
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: context.qlMotion,
              curve: Curves.easeOutCubic,
              right: 0,
              bottom: MediaQuery.viewInsetsOf(context).bottom,
              width: width,
              height: (height - MediaQuery.viewInsetsOf(context).bottom).clamp(
                0.0,
                height,
              ),
              child: QuantlayEdgeTransition(
                axis: QCompact.of(context) ? Axis.vertical : Axis.horizontal,
                animation: animation,
                child: panel!,
              ),
            ),
          ],
        ),
        child: FocusScope(
          key: panelKey,
          node: focusNode,
          autofocus: true,
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                if (!controller.playerEscape()) onClose();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: '${controller.mode.name} brief',
              child: Material(
                key: const ValueKey('game-brief-sheet'),
                elevation: 4,
                color: QuantlaySurfaces.of(context).sheet,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(wide ? reader.leadingCorner : 0),
                  ),
                ),
                child: SafeArea(
                  top: !wide,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isPlayer)
                        _PlayerSheetHeader(
                          controller: controller,
                          onClose: onClose,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 8, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 6,
                            children: [
                              Row(
                                children: [
                                  if (controller.canGoBack)
                                    IconButton(
                                      tooltip: controller.backLabel,
                                      onPressed: controller.back,
                                      icon: const Icon(Icons.arrow_back),
                                    ),
                                  Expanded(
                                    child: Text(switch (controller.mode) {
                                      GameBriefMode.player => 'PLAYER ANALYSIS',
                                      GameBriefMode.players => 'PLAYERS',
                                      GameBriefMode.questions =>
                                        'ALL QUESTIONS',
                                      GameBriefMode.matchup => 'MATCHUP BRIEF',
                                      GameBriefMode.market => 'MARKET READOUT',
                                      GameBriefMode.attack => 'ATTACK BRIEF',
                                      GameBriefMode.path => 'SIMULATED GAME',
                                    }, style: context.qlText.labelSmall),
                                  ),
                                  if (isPlayer) ...[
                                    IconButton(
                                      tooltip: 'Player sources',
                                      onPressed: controller.player?.showSources,
                                      icon: const Icon(Icons.info_outline),
                                    ),
                                    if (wide)
                                      IconButton(
                                        tooltip:
                                            controller.player?.expanded == true
                                            ? 'Collapse analysis'
                                            : 'Expand analysis',
                                        onPressed:
                                            controller.player?.toggleExpand,
                                        icon: Icon(
                                          controller.player?.expanded == true
                                              ? Icons.close_fullscreen
                                              : Icons.open_in_full,
                                        ),
                                      ),
                                  ],
                                  if (controller.mode == GameBriefMode.market)
                                    TextButton(
                                      onPressed: onEdit,
                                      child: const Text('Edit'),
                                    )
                                  else if (!isPlayer &&
                                      !isPlayers &&
                                      !isQuestions)
                                    IconButton(
                                      tooltip: 'Market readout',
                                      onPressed: onMarket,
                                      icon: const Icon(Icons.query_stats),
                                    ),
                                  IconButton(
                                    tooltip: isPlayer || isPlayers
                                        ? 'Close player details'
                                        : 'Close brief',
                                    onPressed: onClose,
                                    icon: const Icon(Icons.close),
                                  ),
                                ],
                              ),
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  maxLines: isPlayer ? 2 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: isPlayer
                                      ? context.qlText.headlineMedium
                                      : context.qlText.titleLarge,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 1),
                      Expanded(
                        child: QScrollPolicy(
                          kind: QScrollKind.sheet,
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PlayerSheetHeader extends StatelessWidget {
  const _PlayerSheetHeader({required this.controller, required this.onClose});
  final GameBriefController controller;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final c = controller.player!;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final share = c.history?.lineage['current']['committeeShare'] as num?;
        return Padding(
          padding: context.qlSpacing.cardPadding,
          child: Row(
            children: [
              if (controller.canGoBack)
                IconButton(
                  tooltip: controller.backLabel,
                  onPressed: controller.back,
                  icon: const Icon(Icons.arrow_back),
                ),
              QTeamAvatar(
                teamCode: c.player.teamCode,
                size: 44,
                child: switch (c.player.image?['path']) {
                  final String image => Image.asset(
                    image,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => Text(
                      PlayerPortrait.initials(c.player.name),
                      style: context.qlType.metadata,
                    ),
                  ),
                  _ => Text(
                    PlayerPortrait.initials(c.player.name),
                    style: context.qlType.metadata,
                  ),
                },
              ),
              SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        c.player.name,
                        style: context.qlType.headline,
                      ),
                    ),
                    Text(
                      '${c.player.teamCode} · ${c.player.position ?? 'Player'}${share == null ? '' : ' · ${(share * 100).round()}% target allocation'}',
                      style: context.qlType.metadata,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close player details',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        );
      },
    );
  }
}
