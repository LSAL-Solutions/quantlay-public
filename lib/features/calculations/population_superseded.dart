/// A population read the page no longer waits for: it moved to another
/// game before the read landed. A phone holds one population, so the read
/// stops at its next step instead of finishing for nothing. A
/// [FormatException], so the paths that read a population failing keep
/// reading this as one.
class PopulationSuperseded extends FormatException {
  const PopulationSuperseded()
    : super('The page moved to another game before its population arrived.');
}
