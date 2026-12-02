import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';

/// The frame around every page: top bar, and on phones a navigation bar at the bottom.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;

  static const _tabs = [
    ('/matches', 'nav_matches', Icons.sports_soccer),
    ('/venues', 'nav_venues', Icons.stadium_outlined),
    ('/my', 'nav_my', Icons.event_available_outlined),
    ('/profile', 'nav_profile', Icons.person_outline),
  ];

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final current = _tabs.indexWhere((t) => path.startsWith(t.$1));
    const onBar = Colors.white;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.pitch,
        foregroundColor: onBar,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(children: [
          InkWell(
            onTap: () => context.go('/matches'),
            child: const Text('SportConnect',
                style: TextStyle(fontFamily: condensed, fontWeight: FontWeight.w700, fontSize: 24, color: onBar)),
          ),
          if (wide) ...[
            const SizedBox(width: 24),
            for (final (i, tab) in _tabs.indexed)
              Semantics(
                selected: i == current,
                child: TextButton(
                  onPressed: () => context.go(tab.$1),
                  style: TextButton.styleFrom(foregroundColor: onBar),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(width: 3, color: i == current ? AppColors.floodlight : Colors.transparent),
                      ),
                    ),
                    child: Text(context.t(tab.$2)),
                  ),
                ),
              ),
          ],
        ]),
        actions: [
          Tooltip(
            message: context.t('switch_language'),
            excludeFromSemantics: true,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: onBar, minimumSize: const Size(48, 48)),
              onPressed: () => session.setLocale(
                  Locale(Localizations.localeOf(context).languageCode == 'tr' ? 'en' : 'tr')),
              child: Text(
                Localizations.localeOf(context).languageCode == 'tr' ? 'EN' : 'TR',
                semanticsLabel: context.t('switch_language'),
              ),
            ),
          ),
          if (session.isLoggedIn)
            IconButton(
              tooltip: session.unreadCount == 0
                  ? context.t('notifications')
                  : context.t('notifications_unread', {'n': session.unreadCount}),
              onPressed: () => context.go('/notifications'),
              icon: Badge.count(
                count: session.unreadCount,
                isLabelVisible: session.unreadCount > 0,
                backgroundColor: AppColors.floodlight,
                textColor: AppColors.ink,
                child: const Icon(Icons.notifications_outlined),
              ),
            )
          else if (path != '/login')
            TextButton(
              style: TextButton.styleFrom(foregroundColor: onBar),
              onPressed: () => context.go('/login'),
              child: Text(context.t('log_in')),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              backgroundColor: Colors.white,
              // No tab belongs to pages like login; the bar then keeps the first one selected
              selectedIndex: current < 0 ? 0 : current,
              onDestinationSelected: (i) => context.go(_tabs[i].$1),
              destinations: [
                for (final tab in _tabs) NavigationDestination(icon: Icon(tab.$3), label: context.t(tab.$2)),
              ],
            ),
    );
  }
}
