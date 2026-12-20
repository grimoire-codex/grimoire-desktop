/// A campaign's session schedule and its availability chart: how a schedule is
/// described, edited and saved, and which upcoming dates it gives. Mirrors the
/// web's `ScheduleEditor.tsx`, `_scheduleShared.ts` and `AvailabilityChart.tsx`,
/// and the server's `services/campaigns/schedule.py`, whose date rules
/// [ScheduleDraft.nextDates] repeats so the editor can preview a schedule before
/// it is saved. The server still decides the dates everyone sees.
library;

import 'generated/models.g.dart';

/// The kinds of schedule, in the order the editor offers them.
const scheduleFrequencies = ['weekly', 'biweekly', 'monthly', 'rotation', 'custom'];

const frequencyLabels = {
  'weekly': 'Weekly',
  'biweekly': 'Every other week',
  'monthly': 'Monthly',
  'rotation': 'Rotating',
  'custom': 'Custom dates',
};

/// Monday first, as the server counts weekdays (0 is Monday).
const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// The weeks a monthly schedule can fall on; -1 is the last.
const monthlyWeeks = [1, 2, 3, 4, -1];

const monthlyWeekLabels = {1: '1st', 2: '2nd', 3: '3rd', 4: '4th', -1: 'Last'};

/// How many weeks a rotating schedule's cycle may have.
const rotationLengths = [2, 3, 4];

/// The answers a player can give for a session.
const availabilityStatuses = ['available', 'tentative', 'unavailable'];

const availabilityLabels = {
  'available': 'Available',
  'tentative': 'Tentative',
  'unavailable': 'Unavailable',
};

/// A schedule as the editor holds it. Every kind's fields are kept while the GM
/// switches between kinds; [toUpsert] sends only the chosen kind's.
class ScheduleDraft {
  const ScheduleDraft({
    this.frequency = 'weekly',
    this.days = const [],
    this.monthlyWeek = 1,
    this.rotation = const [[], []],
    this.rotationReference,
    this.biweeklyReference,
    this.customDates = const [],
    this.timeLocal,
    this.timezone,
  });

  /// A saved schedule's definition, as GET /schedule returns it.
  factory ScheduleDraft.fromDefinition(Map<String, Object?> json) {
    final saved = ScheduleUpsert.fromJson(json);
    final days = [for (final d in saved.days) d];
    final rotation = saved.rotation;
    return ScheduleDraft(
      frequency: scheduleFrequencies.contains(saved.frequency) ? saved.frequency : 'weekly',
      days: days,
      monthlyWeek: monthlyWeeks.contains(saved.monthlyWeek) ? saved.monthlyWeek! : 1,
      rotation: rotation != null && rotationLengths.contains(rotation.length)
          ? [for (final week in rotation) _sortedUnique(week)]
          : [_sortedUnique(days), const []],
      rotationReference: saved.rotationReference,
      biweeklyReference: saved.biweeklyReference,
      customDates: _sortedUnique(saved.customDates ?? const []),
      // A row the server has not moved to local time yet still reads, as the
      // calendar feed reads it.
      timeLocal: saved.timeLocal ?? saved.timeUtc,
      timezone: saved.timezone,
    );
  }

  final String frequency;

  /// Weekdays, 0 for Monday. A monthly schedule uses only the first.
  final List<int> days;
  final int monthlyWeek;

  /// The weekdays of each week in a rotating cycle; an empty week is a week off.
  final List<List<int>> rotation;

  /// A date in the cycle's first week, `YYYY-MM-DD`; today when unset.
  final String? rotationReference;

  /// A date in one of the "on" weeks of an every-other-week schedule.
  final String? biweeklyReference;
  final List<String> customDates;

  /// `HH:MM` in [timezone], or null for no set time.
  final String? timeLocal;

  /// The IANA zone the days and time are in.
  final String? timezone;

  ScheduleDraft copyWith({
    String? frequency,
    List<int>? days,
    int? monthlyWeek,
    List<List<int>>? rotation,
    String? rotationReference,
    String? biweeklyReference,
    List<String>? customDates,
    String? Function()? timeLocal,
    String? Function()? timezone,
  }) => ScheduleDraft(
    frequency: frequency ?? this.frequency,
    days: days ?? this.days,
    monthlyWeek: monthlyWeek ?? this.monthlyWeek,
    rotation: rotation ?? this.rotation,
    rotationReference: rotationReference ?? this.rotationReference,
    biweeklyReference: biweeklyReference ?? this.biweeklyReference,
    customDates: customDates ?? this.customDates,
    timeLocal: timeLocal != null ? timeLocal() : this.timeLocal,
    timezone: timezone != null ? timezone() : this.timezone,
  );

