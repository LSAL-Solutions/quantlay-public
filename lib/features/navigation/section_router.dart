import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../platform/phone_build.dart';

/// Primary sections have URLs; each branch's Navigator owns its detail stack.
class SectionNavigation extends ChangeNotifier {
  /// [phone]: the phone app, which has no front door (owner 2026-10-15: "the
  /// phone app should land on this week page and not the landing"): the
  /// landing is the site's way of sending a visitor to the app, and a reader
  /// in the app is already there, so `/` is the week. By default it is the
  /// build's own say ([phoneBuild]); a web build and the tests keep the front
  /// door.
  SectionNavigation({bool? phone}) : phone = phone ?? phoneBuild {
    uri = Uri(path: this.phone ? paths.first : '/');
  }
  final bool phone;

  /// The landing page lives at the root; the week has its own address.
  static const paths = [
    '/week',
    '/games',
    // What if, retired 2026-09-29: the path keeps its place so the sections
    // after it keep their numbers; [restore] sends it to Games.
    '/what-if',
    // What happened, retired 2026-09-29: a final is the game page's settled
    // state; [restore] sends the old address there.
    '/what-happened',
    // The guild, retired 2026-09-29: kept in place for the numbering;
    // [restore] sends it to the landing.
    '/guild',
    '/support',
    '/model',
    '/sign-in',
    '/account',
    '/',
  ];

  /// The landing page's section: the site's front door at `/`.
  static const landing = 9;

  /// What if's old address, kept only to send it on.
  static const retired = '/what-if';
  late Uri uri;
  int get selected => paths.indexOf(uri.path).clamp(0, paths.length - 1);

  /// How the current location was reached. A return (browser back or
  /// forward, or an in-app "Back to") goes back to the place the reader
  /// left; anything else is forward, to the top of the new body.
  bool returning = false;

  /// The return came from the browser's own history, whose back gesture
  /// the platform animates itself.
  bool fromHistory = false;

  void restore(Uri value, {bool returning = false, bool fromHistory = false}) {
    // An old What if address opens Games on the game it named, where What
    // if is the game page's sheet.
    if (value.path == retired || value.path == '/what-happened') {
      value = value.replace(path: paths[1]);
    }
    // The week has its page again (owner 2026-10-05, the board's "This
    // week"): /week stays.
    // The guild's old address opens the front door.
    if (value.path == '/guild') value = Uri(path: '/');
    var next = paths.contains(value.path) ? value : value.replace(path: '/');
    // The phone app's front door is the week, whichever way `/` was asked
    // for: the platform's first route, the logo, an address that names
    // nothing.
    if (phone && next.path == '/') next = next.replace(path: paths.first);
    if (next == uri) return;
    this.returning = returning || fromHistory;
    this.fromHistory = fromHistory;
    uri = next;
    notifyListeners();
  }

  void show(int section, {String? game}) {
    if (section < 0 || section >= paths.length) return;
    // The front door carries no game and no return.
    if (section == landing) return restore(Uri(path: '/'));
    final query = {...uri.queryParameters, 'game': ?game};
    if (section < 6) {
      for (final key in ['from', 'room', 'read', 'era', 'section']) {
        query.remove(key);
      }
    }
    if (game != null && game != uri.queryParameters['game']) {
      query.remove('view');
    }
    // The week is What happened's own, and a game names its own week.
    if (section != 3 || game != null) query.remove('week');
    restore(Uri(path: paths[section], queryParameters: query));
  }

  /// What happened's week in the address (`/what-happened?week=1`), so a
  /// settled week can be sent. Each choice is a history entry, and back
  /// returns to the week before. The week names its own games, so a game
  /// the address carried is left out.
  void reviewWeek(int week) {
    if (selected != 3) return;
    restore(
      uri.replace(
        queryParameters: {
          for (final e in uri.queryParameters.entries)
            if (e.key != 'game') e.key: e.value,
          'week': '$week',
        },
      ),
    );
  }

  Uri get secondaryReturn {
    final from = Uri.tryParse(uri.queryParameters['from'] ?? '');
    if (from != null &&
        !from.hasScheme &&
        !from.hasAuthority &&
        paths.contains(from.path) &&
        from.path != uri.path) {
      return from;
    }
    return Uri(
      path: '/games',
      queryParameters: {'game': ?uri.queryParameters['game']},
    );
  }

  Uri get modelReturn => secondaryReturn;

  /// Utility pages share the mounted shell and carry a safe return URL.
  void openUtility(String path, {String? game, bool keepReturn = false}) {
    if (!paths.contains(path) || uri.path == path) return;
    final origin = keepReturn && selected >= 6 ? secondaryReturn : uri;
    restore(
      Uri(
        path: path,
        queryParameters: {
          'game': ?game ?? uri.queryParameters['game'],
          'from': origin.toString(),
        },
      ),
    );
  }

  void openModel({String? game}) => openUtility('/model', game: game);
  void openSignIn() => openUtility('/sign-in');
  void openAccount({bool afterSignIn = false}) {
    if (afterSignIn && secondaryReturn.path == '/account') {
      restore(secondaryReturn, returning: true);
    } else {
      openUtility('/account', keepReturn: afterSignIn);
    }
  }

  void closeUtility() => restore(secondaryReturn, returning: true);

  void modelRoom(String room) => restore(
    uri.replace(queryParameters: {...uri.queryParameters, 'room': room}),
  );
  void closeModel() => restore(modelReturn, returning: true);
}

/// Footer destinations use the same persistent shell and browser history.
class SectionNavigationScope extends InheritedNotifier<SectionNavigation> {
  const SectionNavigationScope({
    super.key,
    required SectionNavigation navigation,
    required super.child,
  }) : super(notifier: navigation);
  static SectionNavigation? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SectionNavigationScope>()
      ?.notifier;
}

class SectionRouteParser extends RouteInformationParser<Uri> {
  const SectionRouteParser();
  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) =>
      SynchronousFuture(routeInformation.uri);
  @override
  RouteInformation restoreRouteInformation(Uri configuration) =>
      RouteInformation(uri: configuration);
}

class SectionRouter extends RouterDelegate<Uri>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  SectionRouter({required this.navigation, required this.builder}) {
    navigation.addListener(notifyListeners);
  }
  final SectionNavigation navigation;
  final WidgetBuilder builder;
  @override
  final navigatorKey = GlobalKey<NavigatorState>();
  @override
  Uri get currentConfiguration => navigation.uri;
  @override
  Future<void> setNewRoutePath(Uri configuration) async =>
      navigation.restore(configuration, fromHistory: true);
  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage<void>(
        key: const ValueKey('quantlay-shell'),
        child: builder(context),
      ),
    ],
    onDidRemovePage: (_) {},
  );
  @override
  void dispose() {
    navigation.removeListener(notifyListeners);
    super.dispose();
  }
}

/// Pages retain their standalone headers when opened outside the shared shell.
class PersistentShellScope extends InheritedWidget {
  const PersistentShellScope({super.key, required super.child});
  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PersistentShellScope>() !=
      null;
  @override
  bool updateShouldNotify(PersistentShellScope old) => false;
}
