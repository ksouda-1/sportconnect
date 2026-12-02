import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/match_filter_bar.dart';

class VenuesScreen extends StatefulWidget {
  const VenuesScreen({super.key});

  @override
  State<VenuesScreen> createState() => _VenuesScreenState();
}

class _VenuesScreenState extends State<VenuesScreen> {
  String? _district;
  String? _format;

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return PageBody(children: [
      PageTitle(context.t('venues_title')),
      Text(context.t('venues_sub')),
      const SizedBox(height: 16),
      FieldRow(children: [
        DistrictField(value: _district, onChanged: (v) => setState(() => _district = v)),
        ChoiceField(
          label: context.t('filter_format'),
          anyLabel: context.t('filter_any_format'),
          value: _format,
          options: {for (final f in formats) f: f},
          onChanged: (v) => setState(() => _format = v),
        ),
      ]),
      const SizedBox(height: 16),
      AsyncView<List<Venue>>(
        loadKey: (_district, _format),
        load: () => api.venues(district: _district, format: _format),
        builder: (context, venues) => venues.isEmpty
            ? EmptyState(context.t('no_venues'), icon: Icons.stadium_outlined)
            : Column(children: [for (final v in venues) _VenueCard(v)]),
      ),
    ]);
  }
}

class _VenueCard extends StatelessWidget {
  const _VenueCard(this.venue);
  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          onTap: () => context.go('/venues/${venue.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(venue.name, style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    [venue.district, if (venue.pitchType != null) context.pitchType(venue.pitchType!)].join(' · '),
                    style: text.bodyMedium?.copyWith(color: AppColors.inkSoft),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final f in venue.formats) Tag(f)]),
                  const SizedBox(height: 12),
                  Text(context.t('per_hour', {'price': context.lira(venue.pricePerHour)}),
                      style: const TextStyle(fontWeight: FontWeight.w500)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: AppColors.inkSoft),
            ]),
          ),
        ),
      ),
    );
  }
}
