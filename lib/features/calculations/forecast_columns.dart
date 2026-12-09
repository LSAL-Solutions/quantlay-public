import 'dart:collection';
import 'dart:typed_data';

/// One retained measure, a value per row. Storage is 16-bit when every value
/// fits beside the null sentinel and 32-bit otherwise. The sentinel is the
/// storage type's minimum, which no stored value may take, so a null never
/// collides with a recorded count.
class ForecastColumn extends ListBase<int?> {
  ForecastColumn._(this.data)
    : _missing = data is Int16List ? _missing16 : _missing32;

  /// A column over existing typed storage, as a worker transfer delivers it.
  factory ForecastColumn.view(List<int> data) {
    if (data is! Int16List && data is! Int32List) {
      throw const FormatException('Unsupported retained column storage.');
    }
    return ForecastColumn._(data);
  }

  /// A column computed row by row, in 32-bit storage.
  factory ForecastColumn.generate(int length, int? Function(int row) value) {
    final storage = Int32List(length);
    for (var i = 0; i < length; i++) {
      final v = value(i);
      if (v != null && (v <= _missing32 || v > _max32)) {
        throw const FormatException('A derived measure is out of range.');
      }
      storage[i] = v ?? _missing32;
    }
    return ForecastColumn._(storage);
  }

  static const _missing16 = -0x8000, _max16 = 0x7fff;
  static const _missing32 = -0x80000000, _max32 = 0x7fffffff;

  /// 16 when every value fits a 16-bit slot without meeting the sentinel,
  /// 32 when it fits a 32-bit one. Anything wider is refused.
  static int widthOf(Iterable<int?> values) {
    var width = 16;
    for (final v in values) {
      if (v == null || (v > _missing16 && v <= _max16)) continue;
      if (v > _missing32 && v <= _max32) {
        width = 32;
        continue;
      }
      throw const FormatException('A retained measure is out of range.');
    }
    return width;
  }

  /// Writes [values] into [storage] from [start], each null as the sentinel.
  static void fill(List<int> storage, List<int?> values, int start) {
    final missing = storage is Int16List ? _missing16 : _missing32;
    for (var i = 0; i < values.length; i++) {
      storage[start + i] = values[i] ?? missing;
    }
  }

  final List<int> data;
  final int _missing;

  @override
  int get length => data.length;
  @override
  set length(int _) =>
      throw UnsupportedError('A retained column has a fixed length.');
  @override
  int? operator [](int index) {
    final v = data[index];
    return v == _missing ? null : v;
  }

  @override
  void operator []=(int index, int? value) =>
      throw UnsupportedError('A retained column is read-only.');
}

/// A dense population as both sides of the worker boundary hold it: the five
/// score checkpoints and every retained measure, in typed storage. Measures
/// are packed into one 16-bit and one 32-bit block, so a whole population is
/// four buffers that transfer between threads without being encoded.
class ForecastColumns {
  ForecastColumns._({
    required this.length,
    required this.margins,
    required this.totals,
    required this.values16,
    required this.values32,
    required this.keys,
    required this.widths,
  }) : measures = _views(
         length,
         margins,
         totals,
         values16,
         values32,
         keys,
         widths,
       );

  /// Checks the storage against its shape, then views each measure's slice.
  static Map<String, ForecastColumn> _views(
    int length,
    Int16List margins,
    Int16List totals,
    Int16List values16,
    Int32List values32,
    List<String> keys,
    List<int> widths,
  ) {
    final narrow = widths.where((w) => w == 16).length;
    if (length < 0 ||
        margins.length != length * checkpoints ||
        totals.length != length * checkpoints ||
        keys.length != widths.length ||
        keys.toSet().length != keys.length ||
        widths.any((w) => w != 16 && w != 32) ||
        values16.length != narrow * length ||
        values32.length != (widths.length - narrow) * length) {
      throw const FormatException('The retained columns are incomplete.');
    }
    final views = <String, ForecastColumn>{};
    var at16 = 0, at32 = 0;
    for (var i = 0; i < keys.length; i++) {
      if (widths[i] == 16) {
        final start = at16++ * length;
        views[keys[i]] = ForecastColumn.view(
          Int16List.sublistView(values16, start, start + length),
        );
      } else {
        final start = at32++ * length;
        views[keys[i]] = ForecastColumn.view(
          Int32List.sublistView(values32, start, start + length),
        );
      }
    }
    return Map.unmodifiable(views);
  }

  /// Packs score checkpoints and measure values, each measure in the
  /// narrowest storage that keeps every value exact.
  factory ForecastColumns.pack({
    required int length,
    required Int16List margins,
    required Int16List totals,
    required List<(String, List<int?>)> measures,
  }) {
    final widths = [
      for (final (_, values) in measures)
        values.length == length
            ? ForecastColumn.widthOf(values)
            : throw const FormatException('The full population is incomplete.'),
    ];
    final values16 = Int16List(widths.where((w) => w == 16).length * length);
    final values32 = Int32List(widths.where((w) => w == 32).length * length);
    var at16 = 0, at32 = 0;
    for (var i = 0; i < measures.length; i++) {
      if (widths[i] == 16) {
        ForecastColumn.fill(values16, measures[i].$2, at16++ * length);
      } else {
        ForecastColumn.fill(values32, measures[i].$2, at32++ * length);
      }
    }
    return ForecastColumns._(
      length: length,
      margins: margins,
      totals: totals,
      values16: values16,
      values32: values32,
      keys: List.unmodifiable([for (final (key, _) in measures) key]),
      widths: List.unmodifiable(widths),
    );
  }

  /// Reassembles columns from [shape] and storage received from a transfer.
  factory ForecastColumns.fromShape(
    Map<String, dynamic> shape, {
    required Int16List margins,
    required Int16List totals,
    required Int16List values16,
    required Int32List values32,
  }) => ForecastColumns._(
    length: shape['length'] as int,
    margins: margins,
    totals: totals,
    values16: values16,
    values32: values32,
    keys: List.unmodifiable((shape['keys'] as List).cast<String>()),
    widths: List.unmodifiable((shape['widths'] as List).cast<int>()),
  );

  static const checkpoints = 5;
  final int length;

  /// Row-major: row `r` checkpoint `k` sits at `r * 5 + k`.
  final Int16List margins, totals;
  final Int16List values16;
  final Int32List values32;
  final List<String> keys;
  final List<int> widths;

  /// Every measure by key, each a read-only view into the packed storage.
  final Map<String, ForecastColumn> measures;

  int margin(int row, int checkpoint) => margins[row * checkpoints + checkpoint];
  int total(int row, int checkpoint) => totals[row * checkpoints + checkpoint];

  /// Everything except the values: crosses as JSON beside the storage.
  Map<String, Object> get shape => {
    'length': length,
    'keys': keys,
    'widths': widths,
  };

  /// A private copy of every buffer. A sender transfers the copy and keeps
  /// its own storage, so views held on this side are never detached.
  ForecastColumns copy() => ForecastColumns._(
    length: length,
    margins: Int16List.fromList(margins),
    totals: Int16List.fromList(totals),
    values16: Int16List.fromList(values16),
    values32: Int32List.fromList(values32),
    keys: keys,
    widths: widths,
  );
}
