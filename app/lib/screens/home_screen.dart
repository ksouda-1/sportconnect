import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fixtures.dart';
import '../widgets/host_section.dart';
import '../widgets/venue_photo.dart';

/// The front page: what SportConnect is, live numbers, a few matches, how it works and the pitches.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Upcoming matches, the pitches, and the visitor's own upcoming matches.
  Future<(List<Match>, List<Venue>, List<Match>)> _load(Session session) async {
    late List<Match> matches, mine;
    late List<Venue> venues;
    await Future.wait([
      session.api.matches(const MatchFilters()).then((v) => matches = v),
      session.api.venues().then((v) => venues = v),
      (session.isLoggedIn ? session.api.myMatches(past: false) : Future.value(<Match>[])).then((v) => mine = v),
    ]);
    return (matches, venues, mine);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return AsyncView<(List<Match>, List<Venue>, List<Match>)>(
      loadKey: session.user?.id,
      reloadOn: session.matchesChanged,
      load: () => _load(session),
      around: (child) => PageBody(children: [child]),
      builder: (context, data) {
        final (matches, venues, mine) = data;
        final upcoming = matches.where((m) => m.isUpcoming).toList();
        final mineIds = {for (final m in mine) m.id};
        final open = upcoming.where((m) => m.spotsLeft > 0 && !mineIds.contains(m.id)).take(3).toList();
        final next = mine.where((m) => m.isUpcoming).firstOrNull;
        final phone = isPhone(context);
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Hero(venues.where((v) => v.photoUrl != null).firstOrNull, session),
            Content(
              child: Padding(
                padding: EdgeInsets.only(top: phone ? 8 : 16, bottom: phone ? 40 : 64),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Numbers([
                    (upcoming.length, 'home_stat_matches'),
                    (upcoming.fold(0, (sum, m) => sum + m.spotsLeft), 'home_stat_spots'),
                    (venues.length, 'home_stat_pitches'),
                  ]),
                  SizedBox(height: phone ? 40 : 56),
                  if (next != null) ...[
                    _Heading(context.t('home_your_next')),
                    Fixtures([next], myId: session.user?.id),
                    SizedBox(height: phone ? 32 : 44),
                  ],
                  _Heading(context.t('home_need_players')),
                  if (open.isEmpty)
                    EmptyState(context.t('no_matches'))
                  else
                    Fixtures(open, myId: session.user?.id),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => context.go('/matches'),
                      child: Text(context.t('home_all_matches')),
                    ),
                  ),
                  SizedBox(height: phone ? 48 : 72),
                  _Heading(context.t('home_how_title')),
                  const _Steps(),
                ]),
              ),
            ),
            HostSection(venues),
            const _Footer(),
          ]),
        );
      },
    );
  }
}

/// A photo across the top with what the app is for and the two main actions.
class _Hero extends StatelessWidget {
  const _Hero(this.venue, this.session);
  final Venue? venue;
  final Session session;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = isPhone(context);
    final fontSize = (size.width * 0.086).clamp(56.0, 112.0);
    final user = session.user;
    return PhotoBand(
      url: venue?.photoUrl,
      credit: venue?.photoCredit,
      fadeTo: AppColors.turf,
      minHeight: phone ? 520 : (size.height * 0.74).clamp(460, 680),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (user != null) ...[
          Text(
            context.t('home_hi', {'name': user.fullName.split(' ').first}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.bib),
          ),
          const SizedBox(height: 10),
        ],
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: fontSize * 6),
          child: Semantics(header: true, child: Text(context.t('home_title'), style: display(fontSize))),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(context.t('home_sub'), style: TextStyle(fontSize: phone ? 17 : 20, height: 1.4)),
        ),
        const SizedBox(height: 22),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton(onPressed: () => context.go('/matches'), child: Text(context.t('find_match'))),
          OutlinedButton(
            style: OutlinedButton.styleFrom(backgroundColor: AppColors.night.withValues(alpha: 0.6)),
            onPressed: () => context.go('/venues'),
            child: Text(context.t('host_match')),
          ),
          if (user == null)
            TextButton(onPressed: () => context.go('/register'), child: Text(context.t('register'))),
        ]),
      ]),
    );
  }
}

/// Three live figures side by side, like a scoreboard.
class _Numbers extends StatelessWidget {
  const _Numbers(this.items);
  final List<(int, String)> items;

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    return Container(
      padding: EdgeInsets.symmetric(vertical: phone ? 16 : 22, horizontal: phone ? 12 : 28),
      decoration: BoxDecoration(color: AppColors.night, borderRadius: BorderRadius.circular(8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, (n, label)) in items.indexed) ...[
          if (i > 0) Container(width: 1, height: phone ? 64 : 78, color: AppColors.line, margin: const EdgeInsets.symmetric(horizontal: 12)),
          Expanded(
            child: Semantics(
              label: '$n ${context.t(label)}',
              excludeSemantics: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$n', style: display(phone ? 44 : 64, color: i == 1 ? AppColors.bib : AppColors.ink)),
                const SizedBox(height: 4),
                Text(context.t(label), style: TextStyle(fontSize: phone ? 15 : 17, color: AppColors.inkSoft, height: 1.25)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Semantics(header: true, child: Text(text, style: display(isPhone(context) ? 40 : 52))),
      );
}

/// How it works, in three numbered steps.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    final steps = [
      for (final (i, (title, text)) in const [
        ('home_step1_title', 'home_step1_text'),
        ('home_step2_title', 'home_step2_text'),
        ('home_step3_title', 'home_step3_text'),
      ].indexed)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i + 1}', style: display(64, color: AppColors.bib)),
              const SizedBox(height: 8),
              Text(context.t(title), style: display(34)),
              const SizedBox(height: 8),
              Text(context.t(text), style: const TextStyle(color: AppColors.inkSoft)),
            ]),
          ),
        ),
    ];
    if (isPhone(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: steps);
    }
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        for (final s in steps) Expanded(child: s),
      ]),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => Container(
        color: AppColors.night,
        padding: const EdgeInsets.only(bottom: 40),
        child: Content(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Divider(),
            const SizedBox(height: 24),
            Text(context.t('app_name'), style: display(32)),
            const SizedBox(height: 8),
            Text(context.t('home_footer'), style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
          ]),
        ),
      );
}
