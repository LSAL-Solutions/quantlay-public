import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../theme.dart';

/// Where an attachment is: ready to send, still being read or sent, or
/// refused.
enum AttachmentStatus { ready, pending, failed }

/// A file the reader added to a question: its name, its bytes (or a
/// `data:` URI, as the gateway takes an image: `image_data_uri`), its type
/// and its size.
@immutable
class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.mime,
    required this.sizeBytes,
    this.bytes,
    this.dataUri,
    this.status = AttachmentStatus.ready,
  });
  final String name, mime;
  final int sizeBytes;
  final Uint8List? bytes;
  final String? dataUri;
  final AttachmentStatus status;

  bool get isImage => mime.startsWith('image/');

  /// "840 KB", "2.4 MB".
  String get sizeLabel {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).round()} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  ChatAttachment copyWith({AttachmentStatus? status, String? dataUri}) =>
      ChatAttachment(
        name: name,
        mime: mime,
        sizeBytes: sizeBytes,
        bytes: bytes,
        dataUri: dataUri ?? this.dataUri,
        status: status ?? this.status,
      );
}

/// An image's bytes, read once per attachment from its bytes or its URI.
final _pictures = Expando<Uint8List>('attachment picture');
Uint8List? _pictureOf(ChatAttachment a) {
  if (!a.isImage) return null;
  if (a.bytes != null) return a.bytes;
  final uri = a.dataUri;
  if (uri == null) return null;
  return _pictures[a] ??= () {
    try {
      return UriData.parse(uri).contentAsBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }();
}

/// One attachment (assistant-ui's attachment, owner 2026-09-30, in the
/// site's own theme): a thumbnail for an image (decoded at the size it is
/// drawn) or the file's mark, its name and size, and a remove mark on a 48
/// target. Pending, a spinner stands on the thumbnail and the size reads
/// "Adding…"; refused, an error mark and "Could not add".
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({super.key, required this.attachment, this.onRemove});
  final ChatAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final shapes = context.qlShapes;
    final a = attachment;
    final picture = _pictureOf(a);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final state = switch (a.status) {
      AttachmentStatus.ready => a.sizeLabel,
      AttachmentStatus.pending => 'Adding…',
      AttachmentStatus.failed => 'Could not add',
    };
    final mark = switch (a.mime) {
      'application/pdf' => Icons.picture_as_pdf_outlined,
      final m when m.startsWith('text/') => Icons.description_outlined,
      _ when a.isImage => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return Semantics(
      container: true,
      label: '${a.isImage ? 'Image' : 'File'} ${a.name}, $state',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(shapes.md),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(shapes.sm),
                    child: SizedBox.square(
                      dimension: 40,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Icon(
                              mark,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (picture != null && picture.isNotEmpty)
                            Image.memory(
                              picture,
                              fit: BoxFit.cover,
                              cacheWidth: (40 * dpr).round(),
                              gaplessPlayback: true,
                              errorBuilder: (context, error, stack) =>
                                  const SizedBox.shrink(),
                            ),
                          if (a.status == AttachmentStatus.pending)
                            ColoredBox(
                              color: scheme.surface.withValues(alpha: .6),
                              child: Center(
                                child: SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    value:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? .3
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          if (a.status == AttachmentStatus.failed)
                            ColoredBox(
                              color: scheme.surface.withValues(alpha: .7),
                              child: Icon(
                                Icons.error_outline,
                                size: 20,
                                color: scheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          style: type.labelMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          state,
                          style: type.metadata.copyWith(
                            color: a.status == AttachmentStatus.failed
                                ? scheme.error
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove ${a.name}',
                    onPressed: onRemove,
                    iconSize: 18,
                    color: scheme.onSurfaceVariant,
                    icon: const Icon(Icons.close),
                  )
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The attachments above the composer: one row of tiles that scrolls
/// sideways, and the limit beside them ("1 of 1 · One image per question").
/// Hidden while there are none.
class AttachmentTray extends StatelessWidget {
  const AttachmentTray({
    super.key,
    required this.attachments,
    this.onRemove,
    this.max = 1,
    this.limitLabel,
  });
  final List<ChatAttachment> attachments;
  final ValueChanged<ChatAttachment>? onRemove;
  final int max;

  /// The limit in words; "One image per question" when [max] is 1.
  final String? limitLabel;

  static String limitOf(int max) =>
      max == 1 ? 'One image per question' : 'Up to $max per question';

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final type = context.qlType;
    final full = attachments.length >= max;
    return Semantics(
      container: true,
      label: 'Attached to your question',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, a) in attachments.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              AttachmentTile(
                attachment: a,
                onRemove: onRemove == null ? null : () => onRemove!(a),
              ),
            ],
            const SizedBox(width: 12),
            Text(
              '${attachments.length} of $max'
              '${full ? ' · ${limitLabel ?? limitOf(max)}' : ''}',
              style: type.metadata,
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

/// The composer's attach button: an M3 icon button on a 48 target. It
/// opens nothing itself; [onPressed] runs the caller's picker. [full] turns
/// it off with the limit as its tooltip.
class AttachButton extends StatelessWidget {
  const AttachButton({
    super.key,
    required this.onPressed,
    this.full = false,
    this.tooltip = 'Add an image',
    this.max = 1,
  });
  final VoidCallback? onPressed;
  final bool full;
  final String tooltip;
  final int max;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: full ? AttachmentTray.limitOf(max) : tooltip,
    onPressed: full ? null : onPressed,
    color: context.qlScheme.onSurfaceVariant,
    icon: const Icon(Icons.add_photo_alternate_outlined),
  );
}
