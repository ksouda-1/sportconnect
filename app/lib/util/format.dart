import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/models.dart';
import '../l10n/strings.dart';

/// Istanbul is UTC+3 all year. Matches are always shown in Istanbul time, wherever the browser is.
DateTime istanbul(DateTime time) => time.toUtc().add(const Duration(hours: 3));

/// YYYY-MM-DD for the API's date filters.
String apiDate(DateTime istanbulDay) => istanbulDay.toIso8601String().substring(0, 10);

/// Today and the following days (Istanbul), as far ahead as the server generates slots.
List<DateTime> nextDays([DateTime? now]) {
  final t = istanbul(now ?? DateTime.now());
  return [for (var i = 0; i < 14; i++) DateTime.utc(t.year, t.month, t.day + i)];
}

extension FormatContext on BuildContext {
  String get _lang => Localizations.localeOf(this).languageCode;

  /// 20:00
  String time(DateTime t) => DateFormat('HH:mm', _lang).format(istanbul(t));

  /// 20:00–21:00
  String timeRange(DateTime a, DateTime b) => '${time(a)}–${time(b)}';

  /// Sat 5 Dec
  String day(DateTime t) => dayLabel(istanbul(t));

  /// Same, for a date that is already a day in Istanbul
  String dayLabel(DateTime d) => DateFormat('EEE d MMM', _lang).format(d);

  /// Days from today until [t], in Istanbul
  int _daysAway(DateTime t) => DateTime.parse(apiDate(istanbul(t))).difference(DateTime.parse(apiDate(istanbul(DateTime.now())))).inDays;

  /// Friday 4 December
  String longDay(DateTime time) => DateFormat('EEEE d MMMM', _lang).format(istanbul(time));

  /// "Today", "Tomorrow" or "Friday 4 December"
  String dayHeading(DateTime time) => switch (_daysAway(time)) {
        0 => t('today'),
        1 => t('tomorrow'),
        _ => longDay(time),
      };

  /// "Three spots left tomorrow at 21:00"
  String spotsHeadline(Match m) {
    final days = _daysAway(m.start);
    final when = switch (days) {
      0 => t(istanbul(m.start).hour >= 18 ? 'headline_tonight' : 'headline_today'),
      1 => t('headline_tomorrow'),
      _ => t('headline_on', {'day': days < 7 ? DateFormat('EEEE', _lang).format(istanbul(m.start)) : longDay(m.start)}),
    };
    final words = t('number_words').split(' ');
    final n = m.spotsLeft;
    return t(n == 1 ? 'headline_one' : 'headline_spots', {
      'n': n <= words.length ? words[n - 1] : n,
      'when': when,
      'time': time(m.start),
    });
  }

  /// December 2026
  String monthYear(DateTime t) => DateFormat('MMMM y', _lang).format(istanbul(t));

  /// 4.5 (English) or 4,5 (Turkish)
  String decimal(num n) => NumberFormat('0.0', _lang).format(n);

  /// ₺1,400 (English) or ₺1.400 (Turkish)
  String lira(num amount) => '₺${NumberFormat.decimalPattern(_lang).format(amount.round())}';

  /// "₺5,600 per hour", or clearly marked as an estimate
  String venuePrice(Venue v) => t(v.isEstimate ? 'per_hour_estimate' : 'per_hour', {'price': lira(v.pricePerHour)});
}
