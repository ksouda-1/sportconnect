import 'dart:ui' show PointerDeviceKind;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'l10n/strings.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/match_chat_screen.dart';
import 'screens/match_detail_screen.dart';
import 'screens/matches_screen.dart';
import 'screens/my_matches_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/password_reset_screens.dart';
import 'screens/player_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/rate_screen.dart';
import 'screens/register_screen.dart';
import 'screens/venue_detail_screen.dart';
import 'screens/venues_screen.dart';
import 'state/session.dart';
import 'theme.dart';
import 'widgets/app_shell.dart';
import 'widgets/common.dart';

class SportConnectApp extends StatefulWidget {
  const SportConnectApp({super.key, required this.session, this.initialLocation = '/'});
  final Session session;
  final String initialLocation;

  @override
  State<SportConnectApp> createState() => _SportConnectAppState();
}

class _SportConnectAppState extends State<SportConnectApp> {
  late final GoRouter _router = buildRouter(widget.session, widget.initialLocation);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
        value: widget.session,
        child: Consumer<Session>(
          builder: (context, session, _) => MaterialApp.router(
            routerConfig: _router,
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            scrollBehavior: const _DragScroll(),
            onGenerateTitle: (context) => context.t('app_name'),
            locale: session.locale,
            supportedLocales: supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            // Wait for the saved login before showing pages, so they know who is looking
            builder: (context, child) => switch (session.status) {
              SessionStatus.ready => child!,
              SessionStatus.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
              SessionStatus.offline => Scaffold(
                  body: Center(
                    child: EmptyState(
                      '${context.t('offline_title')}\n${context.t('err_NETWORK')}',
                      icon: Icons.cloud_off,
                      action: FilledButton(onPressed: session.start, child: Text(context.t('retry'))),
                    ),
                  ),
                ),
            },
          ),
        ),
      );
}

/// Rows that scroll sideways can also be dragged with the mouse.
class _DragScroll extends MaterialScrollBehavior {
  const _DragScroll();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}

/// Only paths inside the app, so a crafted link can't send people elsewhere after login.
String safeReturnPath(String? from) =>
    from != null && from.startsWith('/') && !from.startsWith('//') && !['/login', '/register', '/forgot-password', '/reset-password'].any(from.startsWith)
        ? from
        : '/matches';

GoRouter buildRouter(Session session, String initialLocation) => GoRouter(
      initialLocation: initialLocation,
      refreshListenable: session,
      redirect: (context, state) {
        if (session.status != SessionStatus.ready) return null;
        final path = state.uri.path;
        final isAuthPage = path == '/login' || path == '/register' || path == '/forgot-password';
        if (session.isLoggedIn) return isAuthPage ? safeReturnPath(state.uri.queryParameters['from']) : null;
        final needsLogin = ['/my', '/profile', '/notifications', '/players'].any(path.startsWith) ||
            path.endsWith('/rate') ||
            path.endsWith('/chat');
        return needsLogin ? loginPath(state.uri.toString()) : null;
      },
      errorBuilder: (context, state) => Scaffold(
        body: Center(
          child: EmptyState(
            context.t('page_not_found'),
            action: FilledButton(onPressed: () => context.go('/'), child: Text(context.t('go_home'))),
          ),
        ),
      ),
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(path: state.uri.path, child: child),
          routes: [
            _page('/', (_) => const HomeScreen()),
            _page('/matches', (_) => const MatchesScreen(), [
              _page(':id', (s) => MatchDetailScreen(id: s.pathParameters['id']!), [
                _page('rate', (s) => RateScreen(id: s.pathParameters['id']!)),
                _page('chat', (s) => MatchChatScreen(id: s.pathParameters['id']!)),
              ]),
            ]),
            _page('/venues', (_) => const VenuesScreen(), [
              _page(':id', (s) => VenueDetailScreen(id: s.pathParameters['id']!)),
            ]),
            _page('/players/:id', (s) => PlayerScreen(id: s.pathParameters['id']!)),
            _page('/my', (_) => const MyMatchesScreen()),
            _page('/profile', (_) => const ProfileScreen()),
            _page('/notifications', (_) => const NotificationsScreen()),
            _page('/login', (s) => LoginScreen(from: s.uri.queryParameters['from'])),
            _page('/register', (s) => RegisterScreen(from: s.uri.queryParameters['from'])),
            _page('/forgot-password', (s) => ForgotPasswordScreen(email: s.extra is String ? s.extra as String : null)),
            _page('/reset-password', (s) => ResetPasswordScreen(token: s.uri.queryParameters['token'])),
          ],
        ),
      ],
    );

String loginPath(String from) => Uri(path: '/login', queryParameters: {'from': from}).toString();

GoRoute _page(String path, Widget Function(GoRouterState) build, [List<RouteBase> children = const []]) => GoRoute(
      path: path,
      routes: children,
      // Pages swap without a slide animation, as on other websites. The key reloads a page when its id changes.
      pageBuilder: (context, state) => NoTransitionPage(
        key: state.pageKey,
        child: ColoredBox(color: AppColors.turf, child: KeyedSubtree(key: ValueKey(state.uri.path), child: build(state))),
      ),
    );
