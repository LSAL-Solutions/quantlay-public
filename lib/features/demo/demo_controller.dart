import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../platform/local_preferences.dart';
import 'demo_entry.dart';
import 'demo_panel.dart' show DemoInsets;
import 'demo_script.dart';

/// The guided demo's state: whether it runs and the step it is on, and the
/// parts of the pages its steps point at ([DemoAnchor]s register here). The
/// step is kept for this tab only, so a reload resumes the tour; leaving
/// it forgets it. The page does the moving ([onStep]); the controller only
/// says where.
class DemoController extends ChangeNotifier {
  DemoController({this.entry, this.steps = demoTour});

  /// How the visitor arrived; none, and the landing offers no demo.
  final DemoEntry? entry;
  final List<DemoStep> steps;

  /// Takes the visitor to [DemoStep.place]; the page sets it.
  void Function(DemoStep step)? onStep;

  bool active = false;
  int index = 0;

  /// The step last announced to a screen reader, so each is said once.
  int? announced;

  /// A game is in play (the page says so as each step runs), so the live
  /// step lights Live; else the latest final's who-wins.
  bool live = false;

  /// The part of the page the step lights now.
  String? get anchor => step.anchorFor(live: live);

  static const _kept = 'quantlay.demo.step';

  DemoStep get step => steps[index];
  bool get first => index == 0;
  bool get last => index == steps.length - 1;

  /// The demo the visitor can start: arrived by the contract's address.
  bool get offered => entry != null;

  /// The landing's card holds still while a step points inside it, so the
  /// spotlight does not chase a turning card.
  bool get holdsHero => active && (step.anchor?.startsWith('hero-') ?? false);

  /// Starts on [at] (a step id), else on the arrival's step, else the first.
  void start({String? at}) {
    final i = steps.indexWhere((s) => s.id == (at ?? entry?.step));
    _go(i < 0 ? 0 : i);
  }

  /// A tour this tab was on before a reload, resumed where it was.
  void resume() {
    final kept = readPreference(_kept, session: true);
    if (kept == null || entry == null) return;
    start(at: kept);
  }

  void next() {
    if (!last) _go(index + 1);
  }

  void back() {
    if (!first) _go(index - 1);
  }

  void goTo(int i) => _go(i.clamp(0, steps.length - 1));

  void exit() {
    if (!active) return;
    active = false;
    announced = null;
    removePreference(_kept, session: true);
    notifyListeners();
  }

  void _go(int i) {
    active = true;
    index = i;
    writePreference(_kept, step.id, session: true);
    notifyListeners();
    onStep?.call(step);
  }

  // ------------------------------------------------------------- anchors

  final _anchors = <String, List<BuildContext>>{};

  void register(String id, BuildContext context) =>
      (_anchors[id] ??= []).add(context);

  void unregister(String id, BuildContext context) {
    _anchors[id]?.remove(context);
    if (_anchors[id]?.isEmpty ?? false) _anchors.remove(id);
  }

  /// The part of the page [id] names, as it stands on screen: the newest
  /// one laid out and shown (an offstage copy, such as a closed sheet's,
  /// is passed over). Null when none is.
  Rect? anchorRect(String? id) {
    if (id == null) return null;
    for (final context in (_anchors[id] ?? const <BuildContext>[]).reversed) {
      if (!context.mounted) continue;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      if (_offstage(box)) continue;
      var rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      // Nothing is lit under the page's pinned chrome.
      final cover = DemoInsets.of(context);
      final scroll = context.findAncestorStateOfType<ScrollableState>();
      final port = scroll?.context.findRenderObject();
      if (cover != null &&
          scroll != null &&
          port is RenderBox &&
          port.hasSize) {
        final top =
            port.localToGlobal(Offset.zero).dy + cover(scroll.position.pixels);
        if (rect.top < top) {
          rect = Rect.fromLTRB(rect.left, top, rect.right, rect.bottom);
        }
      }
      if (rect.isEmpty || rect.height <= 0) continue;
      return rect;
    }
    return null;
  }

  static bool _offstage(RenderObject box) {
    for (RenderObject? o = box; o != null; o = o.parent) {
      if (o is RenderOffstage && o.offstage) return true;
    }
    return false;
  }
}

/// The demo, for the pages it points into: the landing's Start demo, and
/// the [DemoAnchor]s its steps point at.
class DemoScope extends InheritedNotifier<DemoController> {
  const DemoScope({
    super.key,
    required DemoController controller,
    required super.child,
  }) : super(notifier: controller);

  static DemoController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DemoScope>()?.notifier;
}
