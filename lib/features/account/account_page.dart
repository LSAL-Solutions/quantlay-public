import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/section_tabs.dart';
import '../builds/build_scope.dart';
import '../explorer/explorer_controller.dart';
import '../navigation/section_router.dart';
import '../reading/reading_sections.dart';
import 'account_controller.dart';
import 'account_reading.dart';
import '../walkthrough/reading_guide.dart';
import 'account_scope.dart';
import 'account_widgets.dart';
import 'account_preferences_panel.dart';
import 'sign_in_page.dart';

const accountSections = [
  'Profile & credit',
  'Access & data',
  'Contribution',
  'Compute & runs',
  'Preferences',
  'Support',
  'Privacy & delete',
];
const _sectionKeys = [
  'profile',
  'access',
  'contribution',
  'compute',
  'preferences',
  'support',
  'privacy',
];

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.navigation,
    required this.explorer,
  });
  final SectionNavigation navigation;
  final ExplorerController explorer;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final scroll = ScrollController();
  final preferencesAnchor = GlobalKey();
  int section = 1;
  bool signingOut = false;
  String? error;
  @override
  void initState() {
    super.initState();
    readRoute();
    widget.navigation.addListener(readRoute);
  }

  void readRoute() {
    if (widget.navigation.uri.path != '/account') return;
    final target = _sectionKeys.indexOf(
      widget.navigation.uri.queryParameters['section'] ?? 'access',
    );
    if (target >= 0 && target != section) setState(() => section = target);
  }

  void select(int value) {
    setState(() => section = value);
    widget.navigation.restore(
      widget.navigation.uri.replace(
        queryParameters: {
          ...widget.navigation.uri.queryParameters,
          'section': _sectionKeys[value],
        },
      ),
    );
    if (value == 4) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && preferencesAnchor.currentContext != null) {
          Scrollable.ensureVisible(
            preferencesAnchor.currentContext!,
            alignment: .05,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : context.qlStoryMotion,
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new navigation takes the listener; the one handed back is let go.
    if (oldWidget.navigation != widget.navigation) {
      oldWidget.navigation.removeListener(readRoute);
      widget.navigation.addListener(readRoute);
    }
  }

  @override
  void dispose() {
    widget.navigation.removeListener(readRoute);
    scroll.dispose();
    super.dispose();
  }

  Future<void> signOut(AccountController account) async {
    setState(() {
      signingOut = true;
      error = null;
    });
    try {
      await account.signOut();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not sign out. Your session is still open; try again.',
        );
      }
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  Widget text(String value, {bool quiet = false}) =>
      Text(value, style: quiet ? context.qlType.caption : context.qlType.body);
  Widget action(String label, VoidCallback onPressed) => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton(onPressed: onPressed, child: Text(label)),
  );
  Widget interests(AccountController account) => Wrap(
    spacing: context.qlSpacing.horizontal(QSpace.tight),
    runSpacing: context.qlSpacing.vertical(QSpace.tight),
    children: [
      for (final label in AccountController.interestOptions)
        FilterChip(
          label: Text(label),
          selected: account.interests.contains(label),
          onSelected: (on) => account.setInterests({
            ...account.interests.where((i) => i != label),
            if (on) label,
          }),
        ),
    ],
  );

  Widget identity(AccountController account) {
    final who = account.principal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          backgroundColor: QuantlayColors.quietOf(context.qlScheme),
          foregroundColor: context.qlScheme.onSurface,
          child: who == null
              ? const Icon(Icons.person_outline)
              : Text(who.initials, style: context.qlType.label),
        ),
        SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.vertical(QSpace.hair),
            children: [
              Text(
                who?.displayName ?? who?.email ?? 'Your account',
                style: context.qlType.label,
              ),
              Text(
                who == null ? 'Signed out' : 'Signed in',
                style: context.qlType.kicker,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> content(AccountController account) {
    final who = account.principal;
    final builds = ResearchBuildScope.maybeOf(context);
    return switch (section) {
      0 => [
        text(who?.displayName ?? 'Your profile'),
        AccountDetailRow(
          title: 'Email',
          description: who?.email ?? 'Sign in to see your account details.',
        ),
        const Divider(height: 1),
        text('What you bring'),
        interests(account),
        text(
          'Interests are saved on this device. They are not contributor permissions or public credit.',
          quiet: true,
        ),
        if (who == null)
          action('Sign in', () => showSignIn(context, widget.navigation)),
      ],
      1 => [
        AccountDetailRow(
          title: 'Sign-in method',
          description: who == null
              ? 'You are reading without an account.'
              : account.provider.method,
          state: who == null ? 'Signed out' : 'Connected',
          action: who == null
              ? OutlinedButton(
                  onPressed: () => showSignIn(context, widget.navigation),
                  child: const Text('Sign in'),
                )
              : null,
        ),
        const Divider(height: 1),
        const AccountDetailRow(
          title: 'GitHub',
          description: 'GitHub linking is not connected yet.',
          state: 'Not linked',
        ),
        const Divider(height: 1),
        const AccountDetailRow(
          title: 'Working data',
          description: 'No private datasets or signed access grants are connected to this account.',
          state: 'Not available',
        ),
        const Divider(height: 1),
        const AccountDetailRow(
          title: 'API key',
          description: 'Personal API access is not available yet. No key has been issued.',
          state: 'Not issued',
        ),
        const Divider(height: 1),
        text(
          'Published forecasts and briefs remain open. Private data access will appear here only when a real grant is available.',
          quiet: true,
        ),
      ],
      2 => [
        text('Bring a question, a test, or a correction.'),
        text(
          'The Guild publishes its open questions and the evidence behind its work. Contributor credit is attached to published work; this account has no linked contribution register yet.',
          quiet: true,
        ),
        interests(account),
      ],
      3 => [
        AccountDetailRow(
          title: 'Research builds on this device',
          description: who == null
              ? 'Saved in this browser as a guest.'
              : 'Saved in this browser under your account.',
          state: '${builds?.visible.length ?? 0} builds',
        ),
        if (builds != null && builds.visible.isNotEmpty) ...[
          const Divider(height: 1),
          for (final build in builds.visible.take(5))
            AccountDetailRow(
              title: build.name,
              description:
                  '${build.clauses.length} saved conditions · revision ${build.revision}',
            ),
        ],
        const Divider(height: 1),
        const AccountDetailRow(
          title: 'Personal compute allocation',
          description: 'No personal run budget is connected. Published simulations are already saved.',
          state: 'Not assigned',
        ),
      ],
      4 => [
        text('Your reading preferences apply across the site.'),
        text(
          'Change their controls in the preferences panel. They stay on this device and never alter the saved population.',
          quiet: true,
        ),
      ],
      5 => [
        text('Give the work more room.'),
        text(
          'Support is for data, compute and review. Funding goals explain what each would buy. Donations are not open yet.',
          quiet: true,
        ),
        text(
          'Every published forecast, brief and recorded result remains available to everyone.',
          quiet: true,
        ),
        action(
          'Support the work',
          () => widget.navigation.openUtility('/support'),
        ),
      ],
      _ => [
        text('What this device keeps'),
        text(
          'Saved builds, reading preferences and your chosen interests remain in this browser. A signed-in session identifies which local builds belong to you.',
          quiet: true,
        ),
        text(
          'Signing out ends the session and leaves your saved work here. Clearing browser site data removes local work and preferences; it does not delete a server account.',
          quiet: true,
        ),
        const Divider(height: 1),
        const AccountDetailRow(
          title: 'Delete account',
          description: 'Account deletion is not connected in this interface. No deletion is performed by these controls.',
          state: 'Unavailable',
        ),
        if (who != null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: signingOut ? null : () => signOut(account),
              child: Text(signingOut ? 'Signing out…' : 'Sign out'),
            ),
          ),
        if (error != null) Semantics(liveRegion: true, child: text(error!)),
      ],
    };
  }

  /// The account as the game page lays itself out: who is reading on a
  /// card, the sections as tabs on the page with their caption beneath, and
  /// the chosen section under its kicker on a card of its own.
  Widget hub(AccountController account) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.base,
    children: [
      ReadingRegion(
        topic: accountIdentity,
        child: ReadingCard(child: identity(account)),
      ),
      ReadingRegion(
        topic: accountNavigation,
        child: SectionTabs(
          labels: accountSections,
          index: section,
          caption: 'Account sections · Choose what to inspect.',
          onChanged: select,
        ),
      ),
      ReadingRegion(
        topic: accountContent,
        child: ReadingSection(
          kicker: accountSections[section],
          child: ReadingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.qlSpacing.vertical(QSpace.snug),
              children: content(account),
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final account = QuantlayAccountScope.maybeOf(context)!;
    return AccountFrame(
      title: 'Your account',
      eyebrow: 'Keep your work · Choose how you read',
      navigation: widget.navigation,
      scroll: scroll,
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final preferencePanel = ReadingRegion(
              topic: accountPreferences,
              child: AccountPreferencesPanel(
                key: preferencesAnchor,
                repository: widget.explorer.repository,
                paths: widget.explorer.bundle?.paths.length ?? 512,
              ),
            );
            if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                1180) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.qlSpacing.vertical(QSpace.base),
                children: [hub(account), preferencePanel],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: hub(account)),
                SizedBox(width: context.qlSpacing.horizontal(QSpace.base)),
                Expanded(flex: 4, child: preferencePanel),
              ],
            );
          },
        ),
      ],
    );
  }
}
