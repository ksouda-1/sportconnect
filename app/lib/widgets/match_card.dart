import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../util/format.dart';
import 'common.dart';

/// One dot per place in the match: filled for players, empty for free spots.
class SpotDots extends StatelessWidget {
  const SpotDots({super.key, required this.filled, required this.total});
  final int filled;
  final int total;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Wrap(spacing: 3, runSpacing: 3, children: [
          for (var i = 0; i < total; i++)
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? AppColors.turf : Colors.transparent,
                border: Border.all(color: i < filled ? AppColors.turf : const Color(0xFFA9B8AD), width: 1.5),
              ),
            ),
        ]),
      );
}

/// "3 spots left", "Full", "Cancelled"...
class StatusTag extends StatelessWidget {
  const StatusTag(this.match, {super.key});
  final Match match;

  @override
  Widget build(BuildContext context) {
    if (match.status == 'cancelled') return Tag(context.t('status_cancelled'), color: AppTagColor.danger);
    if (match.status == 'completed') return Tag(context.t('status_completed'));
    if (match.hasStarted) return Tag(context.t('status_started'));
    if (match.status == 'full') return Tag(context.t('status_full'));
    final n = match.spotsLeft;
    return Tag(
      n == 1 ? context.t('spots_left_one') : context.t('spots_left', {'n': n}),
      color: n <= 3 ? AppTagColor.highlight : AppTagColor.neutral,
    );
  }
}

/// A match in a list: kickoff on the left like a fixture list, details on the right.
class MatchCard extends StatelessWidget {
  const MatchCard(this.match, {super.key, this.isMine = false});
  final Match match;

  /// The logged-in user hosts this match.
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final soft = text.bodyMedium?.copyWith(color: AppColors.inkSoft);
    final faded = match.status == 'cancelled' || match.status == 'completed';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          onTap: () => context.go('/matches/${match.id}'),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                width: 92,
                color: faded ? AppColors.inkSoft : AppColors.pitch,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(context.time(match.start),
                      style: const TextStyle(fontFamily: condensed, fontWeight: FontWeight.w700, fontSize: 30, height: 1, color: Colors.white)),
                  const SizedBox(height: 6),
                  Text(context.day(match.start),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.white)),
                ]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(match.venueName, style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      [
                        match.district,
                        match.format,
                        if (match.skillLevel != null) context.t('skill_${match.skillLevel}'),
                      ].join(' · '),
                      style: soft,
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      label: context.t('players_count', {'n': match.playerCount, 'max': match.maxPlayers}),
                      child: SpotDots(filled: match.playerCount, total: match.maxPlayers),
                    ),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      StatusTag(match),
                      if (isMine) Tag(context.t('you_host')),
                      if (match.isCampusOnly) Tag(context.t('campus_tag'), icon: Icons.school_outlined),
                    ]),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
