import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../layout/compact_layout.dart';
import '../theme.dart';
import 'edge_transition.dart';
import 'scroll_field.dart';
import 'surface.dart';

/// The site's one side sheet, the brief's own: it enters from the trailing
/// edge over the reader's scrim (from the foot on a phone), at the reader's
/// sheet width, with its kicker and close on one row, its title beneath and
/// a rule, and its content scrolling under them. It leaves by a tap
/// outside, Escape or its close.
Future<T?> showQuantlaySideSheet<T>(
  BuildContext context, {
  required String label,
  required String kicker,
  required WidgetBuilder builder,
}) => Navigator.of(context, rootNavigator: true).push<T>(
  QuantlaySideSheetRoute<T>(
    context: context,
    label: label,
    kicker: kicker,
    builder: builder,
  ),
);

class QuantlaySideSheetRoute<T> extends RawDialogRoute<T> {
  QuantlaySideSheetRoute({
    required BuildContext context,
    required String label,
    required String kicker,
    required WidgetBuilder builder,
  }) : reduced = MediaQuery.disableAnimationsOf(context),
       super(
         barrierDismissible: true,
         barrierLabel: 'Close $label',
         barrierColor: context.qlScheme.scrim.withValues(
           alpha: QuantlayReaderTheme.of(context).scrimOpacity,
         ),
         // Reduced motion: the sheet appears, without sliding or fading.
         transitionDuration: MediaQuery.disableAnimationsOf(context)
             ? Duration.zero
             : QuantlayMotion.enterDuration,
         pageBuilder: (context, animation, secondary) => QSideSheet(
           label: label,
           kicker: kicker,
           animation: animation,
           child: builder(context),
         ),
         // The sheet runs the brief's own edge transition.
         transitionBuilder: (context, animation, secondary, child) => child,
       );
  final bool reduced;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : QuantlayMotion.exitDuration;
}

/// The panel itself, drawn as the brief's: the sheet's paper against the
/// trailing edge, the leading corner rounded, the kicker and close above the
/// title, a rule, then the content at the sheet's padding.
class QSideSheet extends StatelessWidget {
  const QSideSheet({
    super.key,
    required this.label,
    required this.kicker,
    required this.child,
    this.animation = const AlwaysStoppedAnimation(1),
  });
  final String label, kicker;
  final Widget child;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final reader = QuantlayReaderTheme.of(context);
      final phone = QCompact.of(context);
      final panel = Material(
        key: const ValueKey('side-sheet'),
        elevation: 4,
        color: QuantlaySurfaces.of(context).sheet,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.horizontal(
            start: Radius.circular(phone ? 0 : reader.leadingCorner),
          ).resolve(Directionality.of(context)),
        ),
        child: SafeArea(
          top: phone,
          child: QSurfaceScope(
            role: QSurfaceRole.sheet,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              kicker,
                              style: context.qlText.labelSmall,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          label,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: context.qlText.titleLarge,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: QScrollPolicy(
                    kind: QScrollKind.sheet,
                    child: SingleChildScrollView(
                      padding: context.qlSpacing.sheetPadding,
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: SizedBox(
          width: phone
              ? bounds.maxWidth
              : math.min(reader.sheetWidth, bounds.maxWidth),
          height: bounds.maxHeight,
          child: QuantlayEdgeTransition(
            axis: phone ? Axis.vertical : Axis.horizontal,
            animation: animation,
            child: panel,
          ),
        ),
      );
    },
  );
}
