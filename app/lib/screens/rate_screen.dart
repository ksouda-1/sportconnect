import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/rate_form.dart';

/// Rating a match and honoring its players, and later what came out of it.
class RateScreen extends StatelessWidget {
  const RateScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return PageBody(maxWidth: 640, children: [
      AsyncView<RatedMatch>(
        load: () => loadRatedMatch(session, id),
        reloadOn: session.matchesChanged,
        builder: (context, data) {
          final (match, ratings) = data;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PageTitle(context.t(ratings.isOpen ? 'rate_title' : 'ratings_title')),
            Text('${match.venueName}, ${context.day(match.start)}, ${context.time(match.start)}'),
            const SizedBox(height: 8),
            Text(
              context.t(ratings.isOpen ? 'rate_intro' : (ratings.results == null ? 'rate_closed' : 'rate_revealed'), {
                'day': context.day(ratings.closesAt),
                'time': context.time(ratings.closesAt),
              }),
              style: const TextStyle(color: AppColors.inkSoft),
            ),
            const SizedBox(height: 24),
            if (ratings.isOpen) Section(children: [RateForm(data)]) else ..._results(context, match, ratings, session.user?.id),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => context.go('/matches/$id'), child: Text(context.t('back_to_match'))),
            ),
          ]);
        },
      ),
    ]);
  }

  List<Widget> _results(BuildContext context, Match match, MatchRatings ratings, String? myId) {
    final results = ratings.results;
    String names(Iterable<String> ids) => [
          for (final p in match.players)
            if (ids.contains(p.id)) p.id == myId ? context.t('you') : context.playerName(p.fullName),
        ].join(', ');
    final gave = ratings.matchScore;
    return [
      if (results != null) ...[
        Section(title: context.t('your_honors'), children: [
          if (results.noShows.contains(myId))
            Text(context.t('you_no_show'))
          else if (results.honors == 0)
            Text(context.t('honors_none'))
          else
            Row(spacing: 16, children: [
              const Icon(Icons.workspace_premium, size: 56, color: AppColors.bib),
              Text('${results.honors}', style: display(72)),
              Expanded(child: Text(context.t(results.honors == 1 ? 'honored_by_one' : 'honored_by_n'))),
            ]),
        ]),
        Section(title: context.t('the_match'), children: [
          Row(spacing: 16, children: [
            Text(context.decimal(results.matchAverage), style: display(72)),
            Expanded(
              child: Text(
                context.t(results.matchRaters == 1 ? 'from_one_player' : 'from_n_players', {'n': results.matchRaters}),
              ),
            ),
          ]),
        ]),
        if (results.noShows.isNotEmpty)
          Section(title: context.t('no_shows_title'), children: [Text(names(results.noShows))]),
      ],
      if (gave != null)
        Section(title: context.t('ratings_given'), children: [
          Align(alignment: Alignment.centerLeft, child: Stars(gave)),
          if (ratings.honors.isNotEmpty) Text(context.t('you_honored', {'names': names(ratings.honors)})),
          if (ratings.noShows.isNotEmpty) Text(context.t('you_flagged', {'names': names(ratings.noShows)})),
        ]),
    ];
  }
}
