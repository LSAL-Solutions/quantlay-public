import 'features/picks/picks.dart';
import 'dart:async';
import 'platform/quantlay_config.dart';
import 'platform/access_pass.dart';
import 'platform/preferences_service.dart';
import 'backend/backend_feed.dart';
import 'platform/boot_diagnostics.dart' show BootHeld;

import 'platform/device.dart';
import 'widgets/site_action.dart';
import 'widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show LiquidGlassWidgets;
import 'features/navigation/section_router.dart';
import 'features/walkthrough/focus_tooltips.dart';
import 'layout/spacing.dart';
import 'features/builds/build_controller.dart';
import 'features/builds/build_scope.dart';

import 'widgets/scroll_field.dart';
import 'layout/compact_layout.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Priority, SchedulerBinding;
import 'platform/boot_trail.dart';
import 'platform/main_thread_decode.dart';
import 'platform/renderer_scripts.dart';
import 'features/calculations/forecast_calculator.dart' show ForecastCalculator;
import 'features/markets/market_memory.dart';
import 'package:flutter/semantics.dart';

import 'page.dart';
import 'dev/pigment_game_preview.dart';
import 'features/account/account_controller.dart';
import 'features/account/reader_preferences.dart';
import 'features/account/account_provider.dart';
import 'features/account/account_session.dart';
import 'features/account/auth0_account_provider.dart';
import 'features/account/session_account_provider.dart';
import 'features/account/account_scope.dart';
import 'features/live/game_live_activities.dart';
import 'features/live/live_feed.dart';
import 'features/live/live_forecast_repository.dart';
import 'platform/dev_reload.dart';
import 'platform/frame_readout.dart';
import 'features/explorer/explorer_repository.dart';
import 'theme.dart';

/// A phone's page is reclaimed in the background by what it holds. What can
/// be made again is let go as the page leaves view: the decoded images,
/// the calculation worker when nothing waits on it (a fresh one registers
/// its dataset on the next ask), and the ladders, readings and results
/// derived from a held population.
void releaseWhileHidden() {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  if (ForecastCalculator.shared.idle) ForecastCalculator.shared.dispose();
  releaseDerivedMarketMemory();
}

// Keep web semantics active for keyboard, screen readers, and browser checks.
SemanticsHandle? _semantics;
void main() {
  bootTrail('dart main');
  // A build for a site behind Cloudflare Access (the lab) carries its service token on every request to it.
  installAccessPass();
  WidgetsFlutterBinding.ensureInitialized();
  // A phone keeps at most 48 MB, or 200, of the decoded images a scroll has
  // passed; the framework's default holds 100 MB. Images on screen stay
  // held by the widgets showing them whatever the limit.
  if (MainThreadDecode.limited) {
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = 24 << 20
      ..maximumSize = 100;
  }
  if (kIsWeb) {
    _semantics ??= SemanticsBinding.instance.ensureSemantics();
  }
  if (kDebugMode && kIsWeb) connectDevelopmentReload();
  // The iOS app's floating chrome is Liquid Glass (QGlassSurface): its shaders warm while the first frame builds, and
  // the glass reads the app's own light or dark, not the phone's.
  if (QGlassSurface.platform) {
    unawaited(LiquidGlassWidgets.initialize());
    runApp(LiquidGlassWidgets.wrap(child: const QuantlayApp(), brightnessResolver: Theme.maybeBrightnessOf));
  } else {
    runApp(const QuantlayApp());
  }
  WidgetsBinding.instance.addPostFrameCallback((_) => bootTrail('first frame'));
  // A desktop fetches the explorer renderers at idle after its first frame;
  // a phone fetches each the first time a view mounts it, so a page that
  // shows none of them never parses them.
  if (kIsWeb && !MainThreadDecode.limited) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => SchedulerBinding.instance.scheduleTask(
        RendererScripts.prefetchAll,
        Priority.idle,
      ),
    );
  }
  // The decoded images the app holds and the frames it drew, every second,
  // beside the page's heartbeat: the recovery page shows what grew before a
  // kill, and whether anything drew while nothing moved. Each frame is also
  // stamped for the page's watchdog.
  if (kIsWeb) {
    var frames = 0;
    WidgetsBinding.instance.addPersistentFrameCallback((_) {
      frames++;
      bootFrame();
    });
    // A phone reads its gauge every five seconds, and no page reads it
    // while hidden: a hidden page draws nothing, and the reading would
    // only spend what the page is being reclaimed for.
    final period = Duration(seconds: MainThreadDecode.limited ? 5 : 1);
    Timer.periodic(period, (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle == AppLifecycleState.hidden ||
          lifecycle == AppLifecycleState.paused) {
        frames = 0;
        return;
      }
      final cache = PaintingBinding.instance.imageCache;
      final held = BootHeld.gauge;
      bootGauge(
        'img ${(cache.currentSizeBytes / 1048576).round()}MB/${cache.currentSize} '
        'live ${cache.liveImageCount} · $frames frames/${period.inSeconds}s'
        '${held == null ? '' : ' · $held'}',
      );
      frames = 0;
    });
  }
}

