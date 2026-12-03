import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import 'common.dart';
import 'player_avatar.dart';
import 'shirt.dart';

/// A finished match with its ratings, as far as the logged-in player can see them.
typedef RatedMatch = (Match, MatchRatings);

Future<RatedMatch> loadRatedMatch(Session session, String id) async {
  final results = await Future.wait([session.api.match(id), session.api.ratings(id)]);
  return (results[0] as Match, results[1] as MatchRatings);
}

/// The pop-up after a match. Closes when the rating is saved, or with "Not now".
Future<void> showMatchDone(BuildContext context, RatedMatch data) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: isPhone(context) ? 12 : 40, vertical: 24),
        child: SizedBox(
          width: 520,
          child: RateForm(
            data,
            header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(context.t('done_title'), style: display(isPhone(context) ? 44 : 60))),
              const SizedBox(height: 8),
              Text(
                '${data.$1.venueName}, ${context.day(data.$1.start)}, ${context.time(data.$1.start)}',
                style: const TextStyle(color: AppColors.inkSoft),
              ),
              const SizedBox(height: 24),
            ]),
            onSaved: () => Navigator.pop(context),
            onLater: () => Navigator.pop(context),
          ),
        ),
      ),
    );

/// Stars for the match, then honor for players who deserve it and a flag for those who didn't come.
class RateForm extends StatefulWidget {
  const RateForm(this.data, {super.key, this.header, this.onSaved, this.onLater});
  final RatedMatch data;

  /// For the pop-up: the form then scrolls by itself, with the buttons always in view.
  final Widget? header;
  final VoidCallback? onSaved;

  /// Shows a "Not now" button.
  final VoidCallback? onLater;

  @override
  State<RateForm> createState() => _RateFormState();
}

class _RateFormState extends State<RateForm> {
  late int? _score = widget.data.$2.matchScore;
  late final _honors = {...widget.data.$2.honors};
  late final _noShows = {...widget.data.$2.noShows};

  Future<void> _save() async {
    final session = context.read<Session>();
    await session.api.rate(widget.data.$1.id, score: _score!, honors: _honors, noShows: _noShows);
    if (mounted) showMessage(context, context.t('rate_saved'));
    widget.onSaved?.call();
    session.matchesChanged.value++;
    await session.refreshUnread(); // saving also answers the invitation
  }

  /// A player is honored or absent, not both. Pressing again takes it back.
  void _toggle(Set<String> set, Set<String> other, String id) => setState(() {
        if (!set.remove(id)) {
          set.add(id);
          other.remove(id);
        }
      });

  @override
  Widget build(BuildContext context) {
    final (match, ratings) = widget.data;
    final players = [for (final p in match.players) if (ratings.players.contains(p.id)) p];
    final score = _score;
    final fields = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ?widget.header,
      Text(context.t('rate_match'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: Stars(score, onChanged: (n) => setState(() => _score = n)),
      ),
      if (score != null && players.isNotEmpty) ...[
        const SizedBox(height: 20),
        Semantics(header: true, child: Text(context.t('honor_title'), style: display(34))),
        const SizedBox(height: 6),
        Text(context.t('honor_intro'), style: const TextStyle(color: AppColors.inkSoft)),
        const SizedBox(height: 8),
        for (final p in players)
          _PlayerRow(
            p,
            honored: _honors.contains(p.id),
            absent: _noShows.contains(p.id),
            onHonor: () => _toggle(_honors, _noShows, p.id),
            onAbsent: () => _toggle(_noShows, _honors, p.id),
          ),
        const SizedBox(height: 12),
        Text(
          context.t(score >= 4 ? 'rest_good' : 'rest_neutral'),
          style: const TextStyle(fontSize: 15, color: AppColors.inkSoft),
        ),
      ],
    ]);
    final buttons = Wrap(spacing: 12, runSpacing: 8, children: [
      ActionButton(label: context.t('rate_save'), onPressed: score == null ? null : _save),
      if (widget.onLater != null) TextButton(onPressed: widget.onLater, child: Text(context.t('rate_later'))),
    ]);
    if (widget.header == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [fields, const SizedBox(height: 24), buttons]);
    }
    final space = isPhone(context) ? 20.0 : 32.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(space, space, space, 16), child: fields)),
      const Divider(height: 1),
      Padding(padding: EdgeInsets.symmetric(horizontal: space, vertical: 14), child: buttons),
    ]);
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow(this.player, {required this.honored, required this.absent, required this.onHonor, required this.onAbsent});
  final RosterPlayer player;
  final bool honored;
  final bool absent;
  final VoidCallback onHonor;
  final VoidCallback onAbsent;

  @override
  Widget build(BuildContext context) {
    final name = context.playerName(player.fullName);
    return Semantics(
      container: true,
      label: name,
      explicitChildNodes: true,
      child: Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          ExcludeSemantics(child: Shirt(ShirtKind.taken, width: 38, text: initials(name))),
          const SizedBox(width: 12),
          Expanded(
            child: ExcludeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: display(24), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (absent) Text(context.t('tag_no_show'), style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            selected: honored,
            child: Material(
              color: honored ? AppColors.bib : AppColors.turfLight,
              borderRadius: BorderRadius.circular(6),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onHonor,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    Icon(Icons.workspace_premium, size: 20, color: honored ? AppColors.onBib : AppColors.ink),
                    Text(
                      context.t(honored ? 'honored' : 'honor'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: honored ? AppColors.onBib : AppColors.ink),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: context.t('tag_no_show'),
            isSelected: absent,
            onPressed: onAbsent,
            color: absent ? AppColors.ink : AppColors.inkSoft,
            icon: Icon(absent ? Icons.flag : Icons.flag_outlined),
          ),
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
          size: onChanged == null ? 26 : 44,
          color: n <= (value ?? 0) ? AppColors.bib : AppColors.inkSoft,
        );
    if (onChanged == null) {
      return Semantics(
        label: context.t('n_stars', {'n': value ?? 0}),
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
            radius: 28,
            onTap: () => onChanged!(n),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4), child: star(n)),
          ),
        ),
    ]);
  }
}
