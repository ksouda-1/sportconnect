import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../widgets/common.dart';
import '../widgets/match_card.dart';

class MyMatchesScreen extends StatefulWidget {
  const MyMatchesScreen({super.key});

  @override
  State<MyMatchesScreen> createState() => _MyMatchesScreenState();
}

class _MyMatchesScreenState extends State<MyMatchesScreen> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return PageBody(children: [
      PageTitle(
        context.t('nav_my'),
        trailing: SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(context.t('my_upcoming'))),
            ButtonSegment(value: true, label: Text(context.t('my_past'))),
          ],
          selected: {_past},
          onSelectionChanged: (s) => setState(() => _past = s.first),
        ),
      ),
      AsyncView<List<Match>>(
        loadKey: _past,
        reloadOn: session.matchesChanged,
        load: () => session.api.myMatches(past: _past),
        builder: (context, matches) => matches.isEmpty
            ? EmptyState(
                context.t(_past ? 'my_past_empty' : 'my_upcoming_empty'),
                action: _past
                    ? null
                    : FilledButton(onPressed: () => context.go('/matches'), child: Text(context.t('find_match'))),
              )
            : Column(children: [for (final m in matches) MatchCard(m, isMine: m.hostId == session.user?.id)]),
      ),
    ]);
  }
}
