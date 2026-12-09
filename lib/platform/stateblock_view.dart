/// The StateBlock virtual backend, as this application sees it.
///
/// This is a Dart port of `stateblock.virtual-backend.v1` from the StateBlock
/// Deep Agents adapter (`stateblock_deepagents/view_contracts.py`,
/// `views.py`). It is a **read-only, metadata-first** boundary: routes map a
/// path prefix to a registered view, and exactly two operations exist —
/// describe one explicit `.refs.json` reference manifest, and list bounded
/// metadata for one directory. Bodies never cross it. Writes, edits, deletes,
/// uploads, downloads, recursive listing and body search all refuse.
///
/// Field names, limits and refusal codes are the adapter's, so a transport
/// implemented against the owner envelopes needs no translation layer here.
/// Shape validation grants no authority: the authenticated transport verifies
/// the scope outside this JSON, and the owner reauthorizes before every
/// lookup. Nothing in this file authenticates anyone or resolves a reference.
library;

import 'dart:convert';

/// A refusal carrying the boundary's reason code and nothing else. Owner
/// diagnostics travel through a separately governed channel, never here.
class ViewRefusal implements Exception {
  const ViewRefusal(this.reasonCode);
  final String reasonCode;
  @override
  String toString() => 'ViewRefusal($reasonCode)';
}

/// Bounded reference syntax, unresolved: non-empty, at most 512 characters,
/// no whitespace or control characters.
String requireRef(Object? value, String name) {
  if (value is! String ||
      value.isEmpty ||
      value.length > 512 ||
      value.runes.any((r) => r < 33 || r == 127)) {
    throw ViewRefusal('INVALID_REFERENCE:$name');
  }
  return value;
}

/// A canonical backend-relative absolute path.
String canonicalViewPath(String value) {
  final parts = value.split('/');
  if (!value.startsWith('/') ||
      value.length > 2048 ||
      value.contains('//') ||
      parts.any((p) => p == '.' || p == '..') ||
      const ['\\', '%', '?', '#'].any(value.contains) ||
      value.runes.any((r) => r < 33 || r > 126)) {
    throw const ViewRefusal('INVALID_VIEW_PATH');
  }
  return value;
}

/// One directory's metadata glob. No body search and no recursion.
String? canonicalMetadataPattern(String? value) {
  if (value != null &&
      (value.isEmpty ||
          value.length > 128 ||
          r'/\%?#'.split('').any(value.contains) ||
          value == '.' ||
          value == '..' ||
          value.runes.any((r) => r < 33 || r > 126))) {
    throw const ViewRefusal('UNSUPPORTED_VIEW_PATTERN');
  }
  return value;
}

/// The binding the authenticated transport must verify. These are expected
/// refs travelling with a request, never an identity this application asserts.
class ViewRequestScope {
  ViewRequestScope({
    required this.tenantRef,
    required this.principalRef,
    required this.workspaceRef,
    required this.authenticationRef,
    this.delegationRef,
  }) {
    requireRef(tenantRef, 'tenant_ref');
    requireRef(principalRef, 'principal_ref');
    requireRef(workspaceRef, 'workspace_ref');
    requireRef(authenticationRef, 'authentication_ref');
    if (delegationRef != null) requireRef(delegationRef, 'delegation_ref');
  }
  final String tenantRef, principalRef, workspaceRef, authenticationRef;
  final String? delegationRef;

  Map<String, dynamic> toJson() => {
    'tenant_ref': tenantRef,
    'principal_ref': principalRef,
    'workspace_ref': workspaceRef,
    'authentication_ref': authenticationRef,
    if (delegationRef != null) 'delegation_ref': delegationRef,
  };

  @override
  bool operator ==(Object other) =>
      other is ViewRequestScope &&
      other.tenantRef == tenantRef &&
      other.principalRef == principalRef &&
      other.workspaceRef == workspaceRef &&
      other.authenticationRef == authenticationRef &&
      other.delegationRef == delegationRef;

  @override
  int get hashCode => Object.hash(
    tenantRef,
    principalRef,
    workspaceRef,
    authenticationRef,
    delegationRef,
  );
}

enum ResourceKind {
  directory,
  session,
  page,
  repository,
  change,
  review,
  receipt,
}

enum ResourceTier { cold, staged, resident, notApplicable, unknown }

enum RestoreClass {
  notApplicable,
  unavailable,
  descriptorOnlyRecompute,
  payloadPresentUnverified,
  payloadVerifiedRestore,
}

String _wire(Enum value) => value.name.replaceAllMapped(
  RegExp('[A-Z]'),
  (m) => '_${m[0]!.toLowerCase()}',
);

