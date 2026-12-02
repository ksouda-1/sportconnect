import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/match_card.dart';
import '../widgets/match_filter_bar.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  MatchFilters _filters = const MatchFilters();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return PageBody(children: [
      PageTitle(
        context.t('matches_title'),
        trailing: FilledButton.icon(
          onPressed: () => context.go('/venues'),
          icon: const Icon(Icons.add),
          label: Text(context.t('host_match')),
        ),
      ),
      MatchFilterBar(filters: _filters, days: nextDays(), onChanged: (f) => setState(() => _filters = f)),
      const SizedBox(height: 16),
      AsyncView<List<Match>>(
        loadKey: _filters,
        reloadOn: session.matchesChanged,
        load: () => session.api.matches(_filters),
        builder: (context, matches) => matches.isEmpty
            ? EmptyState(
                context.t(_filters.isEmpty ? 'no_matches' : 'no_matches_filtered'),
                action: _filters.isEmpty
                    ? null
                    : OutlinedButton(
                        onPressed: () => setState(() => _filters = const MatchFilters()),
                        child: Text(context.t('clear_filters')),
                      ),
              )
            : Column(children: [
                for (final m in matches) MatchCard(m, isMine: session.isLoggedIn && m.hostId == session.user!.id),
              ]),
      ),
    ]);
  }
}
