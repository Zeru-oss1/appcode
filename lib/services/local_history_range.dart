/// Half-open device-local calendar bounds. Construct midnights by date rather
/// than adding 24 hours, so a change of UTC offset does not move a boundary.
class LocalHistoryRange {
  final DateTime start;
  final DateTime end;

  const LocalHistoryRange._(this.start, this.end);

  factory LocalHistoryRange.day(DateTime day) => LocalHistoryRange._(
    DateTime(day.year, day.month, day.day),
    DateTime(day.year, day.month, day.day + 1),
  );

  factory LocalHistoryRange.retained(DateTime now, int days) => LocalHistoryRange._(
    DateTime(now.year, now.month, now.day - (days - 1)),
    DateTime(now.year, now.month, now.day + 1),
  );

  bool sameBounds(LocalHistoryRange? other) =>
      other != null && start.isAtSameMomentAs(other.start) && end.isAtSameMomentAs(other.end);

  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(end);
}