  /// Turns weekday [day] on or off. A monthly schedule has one day, so picking
  /// one replaces it.
  ScheduleDraft toggleDay(int day) {
    if (frequency == 'monthly') return copyWith(days: [day]);
    return copyWith(
      days: days.contains(day) ? [...days.where((d) => d != day)] : _sortedUnique([...days, day]),
    );
  }

  ScheduleDraft toggleRotationDay(int week, int day) => copyWith(
    rotation: [
      for (var i = 0; i < rotation.length; i++)
        i != week
            ? rotation[i]
            : rotation[i].contains(day)
            ? [...rotation[i].where((d) => d != day)]
            : _sortedUnique([...rotation[i], day]),
    ],
  );

  /// Lengthening keeps the weeks already set and adds weeks off; shortening
  /// drops the last weeks.
  ScheduleDraft withRotationLength(int weeks) => copyWith(
    rotation: [for (var i = 0; i < weeks; i++) i < rotation.length ? rotation[i] : const []],
  );

  ScheduleDraft addCustomDate(String date) =>
      copyWith(customDates: _sortedUnique([...customDates, date]));

  ScheduleDraft removeCustomDate(String date) =>
      copyWith(customDates: [...customDates.where((d) => d != date)]);

  /// The weekdays the chosen kind uses.
  List<int> get activeDays => switch (frequency) {
    'rotation' => _sortedUnique([for (final week in rotation) ...week]),
    'monthly' => days.isEmpty ? const [] : [days.first],
    'custom' => const [],
    _ => days,
  };

  /// What stops the draft being saved, in the web's words, or null.
  String? get problem {
    if (frequency == 'custom') return customDates.isEmpty ? 'Add at least one date.' : null;
    return activeDays.isEmpty ? 'Select at least one day.' : null;
  }

  /// The body for PUT /schedule. [today] fills an unset reference date, as the
  /// web does.
  ScheduleUpsert toUpsert({required bool enabled, required String today}) => ScheduleUpsert(
    frequency: frequency,
    days: activeDays,
    timeLocal: timeLocal,
    timezone: timezone,
    biweeklyReference: frequency == 'biweekly' ? (biweeklyReference ?? today) : null,
    monthlyWeek: frequency == 'monthly' ? monthlyWeek : null,
    rotation: frequency == 'rotation' ? rotation : null,
    rotationReference: frequency == 'rotation' ? (rotationReference ?? today) : null,
    customDates: frequency == 'custom' ? customDates : null,
    enabled: enabled,
  );

  /// The pattern in words, without the time: "Weekly - Friday & Saturday".
  String get description {
    final kind = frequencyLabels[frequency] ?? frequency;
    final pattern = switch (frequency) {
      'custom' => customDates.length == 1 ? '1 date' : '${customDates.length} dates',
      'monthly' =>
        days.isEmpty
            ? ''
            : '${monthlyWeekLabels[monthlyWeek]} ${_dayName(days.first)} of the month',
      'rotation' => [
        for (var i = 0; i < rotation.length; i++)
          'Week ${i + 1}: ${rotation[i].isEmpty ? 'off' : rotation[i].map(_dayName).join(' & ')}',
      ].join(' / '),
      _ => days.map(_dayName).join(' & '),
    };
    return pattern.isEmpty ? kind : '$kind - $pattern';
  }

  /// The next [count] session dates as `YYYY-MM-DD`, counted from [today] the
  /// way the server counts them: from the day before, so an evening session
  /// west of UTC is not dropped before midnight.
  List<String> nextDates({required DateTime today, int count = 10}) {
    final start = _day(today).subtract(const Duration(days: 1));
    switch (frequency) {
      case 'custom':
        final from = _iso(start);
        return [
          for (final d in customDates)
            if (_parseIso(d) != null && d.compareTo(from) >= 0) d,
        ].take(count).toList();
      case 'rotation':
        return _rotationDates(start, count);
      case 'monthly':
        return _monthlyDates(start, count);
    }
    if (days.isEmpty) return const [];
    final reference = frequency == 'biweekly' ? _parseIso(biweeklyReference ?? '') : null;
    final refMonday = reference == null ? null : _monday(reference);
    final results = <String>[];
    var candidate = start;
    for (var searched = 0; results.length < count && searched < 365 * 2; searched++) {
      candidate = candidate.add(const Duration(days: 1));
      if (!days.contains(candidate.weekday - 1)) continue;
      if (refMonday != null && _weeksBetween(refMonday, _monday(candidate)).isOdd) continue;
      results.add(_iso(candidate));
    }
    return results;
  }

