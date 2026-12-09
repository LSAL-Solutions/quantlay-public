import '../markets/market_contract.dart';
import 'research_build.dart';
import 'build_controller.dart';
import 'build_evaluation.dart';

/// Captured by the conversation host, never filled by model-authored owner IDs.
/// This is a typed harness seam; it does not install or impersonate a model.
class ResearchBuildTools {
  ResearchBuildTools(this.controller, ResearchBuild build)
    : owner = build.owner,
      buildId = build.id,
      revision = build.revision;
  final ResearchBuildController controller;
  final String owner, buildId;
  final int revision;
  Map<String, dynamic> get context => {
    'buildId': buildId,
    'revision': revision,
    'operations': [
      'rename',
      'add',
      'replace',
      'remove',
      'setRole',
      'duplicate',
      'evaluate',
      'compare',
      'openPaths',
    ],
  };
  void validate() {
    if (controller.owner != owner || controller.find(buildId)?.owner != owner) {
      throw const BuildConflict(
        'This conversation belongs to another workspace.',
      );
    }
    if (controller.find(buildId)?.revision != revision) {
      throw const BuildConflict(
        'This build changed. Refresh the conversation context before editing.',
      );
    }
  }

  BuildReceipt mutate({
    required String requestId,
    required BuildOperation operation,
    String? name,
    String? clauseId,
    BuildClause? clause,
    BuildClauseRole? role,
  }) {
    // The controller handles retry idempotency before checking revision, but
    // the trusted host always checks the account before dispatching a retry.
    if (controller.owner != owner) {
      throw const BuildConflict('Workspace changed.');
    }
    return controller.mutate(
      BuildMutation(
        buildId: buildId,
        owner: owner,
        expectedRevision: revision,
        idempotencyKey: requestId,
        operation: operation,
        name: name,
        clauseId: clauseId,
        clause: clause,
        role: role,
      ),
    );
  }

  Future<BuildClause> resolveOutcome(
    BuildSnapshot snapshot,
    MarketDefinition definition, {
    String? rowId,
    BuildClauseRole role = BuildClauseRole.outcome,
  }) async {
    validate();
    final population = await controller.loadPopulation(snapshot);
    validate();
    final reason = population.unavailable(definition);
    if (reason != null) throw BuildConflict(reason);
    return BuildClause(
      id: rowId ?? controller.newId('outcome'),
      snapshot: snapshot,
      definition: definition,
      role: role,
    );
  }

  BuildReceipt create(String name, String requestId) {
    validate();
    return controller.create(name: name, idempotencyKey: requestId);
  }

  BuildReceipt duplicate(String requestId) {
    if (controller.owner != owner) {
      throw const BuildConflict('Workspace changed.');
    }
    return controller.duplicate(buildId, revision, idempotencyKey: requestId);
  }

  Future<BuildEvaluation?> evaluate() {
    validate();
    return controller.evaluate(buildId, revision);
  }

  BuildComparison? compare(String otherId) {
    validate();
    return controller.compare(buildId, otherId);
  }

  List<int> openPaths() {
    validate();
    final evaluation = controller.results[buildId];
    if (evaluation?.revision != revision || evaluation?.result == null) {
      throw const BuildConflict(
        'Evaluate this revision before opening its paths.',
      );
    }
    return List.unmodifiable(evaluation!.result!.matching);
  }
}
