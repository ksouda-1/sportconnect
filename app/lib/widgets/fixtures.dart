import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../util/format.dart';
import 'common.dart';
import 'shirt.dart';
import 'venue_photo.dart';

/// "Cancelled", "Played"... Nothing for upcoming matches: those show how many places are left.
class StatusTag extends StatelessWidget {
  const StatusTag(this.match, {super.key});
  final Match match;

  static bool isNeeded(Match match) => !match.isUpcoming;

  @override
  Widget build(BuildContext context) => switch (match.status) {
        'cancelled' => Tag(context.t('status_cancelled'), color: AppTagColor.danger),
        'completed' => Tag(context.t('status_completed')),
        _ => Tag(context.t('status_started')),
      };
}

/// Matches as a fixture list, with a heading for every day.
class Fixtures extends StatelessWidget {
  const Fixtures(this.matches, {super.key, this.myId});
  final List<Match> matches;

  /// The logged-in user, to mark the matches they host.
  final String? myId;

  @override
  Widget build(BuildContext context) {
    String? lastDay;
    final rows = <Widget>[];
    for (final m in matches) {
      final day = context.dayHeading(m.start);
      if (day != lastDay) {
        rows.add(Padding(
          padding: EdgeInsets.only(top: lastDay == null ? 0 : 40, bottom: 14),
          child: Semantics(header: true, child: Text(day, style: display(isPhone(context) ? 36 : 44))),
        ));
      }
      lastDay = day;
      rows.add(_FixtureRow(m, isMine: myId != null && m.hostId == myId));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _FixtureRow extends StatelessWidget {
  const _FixtureRow(this.match, {required this.isMine});
  final Match match;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = isPhone(context);
    final gap = SizedBox(width: phone ? 12 : 28);
    final open = match.isUpcoming && match.spotsLeft > 0;
    final details = [
      context.t('fixture_line', {'format': match.format, 'district': match.district}),
      if (match.skillLevel != null) context.t('skill_${match.skillLevel}'),
      if (match.isCampusOnly) context.t('campus_only_short', {'name': match.campus?.name ?? ''}),
    ].join('. ');
    return Material(
      color: Colors.transparent,
      shape: const Border(top: BorderSide(color: AppColors.line)),
      child: InkWell(
        onTap: () => context.go('/matches/${match.id}'),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: phone ? 16 : 14),
          child: Row(crossAxisAlignment: phone ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            SizedBox(
              width: phone ? 80 : (width < 1000 ? 116 : 150),
              child: Text(
                context.time(match.start),
                softWrap: false,
                style: display(phone ? 44 : (width < 1000 ? 62 : 78), color: open ? AppColors.ink : AppColors.inkSoft)
                    .copyWith(height: 0.85),
              ),
            ),
            gap,
            if (width >= 1000) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(width: 220, height: 124, child: VenuePhoto(match.photoUrl)),
              ),
              gap,
            ],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(match.venueName, style: display(phone ? 27 : 34)),
                const SizedBox(height: 4),
                Text(
                  details,
                  style: TextStyle(color: AppColors.inkSoft, fontSize: phone ? 15 : 17, height: 1.35),
                ),
                const SizedBox(height: 10),
                Semantics(
                  label: context.t('players_count', {'n': match.playerCount, 'max': match.maxPlayers}),
                  child: ShirtRow(taken: match.playerCount, total: match.maxPlayers, size: phone ? 15 : 24),
                ),
                if (isMine || StatusTag.isNeeded(match) || match.toRate) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (StatusTag.isNeeded(match)) StatusTag(match),
                    if (isMine) Tag(context.t('you_host')),
                    if (match.toRate) Tag(context.t('rate_title'), color: AppTagColor.action, icon: Icons.star_rounded),
                  ]),
                ],
              ]),
            ),
            if (match.isUpcoming) ...[gap, _SpotsLeft(match.spotsLeft, places: match.maxPlayers, phone: phone)],
          ]),
        ),
      ),
    );
  }
}

class _SpotsLeft extends StatelessWidget {
  const _SpotsLeft(this.n, {required this.places, required this.phone});
  final int n;
  final int places;
  final bool phone;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            n == 0 ? context.t('status_full') : '$n',
            style: display(
              phone ? 42 : 56,
              color: n == 0 ? AppColors.inkSoft : (n <= 3 ? AppColors.bib : AppColors.ink),
            ),
          ),
          Text(
            n == 0 ? context.t('n_players', {'n': places}) : context.t(n == 1 ? 'spot_left' : 'spots_left'),
            style: TextStyle(fontSize: phone ? 14 : 17, fontWeight: FontWeight.w600),
          ),
        ]),
      );
}
