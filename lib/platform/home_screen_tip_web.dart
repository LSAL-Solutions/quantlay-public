import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'home_screen_tip.dart';

/// Another browser or an app's own web view on iOS: their menus differ and
/// most cannot add to the Home Screen the way Safari does.
final _notSafari = RegExp(
  r'CriOS|FxiOS|EdgiOS|OPiOS|YaBrowser|DuckDuckGo|GSA/|FBAN|FBAV|Instagram|Line/|Snapchat|Twitter|LinkedInApp',
);

HomeScreenTipContext homeScreenTipContext() {
  try {
    final navigator = web.window.navigator;
    final agent = navigator.userAgent;
    final ios =
        RegExp(r'iPhone|iPad|iPod').hasMatch(agent) ||
        (agent.contains('Macintosh') && navigator.maxTouchPoints > 1);
    final standalone =
        web.document.documentElement?.hasAttribute('data-standalone') == true ||
        navigator.getProperty<JSAny?>('standalone'.toJS)?.dartify() == true ||
        web.window.matchMedia('(display-mode: standalone)').matches;
    final safari = agent.contains('Safari') && !_notSafari.hasMatch(agent);
    // Safari 26 freezes the OS version in its agent string; its own
    // version (Version/26) is what says the bar hides Share behind •••.
    final version = int.tryParse(
          RegExp(r'Version/(\d+)').firstMatch(agent)?.group(1) ?? '',
        ) ??
        0;
    return (eligible: ios && safari && !standalone, menuFirst: version >= 26);
  } catch (_) {
    return (eligible: false, menuFirst: false);
  }
}
