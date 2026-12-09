import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/platform/stateblock_view.dart';

import 'support/explorer_fixture.dart';

ViewRequestScope scope() => ViewRequestScope(
  tenantRef: 'tenant:1',
  principalRef: 'principal:1',
  workspaceRef: 'workspace:1',
  authenticationRef: 'auth:1',
);

ResourceMetadata resource({
  String path = '/one.refs.json',
  ResourceKind kind = ResourceKind.session,
  int generation = 1,
}) => ResourceMetadata(
  path: path,
  resourceRef: 'resource:1',
  contentGeneration: generation,
  kind: kind,
  tier: ResourceTier.cold,
  restoreClass: RestoreClass.unavailable,
);

/// A metadata-only fixture, explicitly not a native service.
class Catalog implements ScopedWorldViewPort {
  Catalog(this.expected);
  final ViewRequestScope expected;
  final calls = <String>[];
  bool revoked = false, more = false;
  List<ResourceMetadata> entries = [resource()];
  String? overridePath, overrideView;

  void authorize(ViewRequestScope s) {
    if (revoked || s != expected)
      throw const ViewRefusal('OWNER_SCOPE_REFUSED');
  }

  @override
  Future<ReferenceManifest> describeManifest({
    required ViewRequestScope scope,
    required String viewRef,
    required String path,
  }) async {
    authorize(scope);
    calls.add('describe:$path');
    if (path != '/one.refs.json') {
      throw const ViewRefusal('OWNER_RESOURCE_REFUSED');
    }
    return ReferenceManifest(
      scope: scope,
      viewRef: overrideView ?? viewRef,
      resource: entries.first,
      descriptorRef: 'descriptor:1',
      receiptRef: 'receipt:1',
    );
  }

  @override
  Future<MetadataPage> listMetadata({
    required ViewRequestScope scope,
    required String viewRef,
    required String path,
    required String? pattern,
    required String? cursorRef,
    required int limit,
    required int maxMetadataBytes,
  }) async {
    authorize(scope);
    calls.add('list:$path');
    return MetadataPage(
      scope: scope,
      viewRef: viewRef,
      path: overridePath ?? path,
      pattern: pattern,
      cursorRef: cursorRef,
      entries: entries,
      nextCursorRef: more ? 'cursor:next' : null,
      receiptRef: 'receipt:1',
    );
  }

  /// A payload read would be a contract violation, not a feature.
  Never readPayload() => fail('metadata operations must not load payloads');
}

