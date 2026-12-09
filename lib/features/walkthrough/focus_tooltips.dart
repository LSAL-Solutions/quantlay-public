import 'package:flutter/material.dart';

/// Hover stays delayed by the shared theme. Keyboard focus needs the same
/// short explanation immediately, without turning tooltips into a sequence.
class KeyboardTooltips extends StatefulWidget {
  const KeyboardTooltips({super.key, required this.child});
  final Widget child;
  @override
  State<KeyboardTooltips> createState() => _KeyboardTooltipsState();
}

class _KeyboardTooltipsState extends State<KeyboardTooltips> {
  TooltipState? showing;
  void changed() {
    if (showing != null) {
      Tooltip.dismissAllToolTips();
      showing = null;
    }
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
      element,
    ) {
      if (element is StatefulElement && element.state is TooltipState) {
        showing = element.state as TooltipState;
        showing!.ensureTooltipVisible();
        return false;
      }
      return true;
    });
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(changed);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
