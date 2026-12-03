import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/player_avatar.dart';
import '../widgets/shirt.dart';

/// Rating the other players after a match, and later what came out of it.
class RateScreen extends StatelessWidget {
  const RateScreen({super.key, required this.id});
  final String id;

  Future<(Match, MatchRatings)> _load(Session session) async {
    final results = await Future.wait([session.api.match(id), session.api.ratings(id)]);
    return (results[0] as Match, results[1] as MatchRatings);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return PageBody(maxWidth: 760, children: [
      AsyncView<(Match, MatchRatings)>(
        load: () => _load(session),
        reloadOn: session.matchesChanged,
        builder: (context, data) {
          final (match, ratings) = data;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PageTitle(context.t(ratings.isOpen ? 'rate_title' : 'ratings_title')),
            Text('${match.venueName}, ${context.day(match.start)}, ${context.time(match.start)}'),
            const SizedBox(height: 8),
            Text(
              context.t(ratings.isOpen ? 'rate_intro' : (ratings.received == null ? 'rate_closed' : 'rate_revealed'), {
                'day': context.day(ratings.closesAt),
                'time': context.time(ratings.closesAt),
              }),
              style: const TextStyle(color: AppColors.inkSoft),
            ),
            const SizedBox(height: 24),
            if (ratings.isOpen) _Form(match, ratings) else _Results(match, ratings),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => context.go('/matches/$id'), child: Text(context.t('back_to_match'))),
            ),
          ]);
        },
      ),
    ]);
  }
}

class _Form extends StatefulWidget {
  const _Form(this.match, this.ratings);
  final Match match;
  final MatchRatings ratings;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  /// Changes that are not saved yet.
  final _changes = <String, Rating>{};

  Rating? _of(String id) => _changes[id] ?? widget.ratings.given[id];

  Future<void> _save() async {
    final session = context.read<Session>();
    final sent = Map.of(_changes);
    await session.api.rate(widget.match.id, sent);
    if (!mounted) return;
    // Keep what was changed while saving
    setState(() => _changes.removeWhere((id, r) => identical(sent[id], r)));
    showMessage(context, context.t('rate_saved'));
    widget.ratings.given.addAll(sent);
    session.matchesChanged.value++;
  }

  @override
  Widget build(BuildContext context) {
    final players = [for (final p in widget.match.players) if (widget.ratings.players.contains(p.id)) p];
    if (players.isEmpty) return EmptyState(context.t('rate_nobody'));
    final done = players.where((p) => _of(p.id) != null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Column(children: [
          for (final (i, p) in players.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _PlayerRow(p, _of(p.id), onChanged: (r) => setState(() => _changes[p.id] = r)),
          ],
        ]),
      ),
      const SizedBox(height: 20),
      Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ActionButton(label: context.t('rate_save'), onPressed: _changes.isEmpty ? null : _save),
        Text(context.t('rate_progress', {'n': done, 'max': players.length})),
      ]),
    ]);
  }
}

/// One player: stars with an optional tag, or "Didn't come".
class _PlayerRow extends StatelessWidget {
  const _PlayerRow(this.player, this.rating, {required this.onChanged});
  final RosterPlayer player;
  final Rating? rating;

  /// Null when the ratings can't be changed any more.
  final ValueChanged<Rating>? onChanged;

  @override
  Widget build(BuildContext context) {
    final r = rating;
    final name = context.playerName(player.fullName);
    final noShow = r?.isNoShow ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Semantics(
        container: true,
        label: name,
        explicitChildNodes: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              ExcludeSemantics(
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
                  Shirt(ShirtKind.taken, width: 48, text: initials(name)),
                  Flexible(child: Text(name, style: display(28))),
                ]),
              ),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
                Stars(noShow ? null : r?.score, onChanged: onChanged == null ? null : (n) => onChanged!(Rating(n, noShow ? null : r?.tag))),
                if (onChanged != null)
                  PickChip(
                    context.t('tag_no_show'),
                    selected: noShow,
                    onTap: () => onChanged!(const Rating.noShow()),
                  )
                else if (noShow)
                  Tag(context.t('tag_no_show')),
              ]),
            ],
          ),
          if (r != null && !noShow && (onChanged != null || r.tag != null)) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final tag in ratingTags)
                if (onChanged != null)
                  PickChip(
                    context.t('tag_$tag'),
                    selected: r.tag == tag,
                    onTap: () => onChanged!(Rating(r.score, r.tag == tag ? null : tag)), // again: take it back
                  )
                else if (r.tag == tag)
                  Tag(context.t('tag_$tag')),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Five stars, to choose from or (without [onChanged]) only to look at.
class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.onChanged});
  final int? value;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    Icon star(int n) => Icon(
          n <= (value ?? 0) ? Icons.star_rounded : Icons.star_outline_rounded,
          size: onChanged == null ? 26 : 34,
          color: n <= (value ?? 0) ? AppColors.bib : AppColors.inkSoft,
        );
    if (onChanged == null) {
      return value == null
          ? const SizedBox.shrink()
          : Semantics(
              label: context.t('n_stars', {'n': value!}),
              child: Row(mainAxisSize: MainAxisSize.min, children: [for (var n = 1; n <= 5; n++) star(n)]),
            );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var n = 1; n <= 5; n++)
        Semantics(
          button: true,
          selected: n == value,
          label: context.t('n_stars', {'n': n}),
          child: InkResponse(
            radius: 24,
            onTap: () => onChanged!(n),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7), child: star(n)),
          ),
        ),
    ]);
  }
}

class _Results extends StatelessWidget {
  const _Results(this.match, this.ratings);
  final Match match;
  final MatchRatings ratings;

  @override
  Widget build(BuildContext context) {
    final received = ratings.received;
    final myId = context.read<Session>().user?.id;
    final absent = [
      for (final p in match.players)
        if (ratings.noShows.contains(p.id)) p.id == myId ? context.t('you') : context.playerName(p.fullName),
    ];
    final given = [for (final p in match.players) if (ratings.given.containsKey(p.id)) p];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (received != null)
        Section(title: context.t('ratings_received'), children: [
          if (ratings.noShows.contains(myId))
            Text(context.t('you_no_show'))
          else if (received.count == 0)
            Text(context.t('ratings_none'))
          else ...[
            Row(spacing: 16, children: [
              Text(context.decimal(received.average!), style: display(72)),
              Expanded(
                child: Text(context.t(received.count == 1 ? 'from_one_player' : 'from_n_players', {'n': received.count})),
              ),
            ]),
            if (received.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in received.tags.entries) Tag('${context.t('tag_${e.key}')}: ${e.value}'),
              ]),
            ],
          ],
        ]),
      if (absent.isNotEmpty) Section(title: context.t('no_shows_title'), children: [Text(absent.join(', '))]),
      if (given.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Semantics(header: true, child: Text(context.t('ratings_given'), style: display(34))),
        ),
        Card(
          child: Column(children: [
            for (final (i, p) in given.indexed) ...[
              if (i > 0) const Divider(height: 1),
              _PlayerRow(p, ratings.given[p.id], onChanged: null),
            ],
          ]),
        ),
        const SizedBox(height: 12),
      ],
    ]);
  }
}