StateBlockViewBackend backend(
  Catalog port, {
  int bytes = 65536,
  int page = 64,
}) => StateBlockViewBackend(
  port: port,
  viewRef: 'view:1',
  scope: port.expected,
  pageLimit: page,
  maxMetadataBytes: bytes,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a manifest is a declared document and never carries its scope',
    () async {
      final port = Catalog(scope());
      final view = backend(port);
      final manifest = await view.read('/one.refs.json');
      final document = manifest.toDocument();
      expect(document['schema_version'], 'stateblock.reference-manifest.v1');
      expect(document['resource']['resource_ref'], 'resource:1');
      expect(document['resource']['resume_available'], isFalse);
      expect(document.containsKey('scope'), isFalse);
      expect(jsonEncode(document), isNot(contains('auth:1')));
      // Only explicit reference manifests are readable, and a refused path is
      // never turned into a lookup.
      await expectLater(
        view.read('/source.py'),
        throwsA(
          isA<ViewRefusal>().having(
            (e) => e.reasonCode,
            'reason',
            'REFERENCE_MANIFEST_PATH_REQUIRED',
          ),
        ),
      );
      expect(port.calls, ['describe:/one.refs.json']);
    },
  );

  test('without a port every operation is denied', () async {
    final view = StateBlockViewBackend();
    expect(view.admitted, isFalse);
    await expectLater(
      view.read('/one.refs.json'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_OPERATION_NOT_ADMITTED',
        ),
      ),
    );
    await expectLater(view.listPage('/'), throwsA(isA<ViewRefusal>()));
    for (final operation in <void Function()>[
      () => view.write('/a.refs.json', 'x'),
      () => view.edit('/a.refs.json', 'x', 'y'),
      () => view.delete('/a.refs.json'),
      () => view.grep('x', path: '/'),
      () => view.upload(const ['/a']),
      () => view.download(const ['/a']),
    ]) {
      expect(
        operation,
        throwsA(
          isA<ViewRefusal>().having(
            (e) => e.reasonCode,
            'reason',
            'VIEW_OPERATION_NOT_ADMITTED',
          ),
        ),
      );
    }
  });

  test('bodies, mutations and exports refuse even with a port', () {
    final view = backend(Catalog(scope()));
    expect(() => view.write('/a.refs.json', 'x'), throwsA(isA<ViewRefusal>()));
    expect(() => view.grep('secret'), throwsA(isA<ViewRefusal>()));
    expect(
      () => view.download(const ['/a.refs.json']),
      throwsA(isA<ViewRefusal>()),
    );
  });

  test('a listing stays inside one directory, without repeats', () async {
    final port = Catalog(scope());
    final view = backend(port);
    port.entries = [
      resource(path: '/turns/a.refs.json'),
      resource(path: '/turns/b.refs.json'),
    ];
    final page = await view.listPage('/turns/');
    expect(page.entries.map((e) => e.path), [
      '/turns/a.refs.json',
      '/turns/b.refs.json',
    ]);
    expect(page.receiptRef, 'receipt:1');
    // A nested entry, an entry outside the directory and a repeat all refuse.
    for (final bad in [
      [resource(path: '/turns/deep/a.refs.json')],
      [resource(path: '/elsewhere/a.refs.json')],
      [
        resource(path: '/turns/a.refs.json'),
        resource(path: '/turns/a.refs.json'),
      ],
    ]) {
      port.entries = bad;
      await expectLater(
        view.listPage('/turns/'),
        throwsA(
          isA<ViewRefusal>().having(
            (e) => e.reasonCode,
            'reason',
            'INVALID_VIEW_METADATA',
          ),
        ),
      );
    }
  });

  test('a page that does not advance its cursor refuses', () async {
    final port = Catalog(scope())..more = true;
    final view = backend(port);
    port.entries = [resource(path: '/turns/a.refs.json')];
    final page = await view.listPage('/turns/');
    expect(page.nextCursorRef, 'cursor:next');
    await expectLater(
      view.listPage('/turns/', cursorRef: 'cursor:next'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'INVALID_VIEW_CURSOR',
        ),
      ),
    );
  });

  test('owner binding is checked on the way back, not assumed', () async {
    final port = Catalog(scope());
    final view = backend(port);
    port.entries = [resource(path: '/turns/a.refs.json')];
    port.overridePath = '/somewhere/';
    await expectLater(
      view.listPage('/turns/'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_OWNER_BINDING_MISMATCH',
        ),
      ),
    );
    port.overridePath = null;
    port.overrideView = 'view:other';
    port.entries = [resource()];
    await expectLater(
      view.read('/one.refs.json'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_OWNER_BINDING_MISMATCH',
        ),
      ),
    );
    // A revoked scope refuses at the owner, before any lookup.
    port.overrideView = null;
    port.revoked = true;
    await expectLater(
      view.read('/one.refs.json'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'OWNER_SCOPE_REFUSED',
        ),
      ),
    );
  });

  test('metadata stays inside its byte budget', () async {
    final port = Catalog(scope());
    final view = backend(port, bytes: 1024);
    port.entries = [
      for (var i = 0; i < 40; i++)
        resource(path: '/turns/${'long-name-$i' * 4}.refs.json'),
    ];
    await expectLater(
      view.listPage('/turns/'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_METADATA_LIMIT_EXCEEDED',
        ),
      ),
    );
  });

  test(
    'paths, patterns and references are checked before anything is asked',
    () {
      for (final bad in [
        'relative',
        '/has//double',
        '/a/../b',
        '/q?x',
        '/sp ace',
      ]) {
        expect(
          () => canonicalViewPath(bad),
          throwsA(
            isA<ViewRefusal>().having(
              (e) => e.reasonCode,
              'reason',
              'INVALID_VIEW_PATH',
            ),
          ),
          reason: bad,
        );
      }
      expect(canonicalViewPath('/turns/a.refs.json'), '/turns/a.refs.json');
      for (final bad in ['', 'a/b', 'a?b', '..', 'x' * 129]) {
        expect(
          () => canonicalMetadataPattern(bad),
          throwsA(isA<ViewRefusal>()),
          reason: bad,
        );
      }
      expect(canonicalMetadataPattern('*.refs.json'), '*.refs.json');
      expect(canonicalMetadataPattern(null), isNull);
      expect(() => requireRef('', 'x'), throwsA(isA<ViewRefusal>()));
      expect(() => requireRef('has space', 'x'), throwsA(isA<ViewRefusal>()));
      // A declared kind must match its path.
      expect(
        () => resource(path: '/turns/body.json'),
        throwsA(isA<ViewRefusal>()),
      );
      expect(
        () => resource(path: '/turns/', kind: ResourceKind.directory),
        returnsNormally,
      );
    },
  );

  test('route configuration is versioned, bounded and disjoint', () {
    final config = VirtualBackendConfig.parse(
      jsonEncode({
        'schema_version': 'stateblock.virtual-backend.v1',
        'routes': [
          {'prefix': '/sessions/', 'view_ref': 'view:sessions'},
          {'prefix': '/receipts/', 'view_ref': 'view:receipts'},
        ],
        'page_limit': 64,
        'max_metadata_bytes': 65536,
      }),
    );
    expect(config.routes, hasLength(2));
    expect(config.pageLimit, 64);
    for (final bad in [
      {'schema_version': 'other', 'routes': []},
      {'schema_version': VirtualBackendConfig.schema, 'routes': []},
      {
        'schema_version': VirtualBackendConfig.schema,
        'routes': [
          {'prefix': '/a/', 'view_ref': 'view:1'},
          {'prefix': '/a/b/', 'view_ref': 'view:2'},
        ],
      },
      {
        'schema_version': VirtualBackendConfig.schema,
        'routes': [
          {'prefix': '/', 'view_ref': 'view:1'},
        ],
      },
      {
        'schema_version': VirtualBackendConfig.schema,
        'routes': [
          {'prefix': '/a/', 'view_ref': 'view:1'},
        ],
        'page_limit': 0,
      },
    ]) {
      expect(
        () => VirtualBackendConfig.parse(jsonEncode(bad)),
        throwsA(isA<ViewRefusal>()),
        reason: jsonEncode(bad),
      );
    }
    expect(
      () => VirtualBackendConfig.parse('x' * 65537),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_CONFIGURATION_TOO_LARGE',
        ),
      ),
    );
  });

  test('the router strips its prefix and denies an unknown route', () async {
    final port = Catalog(scope());
    final config = VirtualBackendConfig(
      routes: [ViewRoute(prefix: '/sessions/', viewRef: 'view:1')],
    );
    final router = StateBlockViewRouter(
      config: config,
      port: port,
      scope: port.expected,
    );
    expect(router.admitted, isTrue);
    expect(router.prefixes, ['/sessions/']);
    await router.read('/sessions/one.refs.json');
    expect(port.calls, ['describe:/one.refs.json'], reason: 'backend-relative');
    await expectLater(
      router.read('/elsewhere/one.refs.json'),
      throwsA(
        isA<ViewRefusal>().having(
          (e) => e.reasonCode,
          'reason',
          'VIEW_OPERATION_NOT_ADMITTED',
        ),
      ),
    );
    // Without a port the same configuration is deny-all throughout.
    final unbound = StateBlockViewRouter(config: config);
    expect(unbound.admitted, isFalse);
    await expectLater(
      unbound.read('/sessions/one.refs.json'),
      throwsA(isA<ViewRefusal>()),
    );
  });

  test('the conversation states its retention and invents no record', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load((await leadBundle()).member.gameId);
    addTearDown(c.dispose);
    final a = WorkspaceAnalyst(c);
    addTearDown(a.dispose);
    expect(a.views, isNull);
    expect(a.viewsAdmitted, isFalse);
    expect(a.retentionStatus, contains('held for this visit only'));
    expect(a.retentionStatus, contains('no accepted transport'));
    await a.submit('Explain this matchup');
    final turn = a.history.single;
    expect(turn.viewPath, isNull, reason: 'only an owner supplies one');
    expect(await a.manifestFor(turn), isNull);

    // With a bound router the turn is reached by reference, and the answer
    // body is never what comes back.
    final port = Catalog(scope());
    port.entries = [resource(path: '/one.refs.json')];
    final bound = WorkspaceAnalyst(
      c,
      views: StateBlockViewRouter(
        config: VirtualBackendConfig(
          routes: [ViewRoute(prefix: '/sessions/', viewRef: 'view:1')],
        ),
        port: port,
        scope: port.expected,
      ),
    );
    addTearDown(bound.dispose);
    expect(bound.viewsAdmitted, isTrue);
    expect(bound.retentionStatus, contains('by reference'));
    await bound.submit('Explain this matchup');
    final registered = WorkspaceAnswer(
      id: 99,
      request: bound.history.single.request,
      kind: bound.history.single.kind,
      game: c.bundle!,
      question: bound.history.single.question,
      conclusion: bound.history.single.conclusion,
      source: bound.history.single.source,
      viewPath: '/sessions/one.refs.json',
    );
    final manifest = await bound.manifestFor(registered);
    expect(manifest, isNotNull);
    expect(manifest!.resource.resourceRef, 'resource:1');
    expect(manifest.receiptRef, 'receipt:1');
    expect(manifest.toDocument().containsKey('content'), isFalse);
    expect(port.calls.last, 'describe:/one.refs.json');
  });
}
