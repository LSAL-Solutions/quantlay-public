/// Where a settled final landed in what was saved, in the words every
/// settled game in the week uses.
enum Placement {
  middleHalf('inside the middle half'),
  towardEdge('toward the outer quarter'),
  outside('outside nine in ten');

  const Placement(this.words);
  final String words;

  /// The placement from the saved margin's quantiles alone.
  static Placement within(MarginBands b, num margin) =>
      margin >= b.q25 && margin <= b.q75
      ? middleHalf
      : margin < b.q05 || margin > b.q95
      ? outside
      : towardEdge;
}

/// The quantiles of a saved margin (home minus away) a placement reads: the
/// 5th, 25th, 75th and 95th. Four numbers stand in for the distribution they
/// came from.
typedef MarginBands = ({double q05, double q25, double q75, double q95});
