import 'package:flutter/widgets.dart';

import 'build_controller.dart';

class ResearchBuildScope extends InheritedNotifier<ResearchBuildController> {
  const ResearchBuildScope({
    super.key,
    required ResearchBuildController controller,
    required super.child,
  }) : super(notifier: controller);
  static ResearchBuildController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ResearchBuildScope>()
      ?.notifier;
}
