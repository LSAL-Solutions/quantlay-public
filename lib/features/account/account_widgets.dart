import '../../widgets/scroll_field.dart';

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../../theme.dart';
import '../../widgets/inset_panel.dart';
import '../navigation/section_router.dart';

/// Utility pages share the site's masthead, page edges and register treatment.
class AccountFrame extends StatelessWidget {
  const AccountFrame({
    super.key,
    required this.title,
    required this.eyebrow,
    required this.navigation,
    required this.children,
    this.scroll,
  });
  final String title, eyebrow;
  final SectionNavigation navigation;
  final List<Widget> children;
  final ScrollController? scroll;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: QScrollField(
      child: SingleChildScrollView(
        key: PageStorageKey('utility-${title.toLowerCase()}'),
        controller: scroll,
        child: QPageFrame(
          top: context.qlSpacing.vertical(QSpace.snug),
          // Compact: the last row clears the shell's floating dock by the
          // dock's own reserve.
          bottom: QCompact.of(context)
              ? QCompactScrollViewport.tail(context)
              : context.qlSpacing.vertical(QSpace.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: context.qlSpacing.vertical(QSpace.base),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: navigation.closeUtility,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(switch (navigation.secondaryReturn.path) {
                    '/' => 'Back to The week',
                    '/games' => 'Back to Games',
                    '/model' => 'Back to The model',
                    '/account' => 'Back to Account',
                    _ => 'Back',
                  }),
                ),
              ),
              // The site's own page header at each width: the compact
              // title row on a phone, the masthead elsewhere, so the
              // shell's collapsed title takes over from it as it does on
              // every other page.
              if (QCompact.of(context))
                QCompactPageHeader(title: title, eyebrow: eyebrow)
              else
                QPageMasthead(title: title, eyebrow: eyebrow),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class AccountPanel extends StatelessWidget {
  const AccountPanel({
    super.key,
    required this.label,
    required this.child,
    this.inset = true,
    this.role = QSurfaceRole.band,
  });
  final String label;
  final Widget child;
  final bool inset;
  final QSurfaceRole role;
  @override
  Widget build(BuildContext context) => QInsetPanel(
    treatment: QInsetTreatment.register,
    label: label,
    inset: inset,
    role: role,
    child: child,
  );
}

/// Long descriptions yield room to states/actions instead of forcing a row off
/// the edge of a narrow sheet. This is also used for account capability states.
class AccountDetailRow extends StatelessWidget {
  const AccountDetailRow({
    super.key,
    required this.title,
    required this.description,
    this.state,
    this.action,
  });
  final String title, description;
  final String? state;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      vertical: context.qlSpacing.vertical(QSpace.snug),
    ),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final detail = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.qlSpacing.vertical(QSpace.hair),
          children: [
            Text(title, style: context.qlType.label),
            Text(description, style: context.qlType.caption),
          ],
        );
        final tail = Wrap(
          spacing: context.qlSpacing.horizontal(QSpace.snug),
          runSpacing: context.qlSpacing.vertical(QSpace.tight),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (state != null)
              Text(state!, style: context.qlType.kicker),
            ?action,
          ],
        );
        if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 410) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.vertical(QSpace.tight),
            children: [detail, if (state != null || action != null) tail],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: detail),
            SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
            tail,
          ],
        );
      },
    ),
  );
}
