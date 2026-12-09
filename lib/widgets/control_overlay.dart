import 'package:flutter/material.dart';

/// Some Material controls keep a decorative OverlayPortal mounted even when
/// it paints nothing. Give that portal the control's bounds, so its web
/// semantics layer cannot intercept the rest of a dialog or page.
class ControlOverlay extends StatefulWidget {
  const ControlOverlay({super.key, required this.child});
  final Widget child;
  @override
  State<ControlOverlay> createState() => _ControlOverlayState();
}

class _ControlOverlayState extends State<ControlOverlay> {
  late final entry = OverlayEntry(builder: (_) => widget.child);
  @override
  void didUpdateWidget(ControlOverlay old) {
    super.didUpdateWidget(old);
    entry.markNeedsBuild();
  }

  @override
  void dispose() {
    entry.remove();
    entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: kMinInteractiveDimension,
    width: double.infinity,
    child: Overlay(initialEntries: [entry]),
  );
}
