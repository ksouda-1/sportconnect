import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/player_avatar.dart';

/// Another player's public profile.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 560, children: [
        AsyncView<Profile>(
          load: () => context.read<Session>().api.player(id),
          builder: (context, player) => Section(children: [ProfileSummary(player)]),
        ),
      ]);
}

/// Name, campus and football details, as shown on one's own and on other profiles.
class ProfileSummary extends StatelessWidget {
  const ProfileSummary(this.profile, {super.key});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final details = {
      'district': profile.district,
      'position': profile.position == null ? null : context.t('position_${profile.position}'),
      'skill': profile.skillLevel == null ? null : context.t('skill_${profile.skillLevel}'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        PlayerAvatar(profile.fullName, radius: 36),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              header: true,
              child: Text(profile.fullName, style: display(40)),
            ),
            const SizedBox(height: 4),
            if (profile.email != null) Text(profile.email!),
            Text(
              context.t('member_since', {'date': context.monthYear(profile.memberSince)}),
              style: const TextStyle(color: AppColors.inkSoft),
            ),
          ]),
        ),
      ]),
      if (profile.campus != null) ...[
        const SizedBox(height: 16),
        Tag(context.t('campus_verified', {'name': profile.campus!.name}), icon: Icons.school_outlined),
      ],
      const SizedBox(height: 20),
      _Score(profile.reliability),
      const SizedBox(height: 20),
      for (final e in details.entries) Fact(context.t(e.key), [Text(e.value ?? context.t('not_set'))]),
    ]);
  }
}

/// The reliability score, how much it is based on, honors and no-shows.
class _Score extends StatelessWidget {
  const _Score(this.reliability);
  final Reliability reliability;

  @override
  Widget build(BuildContext context) {
    final r = reliability;
    return Row(spacing: 16, children: [
      Text(context.decimal(r.score), style: display(72, color: r.isNew ? AppColors.inkSoft : AppColors.ink)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('reliability'), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            r.isNew
                ? context.t('reliability_new')
                : context.t('reliability_based_on', {'n': r.ratedMatches}),
            style: const TextStyle(color: AppColors.inkSoft),
          ),
          if (r.honors > 0) ...[
            const SizedBox(height: 6),
            Tag(
              context.t(r.honors == 1 ? 'one_honor' : 'n_honors', {'n': r.honors}),
              color: AppTagColor.action,
              icon: Icons.workspace_premium,
            ),
          ],
          if (r.noShows > 0) ...[
            const SizedBox(height: 6),
            Tag(
              context.t(r.noShows == 1 ? 'one_no_show' : 'n_no_shows', {'n': r.noShows}),
              color: AppTagColor.danger,
              icon: Icons.flag_outlined,
            ),
          ],
        ]),
      ),
    ]);
  }
}