  List<String> _monthlyDates(DateTime start, int count) {
    if (days.isEmpty) return const [];
    final results = <String>[];
    var year = start.year;
    var month = start.month;
    for (var i = 0; i < 24 && results.length < count; i++) {
      final d = nthWeekdayOfMonth(year, month, days.first, monthlyWeek);
      if (d != null && !d.isBefore(start)) results.add(_iso(d));
      if (++month > 12) {
        month = 1;
        year++;
      }
    }
    return results;
  }

  List<String> _rotationDates(DateTime start, int count) {
    if (!rotationLengths.contains(rotation.length) || rotation.every((w) => w.isEmpty)) {
      return const [];
    }
    final refMonday = _monday(_parseIso(rotationReference ?? '') ?? start);
    final results = <String>[];
    var candidate = start;
    for (var i = 0; i < 365 * 2 && results.length < count; i++) {
      candidate = candidate.add(const Duration(days: 1));
      final index = _weeksBetween(refMonday, _monday(candidate)) % rotation.length;
      if (rotation[index].contains(candidate.weekday - 1)) results.add(_iso(candidate));
    }
    return results;
  }
}

/// The [n]th [weekday] (0 Monday) of a month, -1 for the last, or null when the
/// month has no such week.
DateTime? nthWeekdayOfMonth(int year, int month, int weekday, int n) {
  final first = DateTime.utc(year, month);
  final firstMatch = first.add(Duration(days: (weekday - (first.weekday - 1)) % 7));
  if (n == -1) {
    var last = firstMatch;
    while (last.add(const Duration(days: 7)).month == month) {
      last = last.add(const Duration(days: 7));
    }
    return last;
  }
  final d = firstMatch.add(Duration(days: 7 * (n - 1)));
  return d.month == month ? d : null;
}

/// `HH:MM` as hour and minute, or null when it is not a clock.
({int hour, int minute})? parseClock(String? value) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(value ?? '');
  if (m == null) return null;
  final hour = int.parse(m.group(1)!);
  final minute = int.parse(m.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour: hour, minute: minute);
}

String formatClock(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// A date as `YYYY-MM-DD`.
String isoDate(DateTime day) => _iso(_day(day));

/// `YYYY-MM-DD` as a date, or null.
DateTime? parseIsoDate(String value) => _parseIso(value);

/// The schedule GET /schedule returned, as a draft, or null when there is none.
ScheduleDraft? scheduleDraftOf(ScheduleOut schedule) =>
    schedule.definition == null ? null : ScheduleDraft.fromDefinition(schedule.definition!);

/// How a chart row is named: the display name when there is one.
String availabilityName(AvailabilityRow row) =>
    (row.displayName ?? '').trim().isNotEmpty ? row.displayName!.trim() : row.username;

/// Who has answered what for [date].
typedef AvailabilityTally = ({int available, int tentative, int unavailable, int unanswered});

AvailabilityTally availabilityTally(AvailabilityOut chart, String date) {
  var available = 0, tentative = 0, unavailable = 0, unanswered = 0;
  for (final row in chart.rows) {
    switch (row.dates[date]?.status) {
      case 'available':
        available++;
      case 'tentative':
        tentative++;
      case 'unavailable':
        unavailable++;
      default:
        unanswered++;
    }
  }
  return (
    available: available,
    tentative: tentative,
    unavailable: unavailable,
    unanswered: unanswered,
  );
}

/// Whether [date] is called off, by the chart's list or any row's mark.
bool isCancelledDate(AvailabilityOut chart, String date) =>
    chart.cancelledDates.contains(date) ||
    chart.rows.any((r) => r.dates[date]?.isCancelled == true);

String _dayName(int day) => day >= 0 && day < 7 ? weekdayNames[day] : '';

List<T> _sortedUnique<T extends Comparable<Object>>(Iterable<T> values) =>
    values.toSet().toList()..sort();

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

DateTime _monday(DateTime d) => d.subtract(Duration(days: d.weekday - 1));

int _weeksBetween(DateTime fromMonday, DateTime toMonday) =>
    (toMonday.difference(fromMonday).inHours / (24 * 7)).round();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime? _parseIso(String value) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (m == null) return null;
  final d = DateTime.utc(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  return _iso(d) == value ? d : null;
}
