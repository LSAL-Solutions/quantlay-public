import 'package:flutter/widgets.dart';

import 'account_controller.dart';

/// The one account controller, above the navigator so every route and every
/// dialog reads the same session.
class QuantlayAccountScope extends InheritedNotifier<AccountController> {
  const QuantlayAccountScope({
    super.key,
    required AccountController controller,
    required super.child,
  }) : super(notifier: controller);
  static AccountController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<QuantlayAccountScope>()
      ?.notifier;
}
