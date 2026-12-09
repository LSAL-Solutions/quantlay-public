import '../explorer/explorer_bundle.dart' show grouped;

const _numbers = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
];

/// A small count in words, as the boards write them ("Six lines").
String countInWords(int n) =>
    n >= 0 && n < _numbers.length ? _numbers[n] : grouped(n);

String sentenceCase(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
