import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/format.dart';
import 'common.dart';

class MatchFilterBar extends StatelessWidget {
  const MatchFilterBar({super.key, required this.filters, required this.days, required this.onChanged});
  final MatchFilters filters;
  final List<DateTime> days;
  final ValueChanged<MatchFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    // Copies the current filters with one value replaced; null clears that filter
    void change({
      String? Function()? district,
      String? Function()? format,
      String? Function()? date,
      bool? hasSpace,
      bool? campusOnly,
    }) =>
        onChanged(MatchFilters(
          district: district == null ? filters.district : district(),
          format: format == null ? filters.format : format(),
          date: date == null ? filters.date : date(),
          hasSpace: hasSpace ?? filters.hasSpace,
          campusOnly: campusOnly ?? filters.campusOnly,
        ));

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldRow(children: [
        ChoiceField(
          label: context.t('filter_date'),
          anyLabel: context.t('filter_any_date'),
          value: filters.date,
          options: {for (final d in days) apiDate(d): context.dayLabel(d)},
          onChanged: (v) => change(date: () => v),
        ),
        DistrictField(value: filters.district, onChanged: (v) => change(district: () => v)),
        ChoiceField(
          label: context.t('filter_format'),
          anyLabel: context.t('filter_any_format'),
          value: filters.format,
          options: {for (final f in formats) f: f},
          onChanged: (v) => change(format: () => v),
        ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilterChip(
          label: Text(context.t('filter_has_space')),
          selected: filters.hasSpace,
          onSelected: (v) => change(hasSpace: v),
        ),
        FilterChip(
          label: Text(context.t('filter_campus')),
          selected: filters.campusOnly,
          onSelected: (v) => change(campusOnly: v),
        ),
      ]),
    ]);
  }
}

/// Fields next to each other, or below each other on phones.
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final perRow = box.maxWidth >= 560 ? children.length : 1;
          final width = (box.maxWidth - 12 * (perRow - 1)) / perRow;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final child in children) SizedBox(width: width, child: child),
          ]);
        },
      );
}

/// Districts that have venues. Stays usable with just "All districts" if they can't be loaded.
class DistrictField extends StatefulWidget {
  const DistrictField({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<DistrictField> createState() => _DistrictFieldState();
}

class _DistrictFieldState extends State<DistrictField> {
  late final Future<List<String>> _districts = context.read<Session>().api.districts();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _districts,
        builder: (context, snapshot) => ChoiceField(
          label: context.t('filter_district'),
          anyLabel: context.t('filter_any_district'),
          value: widget.value,
          options: {for (final d in snapshot.data ?? const <String>[]) d: d},
          onChanged: widget.onChanged,
        ),
      );
}