class QuantlayApp extends StatefulWidget {
  const QuantlayApp({
    super.key,
    this.initialThemeMode = ThemeMode.light,
    this.initialAppearance,
    this.explorerRepository,
    this.accountProvider,
    this.preferences,
  });

  /// The reader's stored preferences; the browser's storage when null.
  final PreferencesService? preferences;
  final ExplorerRepository? explorerRepository;

  /// The sign-in service. The isolated password build uses a same-origin
  /// provider; other builds require an explicitly configured service.
  final AccountProvider? accountProvider;
  final ThemeMode initialThemeMode;
  final QuantlayAppearance? initialAppearance;
  @override
  State<QuantlayApp> createState() => _QuantlayAppState();
}

class _QuantlayAppState extends State<QuantlayApp> with WidgetsBindingObserver {
  final navigation = SectionNavigation();
  /// The reader's stored preferences: one service for the app.
  late final preferences =
      widget.preferences ?? const LocalPreferencesService();
  late final readerPreferences = ReaderPreferences(preferences: preferences);
  late final readerPicks = ReaderPicks(preferences: preferences);
  /// The running site reads the backend (`lib/backend`); injected fixtures (tests, previews) read what they hold.
  /// A native build reads its site's ([QuantlayConfig.origin]).
  late final hosted = widget.explorerRepository == null && QuantlayConfig.hosted;
  late final router = SectionRouter(
    navigation: navigation,
    builder: (_) =>
        kDebugMode && Uri.base.queryParameters['design'] == 'game-cards'
        ? const PigmentGamePreview()
        : QuantlayPage(
            navigation: navigation,
            explorerRepository: widget.explorerRepository,
          ),
  );
  late final research = ResearchBuildController(
      preferences: preferences,
    repository: widget.explorerRepository,
  );
  void researchAccountChanged() =>
      research.bindOwner(account.principal?.id ?? 'guest');
  late final liveFeed = LiveFeedRepository(
    source: hosted ? BackendFeedSource() : null,
    liveForecasts: hosted ? LiveForecastRepository() : null,
  );
  // The shadow queue's count, read from the same feed once a minute.
  late final account = AccountController(preferences: preferences, 
    provider: _accountProvider(),
  );

