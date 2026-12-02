import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'player_avatar.dart';

const _tabs = [
  ('/matches', 'nav_matches'),
  ('/venues', 'nav_venues'),
  ('/my', 'nav_my'),
  ('/profile', 'nav_profile'),
];

/// The frame around every page: on phones, tabs at the bottom. The header is part of each page ([SiteHeader]),
/// because it lies over the photo there.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: child,
        bottomNavigationBar: !isPhone(context)
            ? null
            : Material(
                color: AppColors.night,
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    for (final (to, label) in _tabs)
                      Expanded(
                        child: _Tab(context.t(label), selected: path.startsWith(to), onTap: () => context.go(to)),
                      ),
                  ]),
                ),
              ),
      );
}

class _Tab extends StatelessWidget {
  const _Tab(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(top: BorderSide(width: 3, color: selected ? AppColors.bib : AppColors.line)),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      );
}

/// Logo, pages and account buttons. See-through, so it can lie over a photo.
class SiteHeader extends StatelessWidget {
  const SiteHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final path = GoRouterState.of(context).uri.path;
    final phone = isPhone(context);
    final language = Localizations.localeOf(context).languageCode;
    return Material(
      type: MaterialType.transparency,
      child: Content(
        child: SizedBox(
          height: phone ? 60 : 76,
          child: Row(children: [
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => context.go('/matches'),
                child: Text('SportConnect', style: display(phone ? 28 : 32)),
              ),
            ),
            const Spacer(),
            if (!phone)
              // The profile is behind the round button with the initials
              for (final (to, label) in _tabs.take(3))
                Semantics(
                  selected: path.startsWith(to),
                  child: TextButton(
                    onPressed: () => context.go(to),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(width: 3, color: path.startsWith(to) ? AppColors.bib : Colors.transparent),
                        ),
                      ),
                      child: Text(context.t(label)),
                    ),
                  ),
                ),
            if (!phone) const SizedBox(width: 12),
            Tooltip(
              message: context.t('switch_language'),
              excludeFromSemantics: true,
              child: TextButton(
                onPressed: () => session.setLocale(Locale(language == 'tr' ? 'en' : 'tr')),
                child: Text(language == 'tr' ? 'EN' : 'TR', semanticsLabel: context.t('switch_language')),
              ),
            ),
            if (session.isLoggedIn) ...[
              IconButton(
                tooltip: session.unreadCount == 0
                    ? context.t('notifications')
                    : context.t('notifications_unread', {'n': session.unreadCount}),
                color: AppColors.ink,
                onPressed: () => context.go('/notifications'),
                icon: Badge.count(
                  count: session.unreadCount,
                  isLabelVisible: session.unreadCount > 0,
                  backgroundColor: AppColors.bib,
                  textColor: AppColors.onBib,
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
              if (!phone)
                IconButton(
                  tooltip: context.t('nav_profile'),
                  onPressed: () => context.go('/profile'),
                  icon: PlayerAvatar(session.user!.fullName),
                ),
            ] else if (path != '/login')
              TextButton(onPressed: () => context.go('/login'), child: Text(context.t('log_in'))),
          ]),
        ),
      ),
    );
  }
}
