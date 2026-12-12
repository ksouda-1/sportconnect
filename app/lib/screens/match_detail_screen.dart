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
import '../util/line_up.dart';
import '../util/share.dart';
import '../widgets/common.dart';
import '../widgets/fixtures.dart';
import '../widgets/player_avatar.dart';
import '../widgets/shirt.dart';
import '../widgets/venue_photo.dart';

/// A match: when and where, the line-up on the pitch, and joining or leaving.
class MatchDetailScreen extends StatefulWidget {
  const MatchDetailScreen({super.key, required this.id});
  final String id;

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return AsyncView<Match>(
      load: () => session.api.match(widget.id),
      reloadOn: session.matchesChanged,
      around: (child) => PageBody(children: [child]),
      builder: (context, match) {
        final phone = isPhone(context);
        final wide = MediaQuery.sizeOf(context).width >= 1000;
        final button = _button(match, session);
        final status = _status(match, session);
        final count = _Count(match, size: phone ? 48 : 84);
        final myTeam = match.teamOf(session.user?.id);
        final pitch = _LineUp(match, myId: session.user?.id, myTeam: myTeam, onFreeSpot: _onFreeSpot(match, session, myTeam));
        final facts = _facts(match);
        final extras = Wrap(spacing: 8, runSpacing: 8, children: [
          if (match.isUpcoming)
            OutlinedButton.icon(
              onPressed: () => _share(match),
              icon: const Icon(Icons.share_outlined),
              label: Text(context.t('share')),
            ),
          if (myTeam != null)
            OutlinedButton.icon(
              onPressed: () => context.go('/matches/${match.id}/chat'),
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(context.t('chat_open')),
            ),
        ]);
        final hasExtras = match.isUpcoming || myTeam != null;

        final Widget body;
        if (phone) {
          // The count and the button are in the bar at the bottom
          body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(status),
            if (hasExtras) ...[const SizedBox(height: 12), extras],
            const SizedBox(height: 16),
            pitch,
            const SizedBox(height: 28),
            ...facts,
          ]);
        } else {
          final panel = Section(children: [
            count,
            const SizedBox(height: 12),
            Text(status, style: const TextStyle(color: AppColors.inkSoft)),
            if (button != null) ...[const SizedBox(height: 18), button],
            if (hasExtras) ...[const SizedBox(height: 12), extras],
          ]);
          body = wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 32, children: [
                  Expanded(child: pitch),
                  SizedBox(
                    width: 330,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [panel, const SizedBox(height: 8), ...facts]),
                  ),
                ])
              : Column(children: [
                  pitch,
                  const SizedBox(height: 24),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 32, children: [
                    Expanded(child: panel),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: facts)),
                  ]),
                ]);
        }
        final page = SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Band(match),
            Content(child: Padding(padding: EdgeInsets.only(top: phone ? 18 : 28, bottom: 56), child: body)),
          ]),
        );
        if (!phone || button == null) return page;
        return Column(children: [
          Expanded(child: page),
          Material(
            color: AppColors.night,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(spacing: 16, children: [count, Expanded(child: button)]),
            ),
          ),
        ]);
      },
    );
  }

  /// What an empty shirt of a team does: join that team, move to it, or first log in. Null when nothing can be done.
  void Function(String team)? _onFreeSpot(Match match, Session session, String? myTeam) =>
      switch (match.actionFor(session.user)) {
        MatchAction.join => (team) => _run(session, () => session.api.joinMatch(match.id, team: team), 'joined_done'),
        MatchAction.leave || MatchAction.cancel => (team) => _switchTeam(match, session, team),
        MatchAction.logIn => (_) => context.go(loginPath('/matches/${match.id}')),
        MatchAction.verifyFirst => (_) => context.go('/profile'),
        _ => null,
      };

  Future<void> _switchTeam(Match match, Session session, String team) async {
    final ok = await confirm(context,
        title: context.t('switch_team_question', {'team': team}),
        text: context.t('switch_team_text'),
        action: context.t('switch_team'));
    if (ok && mounted) await _run(session, () => session.api.switchTeam(match.id, team), 'switched_done');
  }

  /// The phone's share menu, or else the link is copied.
  Future<void> _share(Match match) async {
    final title = context.t('share_title', {
      'format': match.format,
      'venue': match.venueName,
      'day': context.day(match.start),
      'time': context.time(match.start),
    });
    final result = await shareLink(linkTo('/matches/${match.id}'), title: title);
    if (result == ShareResult.copied && mounted) showMessage(context, context.t('share_copied'));
  }

  /// How things stand, or why this visitor can't join.
  String _status(Match match, Session session) {
    final campus = {'name': match.campus?.name ?? ''};
    final action = match.actionFor(session.user);
    final isIn = action == MatchAction.leave || action == MatchAction.cancel;
    final format = {'format': match.format, 'n': match.minPlayers};
    return switch (action) {
      MatchAction.verifyFirst => context.t('why_verify', campus),
      MatchAction.otherCampus => context.t('why_other_campus', campus),
      MatchAction.full => context.t('why_full'),
      MatchAction.started => context.t('why_started'),
      MatchAction.completed || MatchAction.seeRatings => context.t('why_completed'),
      MatchAction.rate => context.t('why_rate'),
      MatchAction.cancelled => context.t('why_cancelled'),
      _ => [
          if (isIn) context.t('youre_in'),
          context.t(match.playerCount < match.minPlayers ? 'min_hint' : 'enough_hint', format),
        ].join(' '),
    };
  }

  /// Run an API call, then reload everything that shows matches, also when the call failed
  /// (for example because someone else took the last spot).
  Future<void> _run(Session session, Future<Match> Function() call, String doneKey) async {
    try {
      await call();
      if (mounted) showMessage(context, context.t(doneKey));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, context.errorText(e));
    }
    session.matchesChanged.value++;
  }

  bool _startsWithin(Match match, int hours) => match.start.difference(DateTime.now()) < Duration(hours: hours);

  Widget? _button(Match match, Session session) => switch (match.actionFor(session.user)) {
        MatchAction.join => ActionButton(
            label: context.t('join'),
            onPressed: () => _run(session, () => session.api.joinMatch(match.id), 'joined_done'),
          ),
        MatchAction.leave => ActionButton(
            label: context.t('leave'),
            kind: ButtonKind.outlined,
            confirm: () => confirm(context,
                title: context.t('leave_question'),
                text: context.t(_startsWithin(match, 4) ? 'leave_late_text' : 'leave_text'),
                action: context.t('leave')),
            onPressed: () => _run(session, () => session.api.leaveMatch(match.id), 'left_done'),
          ),
        MatchAction.cancel => ActionButton(
            label: context.t('cancel_match'),
            kind: ButtonKind.danger,
            confirm: () => confirm(context,
                title: context.t('cancel_question'),
                text: context.t(_startsWithin(match, 6) ? 'cancel_late_text' : 'cancel_text'),
                action: context.t('cancel_match')),
            onPressed: () => _run(session, () => session.api.cancelMatch(match.id), 'cancelled_done'),
          ),
        MatchAction.logIn => FilledButton(
            onPressed: () => context.go(loginPath('/matches/${match.id}')),
            child: Text(context.t('login_to_join')),
          ),
        MatchAction.verifyFirst =>
          FilledButton(onPressed: () => context.go('/profile'), child: Text(context.t('verify_to_join'))),
        MatchAction.rate => FilledButton(
            onPressed: () => context.go('/matches/${match.id}/rate'),
            child: Text(context.t('rate_title')),
          ),
        MatchAction.seeRatings => OutlinedButton(
            onPressed: () => context.go('/matches/${match.id}/rate'),
            child: Text(context.t('see_ratings')),
          ),
        _ => null,
      };

  List<Widget> _facts(Match match) => [
        if (match.description != null) Fact(context.t('note'), [Text(match.description!)]),
        Fact(context.t('price_title'), [
          Text(context.t(match.isEstimate ? 'price_pitch_estimate' : 'price_pitch', {'price': context.lira(match.price)})),
          Text(match.playerCount > 1
              ? context.t('price_each_now', {'price': context.lira(match.pricePerPlayer), 'n': match.playerCount})
              : context.t('price_each_alone')),
          if (match.status == 'open')
            Text(context.t('price_each_full', {'price': context.lira(match.price / match.maxPlayers)})),
          Text(context.t('price_note'), style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
        ]),
        Fact(context.t('address'), [SelectableText(match.address ?? match.district)]),
        if (match.phone != null) Fact(context.t('phone_label'), [SelectableText(match.phone!)]),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => context.go('/venues/${match.venueId}'),
            child: Text(context.t('see_pitch')),
          ),
        ),
      ];
}

