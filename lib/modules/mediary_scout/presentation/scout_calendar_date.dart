/// Matches the Scout server's date badges and its Asia/Shanghai patrol calendar.
String scoutCalendarDate(DateTime instant) {
  final date = instant.toUtc().add(const Duration(hours: 8));
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
