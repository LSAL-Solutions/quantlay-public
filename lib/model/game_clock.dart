import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../platform/reader_zone.dart';

/// A zone the site tells kickoffs in: its name, its short label (ET) and its
/// spoken one (Eastern).
typedef ReaderZone = ({String name, String label, String spoken});

/// Shared kickoff formatting. The event's instant stays unchanged; the venue
/// supplies its display zone independently of weather availability or the device.
abstract final class GameClock {
  static final Map<String, tz.Location> _locations = _initialize();
  static Map<String, tz.Location> _initialize() {
    tzdata.initializeTimeZones();
    return {};
  }

  static tz.TZDateTime inZone(DateTime at, String zone) => tz.TZDateTime.from(
    at,
    _locations.putIfAbsent(zone, () => tz.getLocation(zone)),
  );

  /// The American zones, each by its short and its spoken name. Arizona keeps
  /// its own clock: Mountain, without the summer hour.
  static const american = <ReaderZone>[
    (name: 'America/New_York', label: 'ET', spoken: 'Eastern'),
    (name: 'America/Chicago', label: 'CT', spoken: 'Central'),
    (name: 'America/Denver', label: 'MT', spoken: 'Mountain'),
    (name: 'America/Phoenix', label: 'MT', spoken: 'Mountain'),
    (name: 'America/Los_Angeles', label: 'PT', spoken: 'Pacific'),
    (name: 'America/Anchorage', label: 'AKT', spoken: 'Alaska'),
    (name: 'Pacific/Honolulu', label: 'HT', spoken: 'Hawaii'),
  ];

  /// The zone every kickoff and every time on the site is told in, chosen
  /// once from the reader's browser (see [placeReader]).
  static final ReaderZone reader = placeReader(browserTimeZone());

  /// Places a reader's zone among the American ones. An American zone keeps
  /// its own clock, whatever the browser calls it (Detroit is Eastern, Boise
  /// Mountain); a zone elsewhere in the Americas takes the American zone
  /// whose clock is nearest its own right now, the easternmost on a tie;
  /// anywhere else, or with no browser to ask, it is Eastern, as the
  /// league's schedule gives it.
  static ReaderZone placeReader(String? name, {DateTime? now}) {
    final eastern = american.first;
    if (name == null) return eastern;
    for (final zone in american) {
      if (zone.name == name) return zone;
    }
    const americas = ['America/', 'US/', 'Canada/', 'Mexico/'];
    if (!americas.any(name.startsWith)) return eastern;
    final at = now ?? DateTime.now();
    final own = _offset(at, name);
    if (own == null) return eastern;
    var nearest = eastern;
    int? gap;
    for (final zone in american) {
      final offset = _offset(at, zone.name);
      if (offset == null) continue;
      final d = (offset - own).inMinutes.abs();
      if (gap == null || d < gap) {
        nearest = zone;
        gap = d;
      }
    }
    return nearest;
  }

  static Duration? _offset(DateTime at, String zone) {
    try {
      return inZone(at, zone).timeZoneOffset;
    } catch (_) {
      return null;
    }
  }

  /// A moment on the reader's clock, with its zone: "4:58 PM ET".
  static String readerTime(DateTime at) =>
      '${timeLabel(inZone(at, reader.name))} ${reader.label}';

  /// A moment's calendar day on the reader's clock.
  static DateTime readerDay(DateTime at) {
    final t = inZone(at, reader.name);
    return DateTime.utc(t.year, t.month, t.day);
  }

  static String timeLabel(DateTime at) =>
      '${at.hour % 12 == 0 ? 12 : at.hour % 12}:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';

  /// Kickoff as every list and card on the site gives it: on the reader's
  /// clock ([reader]), labelled short, so the hero, the scene and the week's
  /// rail name one time for one game. The venue's zone stays for what
  /// depends on the ground (its daylight, its night), never for the time a
  /// reader compares.
  static String readerLabel(DateTime at, {bool compact = false}) {
    final local = inZone(at, reader.name);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (compact) {
      return '${days[local.weekday - 1]} ${timeLabel(local)} ${reader.label}';
    }
    return '${readerDate(at)} · ${timeLabel(local)} ${reader.label}';
  }

  /// The kickoff's day and date alone, on the reader's clock (Sun Sep 27):
  /// for a place where the time is already said nearby, as the phone's week
  /// finder says it above the scene.
  static String readerDate(DateTime at) {
    final local = inZone(at, reader.name);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${days[local.weekday - 1]} ${months[local.month - 1]} ${local.day}';
  }

  static String kickoffLabel(DateTime at, String zone, {bool compact = false}) {
    final local = inZone(at, zone);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (compact) {
      return '${days[local.weekday - 1]} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${days[local.weekday - 1]} ${months[local.month - 1]} ${local.day} · ${timeLabel(local)} ${local.timeZoneName}';
  }
}
