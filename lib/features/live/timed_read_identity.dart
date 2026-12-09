import 'dart:convert';

import 'package:crypto/crypto.dart';

// Pinned LIVE_TIMED_STATE_CONDITIONING_HIERARCHY_V1 read authority. This is
// separate from the simulation probability-law and range versions.
const timedReadLaw = 'LIVE_TIMED_STATE_CONDITIONING_HIERARCHY_V1';
const timedReadMeasureVersion =
    'f0396429a3ce0e9e8ca8544eaef128bfabcd26abca9cd2a93cab9183939b0214';
const timedReadTiers = [
  'EXACT_TIMED_RECORDED_STATE', 'TIMED_DISTANCE_CELL', 'TIMED_DISTANCE_KERNEL',
];

class _StateFloat {
  const _StateFloat(this.value);
  final num value;
}

// Python's canonical receipts retain .0 for normalized clock/field/distance.
// Dart's web runtime erases the int/double distinction, so encode these fields
// explicitly. Scientific exponents and non-ASCII strings also match the source.
String _float(num value) {
  if (!value.isFinite) throw const FormatException('Nonfinite state identity');
  if (value == 0) return value.isNegative ? '-0.0' : '0.0';
  final sign = value.isNegative ? '-' : '';
  final parts = value.abs().toStringAsExponential().split('e');
  final exponent = int.parse(parts[1]);
  var digits = parts[0].replaceAll('.', '');
  while (digits.length > 1 && digits.endsWith('0')) {
    digits = digits.substring(0, digits.length - 1);
  }
  if (exponent < -4 || exponent >= 16) {
    final mantissa = digits.length == 1 ? digits : '${digits[0]}.${digits.substring(1)}';
    return '$sign${mantissa}e${exponent < 0 ? '-' : '+'}${exponent.abs().toString().padLeft(2, '0')}';
  }
  final position = exponent + 1;
  if (position <= 0) return '${sign}0.${'0' * -position}$digits';
  if (position >= digits.length) return '$sign$digits${'0' * (position - digits.length)}.0';
  return '$sign${digits.substring(0, position)}.${digits.substring(position)}';
}

int _compareUnicode(String a, String b) {
  final left = a.runes.toList(), right = b.runes.toList();
  for (var i = 0; i < left.length && i < right.length; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return left.length.compareTo(right.length);
}

String _canonical(Object? value) {
  if (value is _StateFloat) return _float(value.value);
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort(_compareUnicode);
    return '{${keys.map((key) => '${_canonical(key)}:${_canonical(value[key])}').join(',')}}';
  }
  if (value is List) return '[${value.map(_canonical).join(',')}]';
  if (value is double && value is! int) return _float(value);
  return jsonEncode(value).codeUnits.map((unit) => unit > 127
      ? '\\u${unit.toRadixString(16).padLeft(4, '0')}' : String.fromCharCode(unit)).join();
}

String timedIdentity(Object? value) => sha256.convert(utf8.encode(_canonical(value))).toString();

String timedObservationKey(Map bank, Map observedState) {
  final state = Map<String, dynamic>.from(observedState);
  for (final key in ['clock', 'field', 'distance']) {
    state[key] = _StateFloat(state[key] as num);
  }
  return timedIdentity({
    'game': bank['gameId'], 'issue': bank['issueAt'], 'state_timing': 'PRE_EVENT',
    'state': state, 'law': bank['readMeasureVersion'], 'tier': bank['conditioningTier'],
  });
}

String timedMembershipVersion(Map bank) => timedIdentity({
  'source': bank['membershipVersion'], 'law': bank['readMeasureVersion'], 'prefix_paths': bank['N'],
});