/// "13 of 16", with a big first number.
class _Count extends StatelessWidget {
  const _Count(this.match, {required this.size});
  final Match match;
  final double size;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(text: '${match.playerCount}', style: display(size).copyWith(height: 0.9), children: [
          TextSpan(text: context.t('of_max', {'max': match.maxPlayers}), style: display(size * 0.45)),
        ]),
        softWrap: false,
        semanticsLabel: context.t('players_count', {'n': match.playerCount, 'max': match.maxPlayers}),
      );
}

/// The pitch in the background, with a giant kickoff time.
class _Band extends StatelessWidget {
  const _Band(this.match);
  final Match match;

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final text = TextStyle(fontSize: phone ? 17 : 20, height: 1.4);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(match.venueName, style: display(phone ? 40 : 60))),
      const SizedBox(height: 8),
      Text(context.t('when_until', {'day': context.longDay(match.start), 'time': context.time(match.end)}), style: text),
      Text(
        [
          context.t('fixture_line', {'format': match.format, 'district': match.district}),
          if (match.skillLevel != null) context.t('skill_${match.skillLevel}'),
        ].join('. '),
        style: text,
      ),
      if (match.isCampusOnly || StatusTag.isNeeded(match)) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (StatusTag.isNeeded(match)) StatusTag(match),
          if (match.isCampusOnly)
            Tag(context.t('campus_only_of', {'name': match.campus?.name ?? ''}), icon: Icons.school_outlined),
        ]),
      ],
    ]);
    final time = Text(
      context.time(match.start),
      softWrap: false,
      style: display(phone ? 112 : 176).copyWith(height: 0.85),
    );
    return PhotoBand(
      url: match.photoUrl,
      credit: match.photoCredit,
      minHeight: phone ? 320 : 400,
      child: MediaQuery.sizeOf(context).width < 1000
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [time, info])
          : Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 40, children: [time, Expanded(child: info)]),
    );
  }
}

