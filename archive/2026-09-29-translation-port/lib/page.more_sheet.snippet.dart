// Moved 2026-09-29 from lib/page.dart (_QuantlayPageState.showMore): the phone dock's More sheet.
// Its two rows became destinations in the conversation sheet's navigation row (compactTabs).
// A snippet, not a library: it does not compile on its own.

  /// The rest of the drawer: The model and Support the work.
  Future<void> showMore() => showQCompactSheet<void>(
    context,
    label: 'More',
    // As tall as its two rows, never a half-screen of empty sheet.
    fit: true,
    child: Builder(
      builder: (sheet) => Column(
        key: const ValueKey('compact-more'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const ValueKey('compact-more-6'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined, size: 22),
            title: const Text('The model'),
            selected: destination == 6,
            onTap: () {
              Navigator.pop(sheet);
              navigation.openModel(game: explorer.requestedGameId);
            },
          ),
          ListTile(
            key: const ValueKey('compact-more-5'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.favorite_outline, size: 22),
            title: const Text('Support the work'),
            selected: destination == 5,
            onTap: () {
              Navigator.pop(sheet);
              navigation.openUtility('/support');
            },
          ),
        ],
      ),
    ),
  );
