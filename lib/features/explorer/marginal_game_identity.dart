import 'explorer_bundle.dart';

/// The published matchup behind an admitted V2 reading. This supplies the
/// existing header and scene with identity, never a trajectory population.
class MarginalGameIdentity implements GameIdentity {
  const MarginalGameIdentity(this.member, {required this.predictionId});

  @override
  final ExplorerMember member;

  /// Kept separate from member.digest: the scheduled member is not saved
  /// population metadata, and must not gain population capability.
  final String predictionId;

  @override
  String get home => member.home;
  @override
  String get away => member.away;
  @override
  String get homeCode => member.homeCode;
  @override
  String get awayCode => member.awayCode;
  @override
  int get week => member.week;
  @override
  int get season => member.season;

  /// The scheduled identity's time, not a claimed model computation time.
  @override
  DateTime get issueAt => member.issueAt;
  @override
  String get snapshotKey => 'marginal:${member.gameId}:$predictionId';
}