/// The pitch from above with a shirt for every place, and the bench below it.
class _LineUp extends StatelessWidget {
  const _LineUp(this.match, {required this.myId, required this.myTeam, required this.onFreeSpot});
  final Match match;
  final String? myId;

  /// The visitor's team, when they are in the match.
  final String? myTeam;

  /// Tapping an empty shirt of a team; null when this visitor can't join or move.
  final void Function(String team)? onFreeSpot;

  /// What an empty shirt at place [i] does. Players in the match can only tap the other team's free shirts.
  VoidCallback? _tapFree(int i) {
    final team = teamOfPlace(match.format, match.maxPlayers, i);
    if (onFreeSpot == null || team == myTeam) return null;
    return () => onFreeSpot!(team);
  }

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final spots = spotsFor(match.format);
    final players = lineUp(match.format, match.players, match.maxPlayers);
    final width = phone ? 68.0 : 88.0;
    Widget shirt(int i) {
      final p = players[i];
      return _PlayerShirt(p, isMe: p != null && p.id == myId, onFreeSpot: _tapFree(i), width: width);
    }

    Widget teamLabel(String team) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.night.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(4)),
          child: Text(
            context.t('team_count', {'team': team, 'n': match.inTeam(team), 'size': match.teamSize}),
            style: TextStyle(fontSize: 13, fontWeight: team == myTeam ? FontWeight.w700 : FontWeight.w500),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: phone ? 0.62 : 1.62,
          child: CustomPaint(
            painter: const PitchPainter(),
            child: LayoutBuilder(
              builder: (context, box) => Stack(children: [
                // Team A plays on the left half (at the top on phones), team B on the other
                Positioned(left: 8, top: 8, child: teamLabel('A')),
                Positioned(right: phone ? null : 8, left: phone ? 8 : null, top: phone ? null : 8, bottom: phone ? 8 : null,
                    child: teamLabel('B')),
                for (final (i, s) in spots.indexed)
                  Positioned(
                    // On phones the pitch stands upright
                    left: (phone ? s.y : s.x) * box.maxWidth - width / 2,
                    top: (phone ? .045 + s.x * .91 : s.y) * box.maxHeight,
                    child: FractionalTranslation(translation: const Offset(0, -0.5), child: shirt(i)),
                  ),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 18, vertical: 12),
        decoration: BoxDecoration(color: AppColors.night, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          Expanded(
            child: Text(context.t('bench'), style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
          ),
          for (var i = spots.length; i < players.length; i++) shirt(i),
        ]),
      ),
      const SizedBox(height: 12),
      Text(
        context.t(onFreeSpot == null ? 'line_up_hint' : (myTeam == null ? 'line_up_hint_join' : 'line_up_hint_switch')),
        style: const TextStyle(fontSize: 15, color: AppColors.inkSoft),
      ),
    ]);
  }
}