T _fromWire<T extends Enum>(List<T> values, Object? raw, String code) {
  for (final v in values) {
    if (_wire(v) == raw) return v;
  }
  throw ViewRefusal(code);
}

/// Metadata for one resource. Never a body, never a credential.
class ResourceMetadata {
  ResourceMetadata({
    required this.path,
    required this.resourceRef,
    required this.contentGeneration,
    required this.kind,
    required this.tier,
    required this.restoreClass,
    this.resumeAvailable = false,
  }) {
    canonicalViewPath(path);
    requireRef(resourceRef, 'resource_ref');
    if (contentGeneration < 1) {
      throw const ViewRefusal('INVALID_VIEW_METADATA');
    }
    if (kind == ResourceKind.directory) {
      if (!path.endsWith('/')) throw const ViewRefusal('INVALID_VIEW_METADATA');
    } else if (!path.endsWith('.refs.json')) {
      // Only explicit reference manifests are exposed.
      throw const ViewRefusal('INVALID_VIEW_METADATA');
    }
    // Byte restoration is not an accepted continuation.
    if (resumeAvailable) throw const ViewRefusal('INVALID_VIEW_METADATA');
  }

  factory ResourceMetadata.fromJson(Map<String, dynamic> j) => ResourceMetadata(
    path: j['path'] as String,
    resourceRef: j['resource_ref'] as String,
    contentGeneration: j['content_generation'] as int,
    kind: _fromWire(ResourceKind.values, j['kind'], 'INVALID_VIEW_METADATA'),
    tier: _fromWire(ResourceTier.values, j['tier'], 'INVALID_VIEW_METADATA'),
    restoreClass: _fromWire(
      RestoreClass.values,
      j['restore_class'],
      'INVALID_VIEW_METADATA',
    ),
    resumeAvailable: j['resume_available'] == true,
  );

  final String path, resourceRef;
  final int contentGeneration;
  final ResourceKind kind;
  final ResourceTier tier;
  final RestoreClass restoreClass;
  final bool resumeAvailable;

  Map<String, dynamic> toJson() => {
    'path': path,
    'resource_ref': resourceRef,
    'content_generation': contentGeneration,
    'kind': _wire(kind),
    'tier': _wire(tier),
    'restore_class': _wire(restoreClass),
    'resume_available': resumeAvailable,
  };
}

class ReferenceManifest {
  ReferenceManifest({
    required this.scope,
    required this.viewRef,
    required this.resource,
    required this.descriptorRef,
    required this.receiptRef,
  }) {
    requireRef(viewRef, 'view_ref');
    requireRef(descriptorRef, 'descriptor_ref');
    requireRef(receiptRef, 'receipt_ref');
  }

  factory ReferenceManifest.fromJson(
    Map<String, dynamic> j,
    ViewRequestScope scope,
  ) {
    if (j['schema_version'] != schema) {
      throw const ViewRefusal('INVALID_VIEW_DESCRIPTOR');
    }
    return ReferenceManifest(
      scope: scope,
      viewRef: j['view_ref'] as String,
      resource: ResourceMetadata.fromJson(
        j['resource'] as Map<String, dynamic>,
      ),
      descriptorRef: j['descriptor_ref'] as String,
      receiptRef: j['receipt_ref'] as String,
    );
  }

  static const schema = 'stateblock.reference-manifest.v1';
  final ViewRequestScope scope;
  final String viewRef, descriptorRef, receiptRef;
  final ResourceMetadata resource;

  /// The manifest as the backend renders it. The authentication binding is
  /// checked, never written into a manifest body.
  Map<String, dynamic> toDocument() => {
    'schema_version': schema,
    'view_ref': viewRef,
    'resource': resource.toJson(),
    'descriptor_ref': descriptorRef,
    'receipt_ref': receiptRef,
  };
}

class MetadataPage {
  MetadataPage({
    required this.scope,
    required this.viewRef,
    required this.path,
    required this.entries,
    required this.receiptRef,
    this.pattern,
    this.cursorRef,
    this.nextCursorRef,
  }) {
    requireRef(viewRef, 'view_ref');
    requireRef(receiptRef, 'receipt_ref');
    canonicalViewPath(path);
    if (entries.length > 128) throw const ViewRefusal('INVALID_VIEW_METADATA');
  }

  factory MetadataPage.fromJson(
    Map<String, dynamic> j,
    ViewRequestScope scope,
  ) {
    if (j['schema_version'] != schema) {
      throw const ViewRefusal('INVALID_VIEW_METADATA');
    }
    return MetadataPage(
      scope: scope,
      viewRef: j['view_ref'] as String,
      path: j['path'] as String,
      pattern: j['pattern'] as String?,
      cursorRef: j['cursor_ref'] as String?,
      entries: [
        for (final e in j['entries'] as List)
          ResourceMetadata.fromJson(e as Map<String, dynamic>),
      ],
      nextCursorRef: j['next_cursor_ref'] as String?,
      receiptRef: j['receipt_ref'] as String,
    );
  }

