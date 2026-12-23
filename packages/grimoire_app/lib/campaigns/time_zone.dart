import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

final _zoneName = RegExp(r'^(UTC|[A-Za-z_]+(?:/[A-Za-z0-9_+\-]+)+)$');

/// This computer's IANA time zone ("America/Vancouver"), which a schedule needs
/// to say what its times mean. Read from `TZ` when that names a zone, else from
/// where `/etc/localtime` points (macOS and Linux). Null when neither says; the
/// schedule is then saved without a zone, as an older web client would.
String? detectTimeZone({Map<String, String>? environment, String? Function()? localtimeTarget}) {
  final tz = (environment ?? Platform.environment)['TZ']?.replaceFirst(RegExp('^:'), '');
  if (tz != null && _zoneName.hasMatch(tz)) return tz;
  String? target;
  try {
    target = (localtimeTarget ?? () => Link('/etc/localtime').targetSync())();
  } on FileSystemException {
    target = null;
  }
  final match = RegExp(r'zoneinfo[^/]*/(.+)$').firstMatch(target ?? '');
  final zone = match?.group(1);
  return zone != null && _zoneName.hasMatch(zone) ? zone : null;
}

/// The zone new schedules are written in. Tests pin one.
final localTimeZoneProvider = Provider<String?>((ref) => detectTimeZone());
