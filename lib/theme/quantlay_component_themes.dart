import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

import '../platform/device.dart';

import 'quantlay_type_tokens.dart';
import 'quantlay_surfaces.dart';

import 'quantlay_extensions.dart';
import 'quantlay_tactile.dart';
import 'quantlay_spacing.dart';
import 'quantlay_action_tokens.dart';

abstract final class QuantlayComponentThemes {
  static ThemeData apply(ThemeData base) {
    final s = base.colorScheme;
    final surfaces =
        base.extension<QuantlaySurfaces>() ?? QuantlaySurfaces.fromScheme(s);
    final t = base.textTheme;
    final type = base.extension<QuantlayTypeTokens>()!;
    final space = base.extension<QuantlaySpacing>() ?? const QuantlaySpacing();
    final shapes = base.extension<QuantlayShapes>()!;
    final actions =
        base.extension<QuantlayActionTokens>() ?? const QuantlayActionTokens();
    // Disabled, in M3's two roles (content, container) with the product's
    // values: muted ink on the quiet fill. M3's own .38 on .12 falls below
    // the product's hard text-contrast gate (disabled controls stay
    // readable, 3:1), and the gate wins.
    final disabled = s.onSurfaceVariant.withValues(alpha: .74);
    final disabledContainer = QuantlayColors.quietOf(s);
    // M3's state layers, in the content's own ink: hover .08, focus .10,
    // pressed .10, dragged .16. The focus ring (below) carries the brand's
    // focus colour.
    WidgetStateProperty<Color?> layers(Color ink) =>
        WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.dragged)) {
            return ink.withValues(alpha: .16);
          }
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.focused)) {
            return ink.withValues(alpha: .10);
          }
          if (states.contains(WidgetState.hovered)) {
            return ink.withValues(alpha: .08);
          }
          return null;
        });
    final overlay = layers(s.onSurface);
    WidgetStateProperty<Color?> foreground(Color color) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? disabled : color,
        );
    // A secondary button is set apart by its tone, never a line (owner
    // 2026-10-16: "separate it without lines"; 2026-10-17, the polish
    // pass): the only edge it keeps is the keyboard's focus ring.
    final focusRing = WidgetStateProperty.resolveWith<BorderSide>(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: surfaces.focus, width: 2)
          : BorderSide.none,
    );
    final control = ButtonStyle(
      textStyle: WidgetStatePropertyAll(t.labelLarge),
      // Every button's corner is the action's: M3 Expressive's square
      // button (12), so an action never reads as a pill (a selector).
      shape: const WidgetStatePropertyAll(QuantlayActionTokens.rectangle),
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      visualDensity: VisualDensity.standard,
      padding: WidgetStatePropertyAll(space.controlPadding),
      elevation: const WidgetStatePropertyAll(0),
      overlayColor: overlay,
      animationDuration: const Duration(milliseconds: 200),
    );
    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: control.copyWith(
          // One shape in every state: corners carry no meaning, so a press
          // changes the ink, never the outline.
          shape: WidgetStatePropertyAll(actions.primary),
          overlayColor: layers(s.surface),
          // The focus ring, as the outlined button wears it: the brand's
          // focus ink at 2 px. The state layer alone is .10 of the surface
          // on the ink fill (1.2 to 1.3:1), too faint to find with a
          // keyboard.
          side: WidgetStateProperty.resolveWith<BorderSide?>(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: surfaces.focus, width: 2)
                : null,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? disabledContainer
                : s.onSurface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? disabled : s.surface,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: control.copyWith(
          foregroundColor: foreground(s.onSurface),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? disabledContainer
                : surfaces.well,
          ),
          side: focusRing,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: control.copyWith(foregroundColor: foreground(s.onSurface)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: control.copyWith(
          padding: const WidgetStatePropertyAll(EdgeInsets.all(12)),
          // Dismiss's plain 6 px rectangle, so every icon button's hover and
          // press ink is one too: full round is reserved.
          shape: WidgetStatePropertyAll(actions.dismiss),
          foregroundColor: foreground(s.onSurfaceVariant),
        ),
      ),
      // Every pill is M3's own segmented button (owner 2026-10-11: the
      // matchup pill "looks out of place"; "maybe the m3 token will fix
      // that as well"): a 40 dp stadium, its label face and padding, the
      // chosen segment in the secondary (clay) container, as the game
      // page's other selectors already were. No outline and no rules
      // between segments: the group is the well's tone (owner 2026-10-17,
      // the polish pass).
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: focusRing,
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? s.secondaryContainer
                : surfaces.well,
          ),
        ),
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: QuantlayColors.paperOf(s),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        backgroundColor: QuantlayColors.paperOf(s),
        // M3: the selected destination sits on a pill (a pill means a
        // selector here too) in the secondary container.
        indicatorColor: s.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => t.labelMedium!.copyWith(
            color: states.contains(WidgetState.selected)
                ? s.onSurface
                : s.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? s.onSurface
                : s.onSurfaceVariant,
          ),
        ),
        overlayColor: overlay,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: QuantlayColors.paperOf(s),
        elevation: 0,
        indicatorColor: s.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: s.onSurface),
        unselectedIconTheme: IconThemeData(color: s.onSurfaceVariant),
        selectedLabelTextStyle: t.labelMedium,
        unselectedLabelTextStyle: t.labelMedium,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: s.onSurface,
        unselectedLabelColor: s.onSurfaceVariant,
        // M3: tab labels in the title-small weight, the same in both
        // states; selection is ink and the indicator.
        labelStyle: type.label,
        unselectedLabelStyle: type.label,
        // No rule under the tabs: the indicator alone marks the choice.
        dividerColor: Colors.transparent,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: surfaces.focus, width: 2),
        ),
        overlayColor: overlay,
      ),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: type.kicker,
        dataTextStyle: type.body,
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: type.body,
        subtitleTextStyle: type.caption,
        leadingAndTrailingTextStyle: type.data,
      ),
      cardTheme: CardThemeData(
        color: surfaces.sheet,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            surfaces.radius(QSurfaceRole.sheet),
          ),
        ),
        surfaceTintColor: Colors.transparent,
      ),
      // M3: a dialog takes the extra-large corner (28). It is set off by
      // the scrim beneath it, with no hairline.
      dialogTheme: DialogThemeData(
        backgroundColor: surfaces.sheet,
        elevation: 1,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(shapes.xl),
        ),
        // M3's dialog headline is headline small (24/32): the product's
        // headline role.
        titleTextStyle: type.headline,
        contentTextStyle: t.bodyMedium,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        dragHandleColor: s.onSurfaceVariant,
        backgroundColor: surfaces.sheet,
        elevation: 1,
        modalElevation: 1,
        shadowColor: Colors.transparent,
        // M3: extra-large (28) on the top corners only.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(shapes.xl)),
        ),
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: surfaces.well,
        labelStyle: t.bodySmall,
        hintStyle: t.bodyMedium!.copyWith(color: s.onSurfaceVariant),
        contentPadding: space.controlPadding,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapes.sm),
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapes.sm),
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapes.sm),
          borderSide: BorderSide(color: surfaces.focus, width: 2),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        exitDuration: Duration.zero,
        verticalOffset: 8,
        // A pointer reads a tooltip by hovering; a finger has no hover, so on
        // a touch screen a long press reads it and a tap still acts.
        triggerMode: QDevice.touch
            ? TooltipTriggerMode.longPress
            : TooltipTriggerMode.manual,
        textStyle: t.bodySmall!.copyWith(color: s.onInverseSurface),
        decoration: BoxDecoration(
          color: s.inverseSurface,
          borderRadius: BorderRadius.circular(shapes.xs),
        ),
      ),
      // A divider is space (owner 2026-10-16: "separate it without lines";
      // 2026-10-17, the polish pass): rows and blocks are set apart by
      // space and the surface tones, never a drawn rule.
      dividerTheme: DividerThemeData(
        color: Colors.transparent,
        thickness: 0,
        space: space.vertical(QSpace.tight),
      ),
      // A chip on the well's tone, never outlined; chosen, the ink fill.
      chipTheme: ChipThemeData(
        backgroundColor: surfaces.well,
        selectedColor: s.onSurface,
        secondarySelectedColor: s.onSurface,
        disabledColor: QuantlayColors.paperOf(s),
        side: BorderSide.none,
        shape: WidgetStateOutlinedBorder.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? QuantlayTactileBorder(
                  base: actions.selected,
                  palette: base.extension<QuantlayTactile>()!,
                )
              : actions.unselected,
        ),
        padding: space.chipPadding,
        labelStyle: t.labelLarge!.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? disabled
                : states.contains(WidgetState.selected)
                ? s.surface
                : s.onSurface,
          ),
        ),
        secondaryLabelStyle: t.labelLarge!.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? disabled
                : states.contains(WidgetState.selected)
                ? s.surface
                : s.onSurface,
          ),
        ),
        showCheckmark: true,
        checkmarkColor: s.surface,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: surfaces.strong,
        inactiveTrackColor: surfaces.well,
        thumbColor: s.onSurface,
        overlayColor: surfaces.focus.withValues(alpha: .12),
        showValueIndicator: ShowValueIndicator.never,
      ),
      iconTheme: IconThemeData(color: s.onSurfaceVariant, size: 20),
      appBarTheme: AppBarThemeData(
        backgroundColor: s.surface,
        foregroundColor: s.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: t.titleMedium,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        // QuantlayProgress is the product's indicator; these keep any stock
        // Material indicator in the same palette.
        color: s.primary,
        linearTrackColor: s.outlineVariant,
        circularTrackColor: s.outlineVariant,
        linearMinHeight: 4,
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: s.onSurfaceVariant,
        collapsedIconColor: s.onSurfaceVariant,
        textColor: s.onSurface,
        collapsedTextColor: s.onSurface,
        shape: const Border(),
        collapsedShape: const Border(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaces.sheet,
        // One menu corner for both menus (small, 8). A menu truly floats, so
        // it is the one thing with a shadow, never a hairline.
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(shapes.sm),
        ),
        textStyle: t.bodyMedium,
      ),
      // Material's menu: a quiet raised container with small corners, items
      // 48 tall with a leading slot for the mark of the chosen one.
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(surfaces.sheet),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          // It floats: a shadow, never a hairline.
          elevation: const WidgetStatePropertyAll(3),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(shapes.sm),
            ),
          ),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: space.vertical(QSpace.tight)),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(t.bodyLarge),
          foregroundColor: WidgetStatePropertyAll(s.onSurface),
          iconColor: WidgetStatePropertyAll(s.onSurfaceVariant),
          minimumSize: const WidgetStatePropertyAll(Size(112, 48)),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: space.horizontal(QSpace.snug)),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? s.onSurfaceVariant.withValues(alpha: .45)
              : states.contains(WidgetState.selected)
              ? surfaces.onStrong
              : s.brightness == Brightness.dark
              ? s.onSurfaceVariant
              : surfaces.sheet,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? surfaces.well
              : states.contains(WidgetState.selected)
              ? surfaces.strong
              : surfaces.well,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: surfaces.focus,
        selectionColor: surfaces.focus.withValues(alpha: .22),
        selectionHandleColor: surfaces.focus,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: s.inverseSurface,
        contentTextStyle: t.bodyMedium!.copyWith(color: s.onInverseSurface),
        elevation: 0,
        // M3: a snackbar takes the extra-small corner (4).
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(shapes.xs),
        ),
      ),
    );
  }

  /// Quiet peer action, distinct from the one strong action in a panel.
  static ButtonStyle tonal(BuildContext context) {
    final surfaces = QuantlaySurfaces.of(context);
    return FilledButton.styleFrom(
      backgroundColor: surfaces.well,
      foregroundColor: context.qlScheme.onSurface,
    );
  }

  /// Apply inherited spacing without rebuilding localized text or colors.
  /// A density change must not change a control's TextStyle inheritance while
  /// AnimatedDefaultTextStyle is interpolating it.
  static ThemeData withSpacing(ThemeData base) {
    final space = base.extension<QuantlaySpacing>() ?? const QuantlaySpacing();
    ButtonStyle? control(ButtonStyle? style) =>
        style?.copyWith(padding: WidgetStatePropertyAll(space.controlPadding));
    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: control(base.filledButtonTheme.style),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: control(base.outlinedButtonTheme.style),
      ),
      textButtonTheme: TextButtonThemeData(
        style: control(base.textButtonTheme.style),
      ),
      chipTheme: base.chipTheme.copyWith(padding: space.chipPadding),
      menuTheme: MenuThemeData(
        style: base.menuTheme.style?.copyWith(
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: space.vertical(QSpace.tight)),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: base.menuButtonTheme.style?.copyWith(
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: space.horizontal(QSpace.snug)),
          ),
        ),
      ),
    );
  }

  /// Product verbs select an inherited family instead of styling each button.
  static ButtonStyle action(
    BuildContext context,
    QActionRole role, {
    bool selected = false,
  }) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final tokens = context.qlActions, space = context.qlSpacing;
    final filled = role == QActionRole.primary || role == QActionRole.save;
    final base = (filled
        ? theme.filledButtonTheme.style
        : theme.outlinedButtonTheme.style)!;
    final disabled = scheme.onSurfaceVariant.withValues(alpha: .74);
    final ink = selected
        ? scheme.surface
        : role == QActionRole.save
        ? scheme.onSurface
        : null;
    final padding = switch (role) {
      // Even above and below: the deeper top inset sat the label under the
      // old arch's rise, and one rounded corner leaves the label centred.
      QActionRole.ask => EdgeInsets.symmetric(
        horizontal: space.horizontal(QSpace.roomy),
        vertical: space.vertical(QSpace.snug),
      ),
      QActionRole.pin => EdgeInsets.symmetric(
        horizontal:
            space.horizontal(QSpace.roomy) + space.horizontal(QSpace.tight),
        vertical: space.vertical(QSpace.snug),
      ),
      _ => space.controlPadding,
    };
    return base.copyWith(
      textStyle: WidgetStatePropertyAll(context.qlType.label),
      // Each role keeps its one shape in every state; nothing morphs on press.
      shape: WidgetStatePropertyAll(tokens.shape(role)),
      padding: WidgetStatePropertyAll(padding),
      foregroundColor: ink == null
          ? null
          : WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.disabled) ? disabled : ink,
            ),
      // Selection is the ink fill for every role, save included; an
      // unselected save keeps its tonal fill.
      backgroundColor: role == QActionRole.save || selected
          ? WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.disabled) ||
                      (role == QActionRole.save && !selected)
                  ? QuantlayColors.quietOf(scheme)
                  : scheme.onSurface,
            )
          : null,
      animationDuration: context.qlMotion,
    );
  }

  /// Compact chart annotations retain a full-height keyboard/touch target.
  static ButtonStyle chartControl(BuildContext context) => Theme.of(context)
      .textButtonTheme
      .style!
      .copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 2),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      );

  /// Status filters share the site's metadata face and neutral selected state.
  /// Population/question chips keep their separate data-selection treatment.
  static ChipThemeData metadataFilters(BuildContext context) {
    final scheme = context.qlScheme;
    // The metadata face's small square at rest; selected, the chip theme's
    // rounder tactile form, so a chosen filter's corners move as every
    // chip's do.
    final rest = context.qlActions.unselected;
    final chosen = QuantlayTactileBorder(
      base: context.qlActions.selected,
      palette: context.qlTactile,
    );
    return Theme.of(context).chipTheme.copyWith(
      shape: WidgetStateOutlinedBorder.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) &&
                !states.contains(WidgetState.disabled)
            ? chosen
            : rest,
      ),
      labelStyle: context.qlType.metadata.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: context.qlType.metadata.copyWith(
        color: scheme.surface,
      ),
      selectedColor: scheme.onSurface,
      secondarySelectedColor: scheme.onSurface,
      padding: context.qlSpacing.badgePadding,
      showCheckmark: false,
    );
  }

  /// The translation layer's selection controls (the What if… sheet first):
  /// M3's own filter chips, on the site's scheme and type. A chip has 8 dp
  /// corners on the well's tone, never an edge; chosen, it takes the clay
  /// (secondary) container, its ink and a check. Every other value is M3's
  /// default; the global chip theme keeps the older treatment for the pages
  /// still on it. (The segmented button is M3's everywhere, from the global
  /// theme.)
  static Widget readingSelection({required Widget child}) => Builder(
    builder: (context) => ChipTheme(
      data: ChipThemeData(
        side: BorderSide.none,
        backgroundColor: QuantlaySurfaces.of(context).well,
      ),
      child: child,
    ),
  );

  static ButtonStyle actionLink(BuildContext context) =>
      Theme.of(context).textButtonTheme.style!.copyWith(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        alignment: Alignment.centerLeft,
      );

  /// Housekeeping and tools share navigation ink without changing their
  /// inherited typography, targets or shapes. Ask keeps the accent at rest.
  static ButtonStyle navigationAction(
    BuildContext context, {
    bool emphasized = false,
  }) => _navigationInk(
    context,
    Theme.of(context).textButtonTheme.style!,
    emphasized: emphasized,
  );

  static ButtonStyle navigationIcon(BuildContext context) =>
      _navigationInk(context, Theme.of(context).iconButtonTheme.style!);

  static ButtonStyle _navigationInk(
    BuildContext context,
    ButtonStyle base, {
    bool emphasized = false,
  }) {
    final nav = context.qlNav;
    final wash = context.qlScheme.brightness == Brightness.dark ? 1.0 : .375;
    return base.copyWith(
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return nav.inactive.withValues(alpha: .38);
        }
        return emphasized ||
                states.contains(WidgetState.selected) ||
                states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused) ||
                states.contains(WidgetState.pressed)
            ? nav.selectedLabel
            : nav.inactive;
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return nav.selectedLabel.withValues(alpha: .16 * wash);
        }
        if (states.contains(WidgetState.pressed)) {
          return nav.selectedLabel.withValues(alpha: .12 * wash);
        }
        if (states.contains(WidgetState.hovered)) {
          return nav.selectedLabel.withValues(alpha: .08 * wash);
        }
        return null;
      }),
    );
  }

  /// The navigation large-text fallback control.
  static ButtonStyle navigationSections(BuildContext context) {
    final nav = context.qlNav;
    return Theme.of(context).textButtonTheme.style!.copyWith(
      foregroundColor: WidgetStatePropertyAll(nav.selectedLabel),
      textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed)
            ? nav.hover
            : null,
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: nav.focus, width: 2)
            : BorderSide.none,
      ),
    );
  }
}
