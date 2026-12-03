import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int _version = 0;

  Future<List<AppNotification>> _load(Session session) async {
    final (list, unread) = await session.api.notifications();
    session.setUnread(unread);
    return list;
  }

  Future<void> _open(Session session, AppNotification n) async {
    if (!n.isRead) {
      try {
        await session.api.readNotification(n.id);
        session.setUnread(session.unreadCount > 0 ? session.unreadCount - 1 : 0);
      } on ApiException {
        // Opening the match matters more than the read mark
      }
    }
    if (!mounted) return;
    if (n.matchId != null) context.go('/matches/${n.matchId}${n.type.startsWith('ratings_') ? '/rate' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return PageBody(maxWidth: 760, children: [
      PageTitle(
        context.t('notifications'),
        trailing: session.unreadCount == 0
            ? null
            : ActionButton(
                label: context.t('mark_all_read'),
                kind: ButtonKind.outlined,
                onPressed: () async {
                  await session.api.readAllNotifications();
                  session.setUnread(0);
                  if (mounted) setState(() => _version++);
                },
              ),
      ),
      AsyncView<List<AppNotification>>(
        loadKey: _version,
        load: () => _load(session),
        builder: (context, list) => list.isEmpty
            ? EmptyState(context.t('no_notifications'), icon: Icons.notifications_none)
            : Card(
                child: Column(children: [
                  for (final (i, n) in list.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      onTap: () => _open(session, n),
                      leading: Icon(
                        switch (n.type) {
                          'player_joined' => Icons.person_add_alt,
                          'player_left' => Icons.person_remove_outlined,
                          'ratings_open' || 'ratings_revealed' => Icons.star_outline_rounded,
                          _ => Icons.event_busy_outlined,
                        },
                        color: n.type == 'player_joined' || n.type == 'ratings_open' ? AppColors.ink : AppColors.inkSoft,
                      ),
                      title: Text(
                        context.t(
                          'notif_${n.type}${n.type == 'player_left' && n.late ? '_late' : ''}',
                          {'player': context.playerName(n.playerName)},
                        ),
                        style: TextStyle(fontWeight: n.isRead ? FontWeight.w400 : FontWeight.w700),
                      ),
                      subtitle: Text('${n.venueName}, ${context.day(n.matchStart)}, ${context.time(n.matchStart)}'),
                      trailing: n.isRead
                          ? null
                          : Icon(Icons.circle, size: 12, color: AppColors.bib, semanticLabel: context.t('unread')),
                    ),
                  ],
                ]),
              ),
      ),
    ]);
  }
}
