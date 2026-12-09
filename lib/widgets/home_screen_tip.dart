import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/home_screen_tip.dart';
import '../platform/local_preferences.dart';
import '../theme.dart';

/// "Quantlay on your Home Screen" (owner 2026-09-30, "add tip"): Safari's
/// bars cannot shrink or clear over this page, and the Home Screen app has
/// none, so iPhone and iPad Safari readers are told how to add it: once,
/// after they have used the site for a moment, above the Ask pill. iOS lets
/// no page add itself, so the card only says where Safari keeps the step.
/// "Not now" returns it in a week; "Got it" retires it on this device.
class HomeScreenTip extends StatefulWidget {
  const HomeScreenTip({
    super.key,
    this.where = homeScreenTipContext,
    this.read = readPreference,
    this.write = writePreference,
    this.delay = const Duration(seconds: 20),
    this.now = DateTime.now,
    this.lift = 0,
  });

  /// Room kept below the card: on a phone the Ask pill is drawn by the page
  /// layout over this spot, so the card stands above it.
  final double lift;
  final HomeScreenTipContext Function() where;
  final String? Function(String key) read;
  final bool Function(String key, String value) write;
  final Duration delay;
  final DateTime Function() now;

  static const storageKey = 'quantlay.homeScreenTip';
  static const later = Duration(days: 7);

  @override
  State<HomeScreenTip> createState() => _HomeScreenTipState();
}

class _HomeScreenTipState extends State<HomeScreenTip> {
  late final HomeScreenTipContext place = widget.where();
  Timer? wait;
  bool shown = false;

  @override
  void initState() {
    super.initState();
    if (!place.eligible) return;
    final saved = widget.read(HomeScreenTip.storageKey) ?? '';
    if (saved == 'done') return;
    final until = int.tryParse(saved.startsWith('later:') ? saved.substring(6) : '');
    if (until != null && widget.now().millisecondsSinceEpoch < until) return;
    wait = Timer(widget.delay, () {
      if (mounted) setState(() => shown = true);
    });
  }

  @override
  void dispose() {
    wait?.cancel();
    super.dispose();
  }

  void _close({required bool forever}) {
    widget.write(
      HomeScreenTip.storageKey,
      forever
          ? 'done'
          : 'later:${widget.now().add(HomeScreenTip.later).millisecondsSinceEpoch}',
    );
    setState(() => shown = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!shown) return const SizedBox.shrink();
    final scheme = context.qlScheme, text = context.qlText;
    final quiet = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    WidgetSpan mark(IconData icon, String label) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Semantics(
        label: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Icon(icon, size: 18, color: scheme.onSurface),
        ),
      ),
    );
    final steps = place.menuFirst
        ? [
            const TextSpan(text: 'In Safari, tap '),
            mark(Icons.more_horiz, 'the ••• button'),
            const TextSpan(text: ', then Share '),
            mark(Icons.ios_share, 'Share'),
            const TextSpan(text: ', then Add to Home Screen.'),
          ]
        : [
            const TextSpan(text: 'Tap Share '),
            mark(Icons.ios_share, 'Share'),
            const TextSpan(text: ' in Safari, then Add to Home Screen.'),
          ];
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 8 + widget.lift),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Material(
          key: const ValueKey('home-screen-tip'),
          color: scheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.qlShapes.lg),
          ),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.add_to_home_screen, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                'Quantlay on your Home Screen',
                                style: text.titleSmall,
                              ),
                              Text(
                                'Full screen, no browser bars.',
                                style: quiet,
                              ),
                              Text.rich(TextSpan(children: steps), style: quiet),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        key: const ValueKey('home-screen-tip-later'),
                        onPressed: () => _close(forever: false),
                        child: const Text('Not now'),
                      ),
                      TextButton(
                        key: const ValueKey('home-screen-tip-done'),
                        onPressed: () => _close(forever: true),
                        child: const Text('Got it'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