  /// Auth0 when the build names a tenant (owner 2026-09-30), else none. The chat reads
  /// the signed-in person's token through [AccountSession].
  AccountProvider _accountProvider() {
    final provider =
        widget.accountProvider ??
        (QuantlayConfig.sessionAuth ? SessionAccountProvider() : null) ??
        Auth0AccountProvider.fromConfig() ??
        const UnconnectedAccountProvider();
    AccountSession.accessToken = provider is RedirectAccountProvider
        ? provider.accessToken
        : null;
    return provider;
  }
  late QuantlayAppearance appearance =
      widget.initialAppearance ??
      QuantlayAppearance.parse(preferences.read('quantlay.appearance.v1')) ??
      QuantlayAppearance.fromMode(widget.initialThemeMode);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    liveFeed.start();
    // The games still on the Lock Screen from before, kept current again, beside the app's live count for who wins.
    unawaited(GameLiveActivities.shared.restore(
      count: (gameId) => liveFeed.liveSummaries.summaryOf(gameId)?.winHome,
    ));
    // The shadow queue's state is not read: no queue writes it, and each
    // poll was a missing file (owner, 2026-09-27: remove). Its readout shows
    // no count, as it did while the file was missing.
    research.bindOwner('guest', initial: true);
    account.addListener(researchAccountChanged);
    account.start();
    readerPreferences.addListener(preferencesChanged);
    final stored = preferences.read('quantlay.appearance.v1');
    if (stored != null &&
        QuantlayAppearance.parse(stored) != null &&
        stored != appearance.name) {
      preferences.write('quantlay.appearance.v1', appearance.name);
    }
  }

  /// The reader's motion switch moves the theme's own animation with it.
  void preferencesChanged() {
    if (mounted) setState(() {});
  }

  // The live feed polls only while the page can be seen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        liveFeed.pausePolling();
        if (MainThreadDecode.limited) releaseWhileHidden();
      case AppLifecycleState.resumed:
      case AppLifecycleState.inactive:
        liveFeed.resumePolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    router.dispose();
    navigation.dispose();
    liveFeed.dispose();
    account.removeListener(researchAccountChanged);
    readerPreferences.removeListener(preferencesChanged);
    research.dispose();
    account.dispose();
    readerPreferences.dispose();
    super.dispose();
  }

  void setAppearance(QuantlayAppearance value) {
    setState(() => appearance = value);
    preferences.write('quantlay.appearance.v1', value.name);
  }

  /// The browser's bar and the app switcher in the top chrome's ground for
  /// the appearance shown, so the bar runs into the header as one piece
  /// (Web Interface Guidelines: theme-color matches the page). Unset, the
  /// web build took the theme's primary colour.
  Color barColor(BuildContext context) {
    final dark = switch (appearance.mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        (MediaQuery.maybePlatformBrightnessOf(context) ??
                WidgetsBinding.instance.platformDispatcher.platformBrightness) ==
            Brightness.dark,
    };
    return (dark ? QuantlayTheme.dark : QuantlayTheme.light)
        .extension<QuantlaySurfaces>()!
        .chrome;
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Quantlay: NFL game forecasts, from the players up',
    color: barColor(context),
    // No ribbon in any build: the page is the product even in development.
    debugShowCheckedModeBanner: false,
    theme: QuantlayTheme.light,
    darkTheme: QuantlayTheme.dark,
    themeMode: appearance.mode,
    themeAnimationDuration:
        (readerPreferences.reducedMotion ||
            (MediaQuery.maybeOf(context)?.disableAnimations ??
                WidgetsBinding
                    .instance
                    .platformDispatcher
                    .accessibilityFeatures
                    .disableAnimations))
        ? Duration.zero
        : const Duration(milliseconds: 200),
    themeAnimationCurve: Curves.easeOutCubic,
    builder: (context, child) => QDeviceInsets(
      child: QuantlayThemeMode(
      appearance: appearance,
      onChanged: setAppearance,
      child: QuantlayAccountScope(
        controller: account,
        child: ResearchBuildScope(
          controller: research,
          child: QuantlayLiveScope(
            repository: liveFeed,
            child: ReaderPreferencesScope(
              controller: readerPreferences,
              child: ReaderMotion(
                preferences: readerPreferences,
                child: QuantlaySpacingScope(
                  child: QuantlayTypographyScope(
                    child: QActionExperienceScope(
                      child: FrameReadoutHost(
                        child: KeyboardTooltips(
                          child: PicksScope(
                            picks: readerPicks,
                            child: QCompactControlTheme(child: child!),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    ),
    scrollBehavior: const QuantlayScrollBehavior(),
    routerDelegate: router,
    routeInformationParser: const SectionRouteParser(),
  );
}
