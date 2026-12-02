import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/venue_photo.dart';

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
      Text(context.t('venues_sub'), style: const TextStyle(color: AppColors.inkSoft)),
      const SizedBox(height: 20),
      AsyncView<List<Venue>>(
        load: api.venues,
        builder: (context, all) {
          final venues = [
            for (final v in all)
              if ((_district == null || v.district == _district) && (_format == null || v.formats.contains(_format))) v,
          ];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              MenuChip(
                label: context.t('filter_district'),
                anyLabel: context.t('filter_any_district'),
                value: _district,
                options: districtsOf(all),
                onChanged: (v) => setState(() => _district = v),
              ),
              MenuChip(
                label: context.t('filter_format'),
                anyLabel: context.t('filter_any_format'),
                value: _format,
                options: formats,
                onChanged: (v) => setState(() => _format = v),
              ),
            ]),
            const SizedBox(height: 24),
            if (venues.isEmpty)
              EmptyState(context.t('no_venues'), icon: Icons.stadium_outlined)
            else
              LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth < 560 ? 1 : (box.maxWidth < 960 ? 2 : 3);
                final width = (box.maxWidth - 16 * (columns - 1)) / columns;
                return Wrap(spacing: 16, runSpacing: 16, children: [
                  for (final v in venues)
                    SizedBox(width: width, height: width * (columns == 1 ? 0.85 : 1.1), child: VenueCard(v)),
                ]);
              }),
          ]);
        },
      ),
    ]);
  }
}
