// The site search's wiring in lib/page.dart (archived 2026-09-29, README section 14).
// A snippet, not a library.

  /// The site's search, grown out of the top bar's mark at [from]: every
  /// saved game, and the newest published week's readings for its players
  /// and props, read when it opens.
  late final void Function(Rect from) openSearch = (from) => showQuantlaySearch(
    context,
    from: from,
    sources: QuantlaySearchSources(
      games: () async => catalogMembers ?? await explorer.repository.catalog(),
      readings: () async {
        final ids = await model.readings.published();
        if (ids.isEmpty) return const <GameReading>[];
        String week(String id) => id.substring(0, 7);
        final newest = ids.map(week).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
        final read = await Future.wait([
          for (final id in ids)
            if (week(id) == newest)
              model.readings.load(id).then<GameReading?>((r) => r, onError: (_) => null),
        ]);
        return [for (final r in read) ?r];
      },
    ),
    onGame: openGameId,
    onProp: (gameId, propId) {
      openGameId(gameId);
      openPropOn(gameId, propId);
    },
  );

  /// Opens [propId] on the Props tab once the page is on [gameId]: a game
  /// change clears the open prop, so the prop waits for its game.
  void openPropOn(String gameId, String propId) {
    final m = model.gameReading;
    void apply() {
      m.show(GameTab.props);
      m.openProp(propId);
    }

    if (m.gameId == gameId) {
      apply();
      return;
    }
    late final VoidCallback once;
    once = () {
      if (m.gameId != gameId) return;
      m.removeListener(once);
      apply();
    };
    m.addListener(once);
  }

// initState:
    // The top bar's search mark searches the site (after the frame: the top
    // bar listens and may already have built).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) QuantlaySearchHook.open.value = openSearch;
    });

// dispose:
    final search = openSearch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (QuantlaySearchHook.open.value == search) {
        QuantlaySearchHook.open.value = null;
      }
    });

// quantlay_header.dart, the mark while the hook was set:
                          // The week's search, a mark like its neighbours at
                          // the same step, while there is a week to search.
                          // The site's search (games, players, props) grown out
                          // of this mark; the week's own finder where the shell
                          // has not set one.
                          ValueListenableBuilder<void Function(Rect)?>(
                            valueListenable: QuantlaySearchHook.open,
                            builder: (context, search, _) =>
                                ValueListenableBuilder<VoidCallback?>(
                                  valueListenable: QCompactFinder.open,
                                  builder: (context, find, _) =>
                                      search == null && find == null
                                      ? const SizedBox.shrink()
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SizedBox(width: QCompact.gap),
                                            SizedBox.square(
                                              dimension: QCompact.touch,
                                              child: Builder(
                                                builder: (mark) => IconButton(
                                                  key: const ValueKey(
                                                    'header-search',
                                                  ),
                                                  tooltip: search != null
                                                      ? 'Search games, players and props'
                                                      : 'Find a team or a player',
                                                  style:
                                                      QuantlayComponentThemes.navigationIcon(
                                                        context,
                                                      ),
                                                  onPressed: () {
                                                    if (search == null) {
                                                      find!();
                                                      return;
                                                    }
                                                    final box =
                                                        mark.findRenderObject()
                                                            as RenderBox;
                                                    search(
                                                      box.localToGlobal(
                                                            Offset.zero,
                                                          ) &
                                                          box.size,
                                                    );
                                                  },
                                                  icon: const Icon(Icons.search),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                          ),

// lib/layout/compact_layout.dart:
/// The site's search, for the top bar's search mark: the shell sets how it
/// opens, given the mark's own rectangle (global) for the search view to
/// grow out of. While it is set, the mark searches games, players and props
/// rather than only the week.
abstract final class QuantlaySearchHook {
  static final open = ValueNotifier<void Function(Rect from)?>(null);
}

