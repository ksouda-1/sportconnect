import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/match_card.dart';
import '../widgets/player_avatar.dart';

class MatchDetailScreen extends StatelessWidget {
  const MatchDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return PageBody(backTo: '/matches', children: [
      AsyncView<Match>(
        load: () => session.api.match(id),
        reloadOn: session.matchesChanged,
        builder: (context, match) => LayoutBuilder(builder: (context, box) {
          final main = [_Header(match), _Players(match, myId: session.user?.id)];
          final side = [_ActionBox(match, session), _Price(match)];
          if (box.maxWidth < 720) {
            return Column(children: [main.first, ...side, main.last]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: Column(children: main)),
            const SizedBox(width: 16),
            Expanded(flex: 2, child: Column(children: side)),
          ]);
        }),
      ),
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header(this.match);
  final Match match;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Section(children: [
      Text(context.day(match.start), style: text.titleMedium?.copyWith(color: AppColors.inkSoft)),
      Text(
        context.timeRange(match.start, match.end),
        style: text.headlineMedium?.copyWith(fontSize: 44, color: AppColors.pitch),
      ),
      const SizedBox(height: 12),
      Text(match.venueName, style: text.titleLarge),
      const SizedBox(height: 4),
      Text(match.address ?? match.district),
      if (match.pitchType != null) Text(context.pitchType(match.pitchType!)),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        StatusTag(match),
        Tag(match.format),
        if (match.skillLevel != null) Tag(context.t('skill_${match.skillLevel}')),
        if (match.isCampusOnly)
          Tag(context.t('campus_only_of', {'name': match.campus?.name ?? ''}), icon: Icons.school_outlined),
      ]),
      if (match.description != null) ...[
        const SizedBox(height: 16),
        Text(match.description!, style: text.bodyLarge),
      ],
    ]);
  }
}

class _ActionBox extends StatelessWidget {
  const _ActionBox(this.match, this.session);
  final Match match;
  final Session session;

  /// Run an API call, then reload everything that shows matches, also when the call failed
  /// (for example because someone else took the last spot).
  Future<void> _run(BuildContext context, Future<Match> Function() call, String doneKey) async {
    try {
      await call();
      if (context.mounted) showMessage(context, context.t(doneKey));
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, context.errorText(e));
    }
    session.matchesChanged.value++;
  }

  Future<bool> _confirmLeave(BuildContext context) {
    final late = match.start.difference(DateTime.now()) < const Duration(hours: 4);
    return confirm(context,
        title: context.t('leave_question'),
        text: context.t(late ? 'leave_late_text' : 'leave_text'),
        action: context.t('leave'));
  }

  Future<bool> _confirmCancel(BuildContext context) {
    final late = match.start.difference(DateTime.now()) < const Duration(hours: 6);
    return confirm(context,
        title: context.t('cancel_question'),
        text: context.t(late ? 'cancel_late_text' : 'cancel_text'),
        action: context.t('cancel_match'));
  }

  @override
  Widget build(BuildContext context) {
    final action = match.actionFor(session.user);
    final campus = {'name': match.campus?.name ?? ''};
    final reason = switch (action) {
      MatchAction.verifyFirst => context.t('why_verify', campus),
      MatchAction.otherCampus => context.t('why_other_campus', campus),
      MatchAction.full => context.t('why_full'),
      MatchAction.started => context.t('why_started'),
      MatchAction.completed => context.t('why_completed'),
      MatchAction.cancelled => context.t('why_cancelled'),
      _ => null,
    };
    final button = switch (action) {
      MatchAction.join => ActionButton(
          label: context.t('join'),
          onPressed: () => _run(context, () => session.api.joinMatch(match.id), 'joined_done'),
        ),
      MatchAction.leave => ActionButton(
          label: context.t('leave'),
          kind: ButtonKind.danger,
          confirm: () => _confirmLeave(context),
          onPressed: () => _run(context, () => session.api.leaveMatch(match.id), 'left_done'),
        ),
      MatchAction.cancel => ActionButton(
          label: context.t('cancel_match'),
          kind: ButtonKind.danger,
          confirm: () => _confirmCancel(context),
          onPressed: () => _run(context, () => session.api.cancelMatch(match.id), 'cancelled_done'),
        ),
      MatchAction.logIn => FilledButton(
          onPressed: () => context.go(loginPath('/matches/${match.id}')),
          child: Text(context.t('login_to_join')),
        ),
      MatchAction.verifyFirst =>
        FilledButton(onPressed: () => context.go('/profile'), child: Text(context.t('verify_to_join'))),
      _ => null,
    };
    return Section(children: [
      Text(
        context.t('players_count', {'n': match.playerCount, 'max': match.maxPlayers}),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      SpotDots(filled: match.playerCount, total: match.maxPlayers),
      const SizedBox(height: 12),
      if (match.playerCount < match.minPlayers && (match.status == 'open' && !match.hasStarted))
        Text(context.t('min_hint', {'format': match.format, 'n': match.minPlayers})),
      if (reason != null) Text(reason),
      if (button != null) ...[const SizedBox(height: 16), button],
    ]);
  }
}

class _Price extends StatelessWidget {
  const _Price(this.match);
  final Match match;

  @override
  Widget build(BuildContext context) => Section(title: context.t('price_title'), children: [
        Text(context.t('price_pitch', {'price': context.lira(match.price)})),
        const SizedBox(height: 4),
        Text(match.playerCount > 1
            ? context.t('price_each_now', {'price': context.lira(match.pricePerPlayer), 'n': match.playerCount})
            : context.t('price_each_alone')),
        if (match.status == 'open') ...[
          const SizedBox(height: 4),
          Text(context.t('price_each_full', {'price': context.lira(match.price / match.maxPlayers)})),
        ],
        const SizedBox(height: 12),
        Text(context.t('price_note'), style: const TextStyle(color: AppColors.inkSoft)),
      ]);
}

class _Players extends StatelessWidget {
  const _Players(this.match, {this.myId});
  final Match match;
  final String? myId;

  @override
  Widget build(BuildContext context) => Section(title: context.t('players'), children: [
        for (final p in match.players)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: PlayerAvatar(p.fullName),
            title: Text(p.id == myId ? '${p.fullName} (${context.t('you')})' : context.playerName(p.fullName)),
            subtitle: p.position == null && p.skillLevel == null
                ? null
                : Text([
                    if (p.position != null) context.t('position_${p.position}'),
                    if (p.skillLevel != null) context.t('skill_${p.skillLevel}'),
                  ].join(' · ')),
            trailing: p.isHost ? Tag(context.t('host')) : null,
            onTap: () => context.go(p.id == myId ? '/profile' : '/players/${p.id}'),
          ),
      ]);
}
