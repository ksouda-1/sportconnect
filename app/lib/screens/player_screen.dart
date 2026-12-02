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
      for (final e in details.entries) Fact(context.t(e.key), [Text(e.value ?? context.t('not_set'))]),
    ]);
  }
}