  static const schema = 'stateblock.metadata-page.v1';
  final ViewRequestScope scope;
  final String viewRef, path, receiptRef;
  final String? pattern, cursorRef, nextCursorRef;
  final List<ResourceMetadata> entries;

  Map<String, dynamic> toJson() => {
    'schema_version': schema,
    'view_ref': viewRef,
    'path': path,
    'pattern': pattern,
    'cursor_ref': cursorRef,
    'entries': [for (final e in entries) e.toJson()],
    'next_cursor_ref': nextCursorRef,
    'receipt_ref': receiptRef,
  };
}

class ViewRoute {
  ViewRoute({required this.prefix, required this.viewRef}) {
    canonicalViewPath(prefix);
    requireRef(viewRef, 'view_ref');
    if (prefix == '/' ||
        !prefix.endsWith('/') ||
        prefix.contains('*') ||
        prefix.contains('[') ||
        prefix.contains(']')) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
  }
  final String prefix, viewRef;
}

class VirtualBackendConfig {
  VirtualBackendConfig({
    required this.routes,
    this.pageLimit = 64,
    this.maxMetadataBytes = 65536,
  }) {
    if (routes.isEmpty || routes.length > 16) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    if (pageLimit < 1 || pageLimit > 128) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    if (maxMetadataBytes < 1024 || maxMetadataBytes > 65536) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    for (var i = 0; i < routes.length; i++) {
      for (var j = 0; j < i; j++) {
        if (routes[i].prefix.startsWith(routes[j].prefix) ||
            routes[j].prefix.startsWith(routes[i].prefix)) {
          throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
        }
      }
    }
  }

  /// At most 64 KiB of route configuration. No credentials, no runtime calls.
  factory VirtualBackendConfig.parse(String body) {
    if (utf8.encode(body).length > 65536) {
      throw const ViewRefusal('VIEW_CONFIGURATION_TOO_LARGE');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['schema_version'] != schema ||
        decoded['routes'] is! List) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    return VirtualBackendConfig(
      routes: [
        for (final r in decoded['routes'] as List)
          ViewRoute(
            prefix: (r as Map<String, dynamic>)['prefix'] as String,
            viewRef: r['view_ref'] as String,
          ),
      ],
      pageLimit: (decoded['page_limit'] as int?) ?? 64,
      maxMetadataBytes: (decoded['max_metadata_bytes'] as int?) ?? 65536,
    );
  }

  static const schema = 'stateblock.virtual-backend.v1';
  final List<ViewRoute> routes;
  final int pageLimit, maxMetadataBytes;
}

/// The authenticated metadata edge. Neither method may load a native payload,
/// and the owner reauthorizes the scope before every lookup.
///
/// Both are asynchronous here because any real transport is network-bound;
/// the adapter's synchronous Python signature is otherwise unchanged.
abstract interface class ScopedWorldViewPort {
  Future<ReferenceManifest> describeManifest({
    required ViewRequestScope scope,
    required String viewRef,
    required String path,
  });

  Future<MetadataPage> listMetadata({
    required ViewRequestScope scope,
    required String viewRef,
    required String path,
    required String? pattern,
    required String? cursorRef,
    required int limit,
    required int maxMetadataBytes,
  });
}

/// One namespace. Without a port it is an explicit deny-all backend, which is
/// the state of every route until an authenticated transport is accepted.
class StateBlockViewBackend {
  StateBlockViewBackend({
    this.port,
    this.viewRef,
    this.scope,
    this.pageLimit = 64,
    this.maxMetadataBytes = 65536,
  }) {
    if ((port == null) != (scope == null) ||
        (port == null) != (viewRef == null)) {
      throw const ViewRefusal('INVALID_VIEW_CONFIGURATION');
    }
    if (viewRef != null) requireRef(viewRef, 'view_ref');
  }

  final ScopedWorldViewPort? port;
  final String? viewRef;
  final ViewRequestScope? scope;
  final int pageLimit, maxMetadataBytes;

  bool get admitted => port != null;

  Never _deny() => throw const ViewRefusal('VIEW_OPERATION_NOT_ADMITTED');

  void _bounded(Map<String, dynamic> body, ViewRequestScope s, String view) {
    if (utf8.encode(jsonEncode(body)).length > maxMetadataBytes) {
      throw const ViewRefusal('VIEW_METADATA_LIMIT_EXCEEDED');
    }
    if (s != scope || view != viewRef) {
      throw const ViewRefusal('VIEW_OWNER_BINDING_MISMATCH');
    }
  }

