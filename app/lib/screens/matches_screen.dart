import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/day_strip.dart';
import '../widgets/fixtures.dart';
import '../widgets/host_section.dart';
import '../widgets/venue_photo.dart';

/// All upcoming matches with filters, the next one that needs players, and the pitches to host one.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  MatchFilters _filters = const MatchFilters();

  /// All matches (for the headline and the days), the pitches, and the ids of the visitor's own matches.
  Future<(List<Match>, List<Venue>, Set<String>)> _load(Session session) async {
    late List<Match> matches, mine;
    late List<Venue> venues;
    // Future.wait passes on the API's own error, which the page explains to the visitor
    await Future.wait([
      session.api.matches(const MatchFilters()).then((v) => matches = v),
      session.api.venues().then((v) => venues = v),
      (session.isLoggedIn ? session.api.myMatches(past: false) : Future.value(<Match>[])).then((v) => mine = v),
    ]);
    return (matches, venues, {for (final m in mine) m.id});
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return AsyncView<(List<Match>, List<Venue>, Set<String>)>(
      loadKey: session.user?.id,
      reloadOn: session.matchesChanged,
      load: () => _load(session),
      around: (child) => PageBody(children: [child]),
      builder: (context, data) {
        final (matches, venues, mine) = data;
        final days = nextDays();
        final busy = {for (final m in matches) apiDate(istanbul(m.start))};
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(child: _Hero(_headline(matches, mine, session.user), venues)),
          // Stays at the top of the screen while the list scrolls
          PinnedHeaderSliver(
            child: Material(
              color: AppColors.night,
              child: Content(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: DayStrip(
                    days: days,
                    withAll: true,
                    isEmpty: (d) => !busy.contains(apiDate(d)),
                    selected: days.where((d) => apiDate(d) == _filters.date).firstOrNull,
                    onSelected: (d) => _filter(date: () => d == null ? null : apiDate(d)),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Content(
              child: Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 64),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _chips(venues),
                  SizedBox(height: isPhone(context) ? 28 : 36),
                  if (_filters.isEmpty)
                    _list(matches, session)
                  else
                    AsyncView<List<Match>>(
                      loadKey: _filters,
                      reloadOn: session.matchesChanged,
                      load: () => session.api.matches(_filters),
                      builder: (_, filtered) => _list(filtered, session),
                    ),
                ]),
              ),
            ),
          ),
          SliverToBoxAdapter(child: HostSection(venues)),
        ]);
      },
    );
  }

  /// The first match this visitor could join.
  Match? _headline(List<Match> matches, Set<String> mine, Profile? user) {
    for (final m in matches) {
      if (mine.contains(m.id)) continue;
      final action = m.actionFor(user);
      if (action == MatchAction.join || (action == MatchAction.logIn && !m.isCampusOnly)) return m;
    }
    return null;
  }

  /// Copies the filters with one value replaced; null clears that filter.
  void _filter({
    String? Function()? district,
    String? Function()? format,
    String? Function()? date,
    bool? hasSpace,
    bool? campusOnly,
  }) =>
      setState(() => _filters = MatchFilters(
            district: district == null ? _filters.district : district(),
            format: format == null ? _filters.format : format(),
            date: date == null ? _filters.date : date(),
            hasSpace: hasSpace ?? _filters.hasSpace,
            campusOnly: campusOnly ?? _filters.campusOnly,
          ));

  Widget _chips(List<Venue> venues) => Wrap(spacing: 6, runSpacing: 6, children: [
        PickChip(
          context.t('filter_has_space'),
          selected: _filters.hasSpace,
          onTap: () => _filter(hasSpace: !_filters.hasSpace),
        ),
        PickChip(
          context.t('filter_campus'),
          selected: _filters.campusOnly,
          onTap: () => _filter(campusOnly: !_filters.campusOnly),
        ),
        MenuChip(
          label: context.t('filter_district'),
          anyLabel: context.t('filter_any_district'),
          value: _filters.district,
          options: districtsOf(venues),
          onChanged: (v) => _filter(district: () => v),
        ),
        MenuChip(
          label: context.t('filter_format'),
          anyLabel: context.t('filter_any_format'),
          value: _filters.format,
          options: formats,
          onChanged: (v) => _filter(format: () => v),
        ),
      ]);

  Widget _list(List<Match> matches, Session session) => matches.isEmpty
      ? EmptyState(
          context.t(_filters.isEmpty ? 'no_matches' : 'no_matches_filtered'),
          action: _filters.isEmpty
              ? null
              : OutlinedButton(
                  onPressed: () => setState(() => _filters = const MatchFilters()),
                  child: Text(context.t('clear_filters')),
                ),
        )
      : Fixtures(matches, myId: session.user?.id);
}

/// A full-width photo with the next match that needs players.
class _Hero extends StatelessWidget {
  const _Hero(this.match, this.venues);
  final Match? match;
  final List<Venue> venues;

  @override
  Widget build(BuildContext context) {
    final match = this.match;
    final size = MediaQuery.sizeOf(context);
    final phone = isPhone(context);
    final photo = match ?? venues.where((v) => v.photoUrl != null).firstOrNull;
    final (url, credit) = switch (photo) {
      Match m => (m.photoUrl, m.photoCredit),
      Venue v => (v.photoUrl, v.photoCredit),
      _ => (null, null),
    };
    final fontSize = (size.width * 0.086).clamp(58.0, 112.0);
    return PhotoBand(
      url: url,
      credit: credit,
      fadeTo: AppColors.turf,
      // On a laptop the days under the photo stay in view
      minHeight: phone ? 540 : (size.height * 0.84).clamp(480, 760),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: fontSize * 5.6),
          child: Semantics(
            header: true,
            child: Text(
              match == null ? context.t('headline_none') : context.spotsHeadline(match),
              style: display(fontSize),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            [
              if (match != null)
                context.t('hero_match', {
                  'format': match.format,
                  'venue': match.venueName,
                  'price': context.lira(match.price / match.maxPlayers),
                }),
              context.t('hero_sub'),
            ].join(' '),
            style: TextStyle(fontSize: phone ? 17 : 20, height: 1.4),
          ),
        ),
        const SizedBox(height: 22),
        Wrap(spacing: 12, runSpacing: 12, children: [
          if (match != null)
            FilledButton(
              onPressed: () => context.go('/matches/${match.id}'),
              child: Text(context.t('take_spot')),
            ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(backgroundColor: AppColors.night.withValues(alpha: 0.6)),
            onPressed: () => context.go('/venues'),
            child: Text(context.t('host_match')),
          ),
        ]),
      ]),
    );
  }
}
