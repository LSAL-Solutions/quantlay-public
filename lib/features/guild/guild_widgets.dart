import '../../layout/compact_layout.dart';
import '../../widgets/scroll_field.dart';
import '../navigation/section_router.dart';
import '../../layout/spacing.dart';
import '../../layout/page_format.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../layout/adaptation.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/conversation_dock.dart';
import '../../widgets/quantlay_header.dart';
import '../../widgets/tactile_finish.dart';
import '../live/live_feed_widgets.dart';

/// Guild pages keep the product frame. Only their reading grid is bespoke.
class GuildFrame extends StatelessWidget {
  const GuildFrame({
    super.key,
    required this.scroll,
    required this.onDestination,
    required this.child,
    this.dock,
    this.back,
    this.backLabel = 'Back to the Guild',
    this.showSupport = true,
    this.sections = const [],
  });
  final ScrollController scroll;
  final ValueChanged<int> onDestination;
  final Widget child;
  final Widget? dock;
  final VoidCallback? back;
  final String backLabel;
  final bool showSupport;
  final List<GlobalKey> sections;

  @override
  Widget build(BuildContext context) {
    // A phone's dock is the shell's, not [dock] (the desktop chat): the page
    // still gives it the screen on scroll and room at its foot.
    final docked = dock != null || QCompactDockPresence.present(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (!PersistentShellScope.contains(context))
              QPageFrame(
                child: QuantlayHeader(
                  expanded: false,
                  showSupport: showSupport,
                  selected: 4,
                  animate: false,
                  feed: const LatestStrip(carousel: true),
                  onSelect: onDestination,
                ),
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: QCompactScrollViewport(enabled: docked, child: QScrollField(
                        sections: sections,
                        expression: sections.isEmpty
                            ? QScrollExpression.sag
                            : QScrollExpression.sections,
                        child: SingleChildScrollView(
                          key: const ValueKey('guild-scroll'),
                          controller: scroll,
                          padding: EdgeInsets.fromLTRB(
                            0,
                            QCompact.of(context) ? 0 : context.qlSpacing.vertical(QSpace.base),
                            0,
                            QCompact.of(context)
                                ? QCompactScrollViewport.tail(
                                    context,
                                    enabled: docked,
                                  )
                                : dock == null
                                ? 36
                                : ConversationDock.footerSpace(context) + 24,
                          ),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: QPageFrame(
                              child: FocusTraversalGroup(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (back != null) ...[
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton.icon(
                                          autofocus: true,
                                          onPressed: back,
                                          icon: const Icon(
                                            Icons.arrow_back,
                                            size: 18,
                                          ),
                                          label: Text(backLabel),
                                        ),
                                      ),
                                      const QGap(QSpace.roomy),
                                    ],
                                    child,
                                    QuantlayFooter(
                                      onExplorer: () => onDestination(1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      )),
                  ),
                  if (dock != null) Positioned.fill(child: dock!),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Spans are measured on the same twelve-column / 24 px gutter grid. Keep
/// logical reading order, and drop the editorial offsets as soon as it stacks.
class GuildColumns extends StatelessWidget {
  const GuildColumns({
    super.key,
    required this.leading,
    required this.trailing,
    this.leadingSpan = 8,
    this.trailingOffset = 0,
    this.leadingOffset = 0,
    this.stackGap = 32,
  });
  final Widget leading, trailing;
  final int leadingSpan;
  final double trailingOffset, leadingOffset, stackGap;

  static bool fits(BuildContext context, double width) =>
      width >= 940 &&
      !QuantlayPresentation.of(context).shortWindow &&
      MediaQuery.textScalerOf(context).scale(16) <= 22;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!fits(context, constraints.maxWidth)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            leading,
            SizedBox(height: stackGap),
            trailing,
          ],
        );
      }
      final column = (constraints.maxWidth - 11 * 24) / 12;
      final first = column * leadingSpan + 24 * (leadingSpan - 1);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: first,
            child: Padding(
              padding: EdgeInsets.only(top: leadingOffset),
              child: leading,
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: trailingOffset),
              child: trailing,
            ),
          ),
        ],
      );
    },
  );
}

/// Full-bleed plaster behind editorial copy. The owning shape clips both this
/// still finish and its content, including while the outline animates.
class GuildTexturedBody extends StatelessWidget {
  const GuildTexturedBody({
    super.key,
    required this.padding,
    required this.child,
  });
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(child: TactileFinish(media: true)),
      Padding(padding: padding, child: child),
    ],
  );
}

class GuildLabel extends StatelessWidget {
  const GuildLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: context.qlType.kicker.copyWith(
      color: color ?? context.qlScheme.onSurfaceVariant,
    ),
  );
}

class GuildHeading extends StatelessWidget {
  const GuildHeading(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: style ?? context.qlType.displayMedium),
  );
}

class GuildReading extends StatelessWidget {
  const GuildReading({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 18,
        children: children,
      ),
    ),
  );
}

/// Compact status treatment inherits the site's surface and mono role.
class GuildStatus extends StatelessWidget {
  const GuildStatus(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final palette = QuantlayRegisterTheme.of(context);
    final status = text.toLowerCase();
    final available = status == 'open now' || status.contains('preview');
    final open =
        status == 'on this device' ||
        status == 'research question' ||
        status == 'proposed';
    final pending =
        status.contains('not open') ||
        status == 'not open yet' ||
        status.contains('verify') ||
        status == 'not yet';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: pending
            ? QuantlaySurfaces.of(context).well
            : available
            ? palette.available
            : open
            ? palette.accentWash
            : palette.tileStrong,
        borderRadius: BorderRadius.circular(context.qlShapes.xs),
      ),
      child: Text(
        text,
        style: context.qlType.metadata.copyWith(
          color: available
              ? palette.onAvailable
              : open
              ? palette.accent
              : context.qlScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