class _PlayerShirt extends StatelessWidget {
  const _PlayerShirt(this.player, {required this.isMe, required this.onFreeSpot, required this.width});
  final RosterPlayer? player;
  final bool isMe;
  final VoidCallback? onFreeSpot;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final name = p == null ? context.t('spot_free') : context.playerName(p.fullName);
    final details = [
      if (p?.position != null) context.t('position_${p!.position}'),
      if (p?.skillLevel != null) context.t('skill_${p!.skillLevel}'),
      if (p?.isHost ?? false) context.t('host'),
    ].join(', ');
    return Semantics(
      button: p != null || onFreeSpot != null,
      label: [name, if (details.isNotEmpty) details].join(', '),
      excludeSemantics: true,
      onTap: p == null ? onFreeSpot : () => _show(context, p, details),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: AppColors.night.withValues(alpha: 0.25),
          onTap: p == null ? onFreeSpot : () => _show(context, p, details),
          child: SizedBox(
            width: width,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Shirt(
                p == null ? ShirtKind.free : (isMe ? ShirtKind.mine : ShirtKind.taken),
                width: width * 0.6,
                text: p == null ? (onFreeSpot == null ? '' : '+') : initials(name),
              ),
              Text(
                isMe ? context.t('you') : name.split(' ').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: width < 80 ? 14 : 15, height: 1.2, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _show(BuildContext context, RosterPlayer p, String details) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(spacing: 16, children: [
          Shirt(isMe ? ShirtKind.mine : ShirtKind.taken, width: 64, text: initials(p.fullName)),
          Expanded(child: Text(isMe ? '${p.fullName} (${context.t('you')})' : context.playerName(p.fullName), style: display(34))),
        ]),
        content: details.isEmpty ? null : Text(details),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('close'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('see_profile'))),
        ],
      ),
    );
    if (open == true && context.mounted) context.go(isMe ? '/profile' : '/players/${p.id}');
  }
}
