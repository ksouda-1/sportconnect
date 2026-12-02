import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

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

  /// December 2026
  String monthYear(DateTime t) => DateFormat('MMMM y', _lang).format(istanbul(t));

  /// ₺1,400 (English) or ₺1.400 (Turkish)
  String lira(num amount) => '₺${NumberFormat.decimalPattern(_lang).format(amount.round())}';
}