  /// Describe one explicit reference manifest. Any other path refuses.
  Future<ReferenceManifest> read(String path) async {
    final p = port;
    if (p == null) _deny();
    canonicalViewPath(path);
    if (!path.endsWith('.refs.json')) {
      throw const ViewRefusal('REFERENCE_MANIFEST_PATH_REQUIRED');
    }
    final value = await p.describeManifest(
      scope: scope!,
      viewRef: viewRef!,
      path: path,
    );
    _bounded(value.toDocument(), value.scope, value.viewRef);
    if (value.resource.path != path ||
        value.resource.kind == ResourceKind.directory) {
      throw const ViewRefusal('VIEW_OWNER_BINDING_MISMATCH');
    }
    return value;
  }

  /// One bounded page of a single directory's metadata.
  Future<MetadataPage> listPage(
    String path, {
    String? cursorRef,
    String? pattern,
  }) async {
    final p = port;
    if (p == null) _deny();
    canonicalViewPath(path);
    if (!path.endsWith('/')) throw const ViewRefusal('VIEW_DIRECTORY_REQUIRED');
    if (cursorRef != null) requireRef(cursorRef, 'cursor_ref');
    canonicalMetadataPattern(pattern);
    final value = await p.listMetadata(
      scope: scope!,
      viewRef: viewRef!,
      path: path,
      pattern: pattern,
      cursorRef: cursorRef,
      limit: pageLimit,
      maxMetadataBytes: maxMetadataBytes,
    );
    _bounded(value.toJson(), value.scope, value.viewRef);
    if (value.path != path ||
        value.pattern != pattern ||
        value.cursorRef != cursorRef) {
      throw const ViewRefusal('VIEW_OWNER_BINDING_MISMATCH');
    }
    if (value.entries.length > pageLimit) {
      throw const ViewRefusal('VIEW_METADATA_LIMIT_EXCEEDED');
    }
    final seen = <String>{};
    for (final entry in value.entries) {
      final relative = entry.path.startsWith(path)
          ? entry.path.substring(path.length)
          : null;
      if (relative == null ||
          entry.path == path ||
          _trimEnd(relative).contains('/') ||
          !seen.add(entry.path)) {
        throw const ViewRefusal('INVALID_VIEW_METADATA');
      }
    }
    if (value.nextCursorRef != null && value.nextCursorRef == cursorRef) {
      throw const ViewRefusal('INVALID_VIEW_CURSOR');
    }
    return value;
  }

  static String _trimEnd(String value) =>
      value.endsWith('/') ? value.substring(0, value.length - 1) : value;

  // Bodies, mutations, exports and recursive search are never admitted.
  Never write(String path, String content) => _deny();
  Never edit(String path, String from, String to) => _deny();
  Never delete(String path) => _deny();
  Never grep(String pattern, {String? path}) => _deny();
  Never upload(List<String> paths) => _deny();
  Never download(List<String> paths) => _deny();
}

/// Immutable disjoint routes over a deny-all default. Routing strips the
/// prefix, so the owner receives a backend-relative path with its exact view.
class StateBlockViewRouter {
  StateBlockViewRouter({
    required VirtualBackendConfig config,
    ScopedWorldViewPort? port,
    ViewRequestScope? scope,
  }) : _fallback = StateBlockViewBackend(),
       _routes = {
         for (final route in config.routes)
           route.prefix: StateBlockViewBackend(
             port: port,
             viewRef: port == null ? null : route.viewRef,
             scope: port == null ? null : scope,
             pageLimit: config.pageLimit,
             maxMetadataBytes: config.maxMetadataBytes,
           ),
       };

  final StateBlockViewBackend _fallback;
  final Map<String, StateBlockViewBackend> _routes;

  /// Whether any route has an authenticated port behind it.
  bool get admitted => _routes.values.any((b) => b.admitted);

  List<String> get prefixes => List.unmodifiable(_routes.keys);

  /// The backend for a path, and the path relative to its route. An unknown
  /// route resolves to the deny-all default.
  (StateBlockViewBackend, String) resolve(String path) {
    canonicalViewPath(path);
    final matches = _routes.keys.where(path.startsWith).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (matches.isEmpty) return (_fallback, path);
    final prefix = matches.first;
    return (_routes[prefix]!, '/${path.substring(prefix.length)}');
  }

  Future<ReferenceManifest> read(String path) {
    final (backend, relative) = resolve(path);
    return backend.read(relative);
  }

  Future<MetadataPage> listPage(
    String path, {
    String? cursorRef,
    String? pattern,
  }) {
    final (backend, relative) = resolve(path);
    return backend.listPage(relative, cursorRef: cursorRef, pattern: pattern);
  }
}
