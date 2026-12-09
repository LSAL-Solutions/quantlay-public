/// A link that opens the Desk with a question, for a demo or a share:
///
///   /games?game=<id>&ask=<question>         the Desk opens on the game with
///                                            the question in its composer
///   /games?game=<id>&ask=<question>&send=1  … and sends it
///
/// The question leaves the address before the Desk opens, so a reload or
/// Back does not ask again. A sent question is the reader's own ask, like
/// any other.
class DeskLink {
  const DeskLink(this.question, {required this.send, required this.cleaned});

  /// The longest question a link may carry; the rest is dropped.
  static const maxLength = 500;

  final String question;
  final bool send;

  /// The address without `ask` and `send`, on the Games page when the link
  /// named the front door (the Desk opens over a game).
  final Uri cleaned;

  /// The link in [current] (the router's address), or else in [initial] (the
  /// address the page loaded with); null when neither carries a question.
  static DeskLink? from(Uri current, Uri initial) {
    final source = current.queryParameters.containsKey('ask')
        ? current
        : initial.queryParameters.containsKey('ask')
        ? initial
        : null;
    if (source == null) return null;
    final asked = (source.queryParameters['ask'] ?? '').trim();
    if (asked.isEmpty) return null;
    final question = asked.length > maxLength
        ? asked.substring(0, maxLength)
        : asked;
    final rest = {
      for (final e in source.queryParameters.entries)
        if (e.key != 'ask' && e.key != 'send') e.key: e.value,
    };
    final front = source.path.isEmpty || source.path == '/';
    return DeskLink(
      question,
      send: source.queryParameters['send'] == '1',
      cleaned: Uri(
        path: front ? '/games' : source.path,
        queryParameters: rest.isEmpty ? null : rest,
      ),
    );
  }
}
