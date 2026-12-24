/// Date words for the screens. Pure Dart, all in local time.
library;

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Wed, 23 December", as in the Home header.
String headerDate(DateTime when) {
  final d = when.toLocal();
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
}

/// "23 Dec".
String shortDate(DateTime when) {
  final d = when.toLocal();
  return '${d.day} ${_months[d.month - 1].substring(0, 3)}';
}

/// "today", "yesterday" or "20 Dec", as in the Recent list.
String dayLabel(DateTime when, DateTime now) {
  final d = when.toLocal();
  final today = now.toLocal();
  final day = DateTime(d.year, d.month, d.day);
  final todayStart = DateTime(today.year, today.month, today.day);
  final diff = todayStart.difference(day).inHours;
  if (diff == 0) return 'today';
  // 24 hours, give or take a daylight-saving hour.
  if (diff > 0 && diff <= 25) return 'yesterday';
  return shortDate(d);
}

/// "December" for "2026-12".
String monthNameOfKey(String monthKey) =>
    _months[int.parse(monthKey.substring(5, 7)) - 1];

/// "14:05".
String clockTime(DateTime when) {
  final d = when.toLocal();
  return '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}
