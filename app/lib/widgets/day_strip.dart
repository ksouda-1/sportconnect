import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../util/format.dart';

/// A row of days to choose from, like a calendar. Scrolls sideways when it doesn't fit.
class DayStrip extends StatelessWidget {
  const DayStrip({
    super.key,
    required this.days,
    required this.selected,
    required this.onSelected,
    this.withAll = false,
    this.isEmpty,
  });
  final List<DateTime> days;

  /// Null when all days are shown, which needs [withAll].
  final DateTime? selected;
  final ValueChanged<DateTime?> onSelected;

  /// Start with a button for all days.
  final bool withAll;

  /// Days with nothing on them are dimmed, but can still be chosen.
  final bool Function(DateTime day)? isEmpty;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 6, children: [
        if (withAll)
          _Day(context.t('days_all'), context.t('days_all_2'),
              selected: selected == null, onTap: () => onSelected(null)),
        for (final d in days)
          _Day(
            '${d.day}',
            DateFormat('EEE', language).format(d),
            label: context.dayLabel(d),
            selected: d == selected,
            dimmed: isEmpty?.call(d) ?? false,
            onTap: () => onSelected(d),
          ),
      ]),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(this.top, this.bottom, {required this.selected, required this.onTap, this.label, this.dimmed = false});
  final String top;
  final String bottom;
  final String? label;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label ?? '$top $bottom',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: selected ? AppColors.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Opacity(
              opacity: dimmed && !selected ? 0.45 : 1,
              child: Container(
                width: 68,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  Text(top, style: display(30, color: selected ? AppColors.night : AppColors.ink)),
                  const SizedBox(height: 2),
                  Text(
                    bottom,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                      color: selected ? const Color(0xFF33483D) : AppColors.inkSoft,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
