/// What the Desk drew beside its words: the gateway's generative-UI parts
/// (`UiTree`, assistant-ui's IR), each drawn with the site's own elements.
/// Facts, tables, charts and comparisons are read-only; a tracked line and
/// a task carry the reader's Accept. Sources gather under the answer
/// ([SourcesBar]) and receipts stay behind "Sources & calculations", so
/// neither is drawn here.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../account/account_scope.dart';
import '../account/auth0_account_provider.dart';
import '../account/season_pass_sheet.dart';
import '../picks/picks.dart';
import '../reading/game_reading_repository.dart';
import 'chat_events.dart';
import 'desk_api.dart';
import 'desk_tracker.dart';
import 'elements/element_parts.dart';
import 'elements/heat_grid.dart';
import 'elements/line_tracker.dart';
import 'elements/task_proposal.dart';

/// What the cards may do for the reader.
class DeskCardHooks {
  const DeskCardHooks({this.onSuggest, this.readings, this.createTask});

  /// A button's words go to the composer (never sent by themselves).
  final ValueChanged<String>? onSuggest;

  /// The published readings, for saving a tracked line as a pick.
  final GameReadingRepository? readings;

  /// Sets up a proposed task on the reader's account.
  final Future<TaskOutcome> Function(Map<String, Object?> props)? createTask;
}

/// The parts that stand beside an answer rather than in it.
const _hidden = {'Receipt', 'Sources'};

/// Whether a tree draws anything here.
bool drawsCards(UiTree tree) => tree.root.any(_draws);
bool _draws(UiNode n) =>
    !_hidden.contains(n.type) &&
    (n.children.isEmpty || n.children.any(_draws) || n.props.isNotEmpty);

class DeskCards extends StatelessWidget {
  const DeskCards({
    super.key,
    required this.trees,
    this.hooks = const DeskCardHooks(),
  });
  final List<UiTree> trees;
  final DeskCardHooks hooks;

  @override
  Widget build(BuildContext context) {
    final nodes = [
      for (final tree in trees)
        for (final node in tree.root)
          if (_draws(node)) node,
    ];
    if (nodes.isEmpty) return const SizedBox.shrink();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [for (final n in nodes) DeskPart(node: n, hooks: hooks)],
    );
  }
}

/// One part, drawn by its type; anything unknown is read as words.
class DeskPart extends StatelessWidget {
  const DeskPart({super.key, required this.node, required this.hooks});
  final UiNode node;
  final DeskCardHooks hooks;

  @override
  Widget build(BuildContext context) {
    final p = node.props, type = context.qlType, scheme = context.qlScheme;
    Widget kids({bool row = false}) {
      final children = [
        for (final c in node.children)
          if (_draws(c)) DeskPart(node: c, hooks: hooks),
      ];
      return row
          ? QWrap(gap: QSpace.snug, lineGap: QSpace.snug, children: children)
          : QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: children,
            );
    }

    switch (node.type) {
      case 'Receipt' || 'Sources':
        return const SizedBox.shrink();
      case 'Text':
        final text = '${p['text'] ?? ''}';
        return Text(
          text,
          style: switch (p['tone']) {
            'kicker' => type.kicker,
            'muted' => type.caption,
            'strong' => weighted(type.bodyEmphasis, FontWeight.w600),
            _ => type.body,
          },
        );
      case 'Row':
        return kids(row: true);
      case 'Col':
        return kids();
      case 'Card':
        return DecoratedBox(
          decoration: elementSurface(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                if (p['title'] is String)
                  Text(
                    p['title'] as String,
                    style: weighted(type.label, FontWeight.w600),
                  ),
                if (p['subtitle'] is String)
                  Text(p['subtitle'] as String, style: type.caption),
                kids(),
              ],
            ),
          ),
        );
      case 'Facts':
        return _Facts(items: (p['items'] as List?) ?? const []);
      case 'DataTable':
        return _Table(props: p);
      case 'Chart':
        return _Chart(props: p);
      case 'ComparisonCard':
        return _Comparison(props: p);
      case 'HeatGrid':
        return DecoratedBox(
          decoration: elementSurface(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 14, 12),
            child: HeatGrid.fromProps(p) ?? Text(node.asText, style: type.body),
          ),
        );
      case 'Ticket':
        return _Ticket(props: p, readings: hooks.readings, key: ValueKey(node.key));
      case 'LineTracker':
        return _Tracker(
          props: p,
          readings: hooks.readings,
          key: ValueKey(node.key),
        );
      case 'TaskProposal':
        return _Task(
          props: p,
          create: hooks.createTask,
          key: ValueKey(node.key),
        );
      case 'GuardrailNotice':
        // A tool's refusal: said quietly, never as an alarm.
        final detail = p['detail'] as String?;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Couldn’t read that: ${detail ?? '${p['code']}'.replaceAll('_', ' ').toLowerCase()}.',
                style: type.caption,
              ),
            ),
          ],
        );
      case 'Button':
        final label = '${p['label'] ?? ''}';
        if (label.isEmpty) return const SizedBox.shrink();
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: p['variant'] == 'quiet'
              ? TextButton(
                  onPressed: hooks.onSuggest == null
                      ? null
                      : () => hooks.onSuggest!(label),
                  child: Text(label),
                )
              : OutlinedButton(
                  onPressed: hooks.onSuggest == null
                      ? null
                      : () => hooks.onSuggest!(label),
                  child: Text(label),
                ),
        );
      default:
        final text = node.asText;
        return text.isEmpty
            ? const SizedBox.shrink()
            : Text(text, style: type.body);
    }
  }
}

String _value(Object? v) {
  if (v is List) return v.map(_value).join(', ');
  if (v is double) {
    return v == v.roundToDouble()
        ? '${v.round()}'
        : v.toStringAsFixed(v.abs() < 1 ? 3 : 1);
  }
  return v == null ? '—' : '$v';
}

/// Labelled values: the label quiet at the left, the value in the data face.
class _Facts extends StatelessWidget {
  const _Facts({required this.items});
  final List<Object?> items;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final rows = [
      for (final i in items)
        if (i is Map) i,
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: elementSurface(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (n, f) in rows.indexed) ...[
              if (n > 0)
                const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        '${f['label'] ?? ''}'.replaceAll('_', ' '),
                        style: type.body.copyWith(
                          color: context.qlScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: _value(f['value']),
                              style: type.dataStrong,
                            ),
                            if (f['unit'] != null)
                              TextSpan(
                                text: ' ${f['unit']}',
                                style: type.metadata,
                              ),
                          ],
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rows of data, sideways-scrolling past the screen, the primary column
/// first and in the label weight.
class _Table extends StatelessWidget {
  const _Table({required this.props});
  final Map<String, Object?> props;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final columns = [
      for (final c in (props['columns'] as List?) ?? const [])
        if (c is Map && c['key'] != null) c,
    ];
    final data = [
      for (final r in (props['data'] as List?) ?? const [])
        if (r is Map) r,
    ];
    if (columns.isEmpty) return const SizedBox.shrink();
    if (data.isEmpty) {
      return Text(
        '${props['emptyMessage'] ?? 'Nothing to show.'}',
        style: type.caption,
      );
    }
    Widget cell(String text, TextStyle style, {bool end = false}) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 7, 16, 7),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Text(
          text,
          style: style,
          textAlign: end ? TextAlign.end : TextAlign.start,
        ),
      ),
    );
    return DecoratedBox(
      decoration: elementSurface(context),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(
            horizontalInside: BorderSide(color: scheme.outlineVariant),
          ),
          children: [
            TableRow(
              children: [
                for (final c in columns)
                  cell(
                    '${c['label'] ?? c['key']}'.replaceAll('_', ' '),
                    weighted(type.labelMedium, FontWeight.w600),
                  ),
              ],
            ),
            for (final r in data.take(64))
              TableRow(
                children: [
                  for (final (i, c) in columns.indexed)
                    cell(
                      _value(r[c['key']]),
                      i == 0 || c['priority'] == 'primary'
                          ? type.label
                          : type.data,
                      end: r[c['key']] is num,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A small chart: lines, an area or bars on the site's tokens, the axes'
/// ends as numbers, and the marked line when there is one.
class _Chart extends StatelessWidget {
  const _Chart({required this.props});
  final Map<String, Object?> props;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final series = [
      for (final s in (props['series'] as List?) ?? const [])
        if (s is Map)
          (
            name: '${s['name'] ?? ''}',
            points: [
              for (final pt in (s['points'] as List?) ?? const [])
                if (pt is List &&
                    pt.length >= 2 &&
                    pt[0] is num &&
                    pt[1] is num)
                  Offset((pt[0] as num).toDouble(), (pt[1] as num).toDouble()),
            ],
          ),
    ].where((s) => s.points.isNotEmpty).toList();
    if (series.isEmpty) return const SizedBox.shrink();
    final palette = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      scheme.onSurfaceVariant,
    ];
    final all = [for (final s in series) ...s.points];
    var x0 = all.map((p) => p.dx).reduce(math.min),
        x1 = all.map((p) => p.dx).reduce(math.max);
    var y0 = all.map((p) => p.dy).reduce(math.min),
        y1 = all.map((p) => p.dy).reduce(math.max);
    final kind = '${props['kind'] ?? 'line'}';
    if (kind != 'line' && y0 > 0) y0 = 0;
    if (x1 == x0) x1 = x0 + 1;
    if (y1 == y0) y1 = y0 + 1;
    final marker = props['marker'] is num
        ? (props['marker'] as num).toDouble()
        : null;
    final tick = type.dataCompact.copyWith(
      fontSize: 10,
      color: scheme.onSurfaceVariant,
    );
    return Semantics(
      label: 'Chart of ${props['y']} by ${props['x']}',
      child: DecoratedBox(
        decoration: elementSurface(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${props['y'] ?? ''}'.replaceAll('_', ' '),
                style: type.metadata,
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 32,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_value(y1), style: tick),
                          Text(_value(y0), style: tick),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: CustomPaint(
                        painter: _ChartPainter(
                          series: [for (final s in series) s.points],
                          colors: palette,
                          kind: kind,
                          x0: x0,
                          x1: x1,
                          y0: y0,
                          y1: y1,
                          marker: marker,
                          axis: scheme.outlineVariant,
                          ink: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 38, top: 2),
                child: Row(
                  children: [
                    Text(_value(x0), style: tick),
                    Expanded(
                      child: Text(
                        '${props['x'] ?? ''}'.replaceAll('_', ' '),
                        style: type.metadata,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Text(_value(x1), style: tick),
                  ],
                ),
              ),
              if (series.length > 1) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  children: [
                    for (final (i, s) in series.indexed)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 12,
                            height: 3,
                            child: ColoredBox(
                              color: palette[i % palette.length],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(s.name, style: type.caption),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.series,
    required this.colors,
    required this.kind,
    required this.x0,
    required this.x1,
    required this.y0,
    required this.y1,
    required this.marker,
    required this.axis,
    required this.ink,
  });
  final List<List<Offset>> series;
  final List<Color> colors;
  final String kind;
  final double x0, x1, y0, y1;
  final double? marker;
  final Color axis, ink;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(Offset p) => Offset(
      (p.dx - x0) / (x1 - x0) * size.width,
      size.height - (p.dy - y0) / (y1 - y0) * size.height,
    );
    final rule = Paint()
      ..color = axis
      ..strokeWidth = 1;
    canvas
      ..drawLine(Offset(0, size.height), Offset(size.width, size.height), rule)
      ..drawLine(Offset.zero, Offset(0, size.height), rule);
    for (final (i, points) in series.indexed) {
      final color = colors[i % colors.length];
      final sorted = [...points]..sort((a, b) => a.dx.compareTo(b.dx));
      if (kind == 'bars') {
        final w = math.max(
          2.0,
          size.width / (sorted.length * series.length + 1) * .8,
        );
        final bar = Paint()..color = color;
        for (final p in sorted) {
          final top = at(p);
          canvas.drawRect(
            Rect.fromLTRB(
              top.dx - w / 2 + i * w,
              top.dy,
              top.dx + w / 2 + i * w,
              size.height,
            ),
            bar,
          );
        }
        continue;
      }
      final path = Path()..moveTo(at(sorted.first).dx, at(sorted.first).dy);
      for (final p in sorted.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      if (kind == 'area') {
        final fill = Path.from(path)
          ..lineTo(at(sorted.last).dx, size.height)
          ..lineTo(at(sorted.first).dx, size.height)
          ..close();
        canvas.drawPath(fill, Paint()..color = color.withValues(alpha: .16));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    final m = marker;
    if (m != null && m >= x0 && m <= x1) {
      final x = (m - x0) / (x1 - x0) * size.width;
      final dash = Paint()
        ..color = ink
        ..strokeWidth = 1;
      for (var y = 0.0; y < size.height; y += 6) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(size.height, y + 3)),
          dash,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.series != series || old.kind != kind;
}

/// Two sides' values next to each other, the picked side marked.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.props});
  final Map<String, Object?> props;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    Widget side(String key) {
      final s = props[key] is Map ? props[key] as Map : const {};
      final picked = props['pick'] == key;
      return Expanded(
        child: DecoratedBox(
          decoration: elementSurface(
            context,
            color: picked ? scheme.primaryContainer : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s['title'] ?? ''}',
                  style: weighted(type.label, FontWeight.w600),
                ),
                const SizedBox(height: 4),
                for (final i in (s['items'] as List?) ?? const [])
                  if (i is Map)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${i['label'] ?? ''}'.replaceAll('_', ' '),
                              style: type.caption,
                            ),
                            const TextSpan(text: '  '),
                            TextSpan(
                              text: _value(i['value']),
                              style: type.dataStrong,
                            ),
                            if (i['unit'] != null)
                              TextSpan(
                                text: ' ${i['unit']}',
                                style: type.metadata,
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [side('left'), const SizedBox(width: 8), side('right')],
          ),
        ),
        if (props['reason'] is String) ...[
          const SizedBox(height: 6),
          Text(props['reason'] as String, style: type.caption),
        ],
      ],
    );
  }
}

/// A ticket's legs, each with its line and how the sims count it.
/// A ticket the Desk read from a photo or text (owner 2026-10-01: "implement
/// now"): each leg in the ticket's own words with its count in 100 sims, the
/// legs the worlds do not carry named with the reason, and Track, which saves
/// every leg Saved picks can keep, on this device, from a ticket. Nothing is
/// saved until the reader taps it.
class _Ticket extends StatefulWidget {
  const _Ticket({super.key, required this.props, required this.readings});
  final Map<String, Object?> props;
  final GameReadingRepository? readings;

  @override
  State<_Ticket> createState() => _TicketState();
}

class _TicketState extends State<_Ticket> {
  bool working = false;
  final notes = <String>[];
  int? saved;

  List<Map<Object?, Object?>> get legs => [
    for (final l in (widget.props['legs'] as List?) ?? const [])
      if (l is Map) l,
  ];

  static String words(Map<Object?, Object?> l) => switch (l['text']) {
    final String t when t.isNotEmpty => t,
    _ => [
      ?l['player'] as String?,
      '${l['words'] ?? l['market'] ?? ''}'.replaceAll('_', ' '),
      '${l['side'] ?? ''}${l['line'] == null ? '' : ' ${_value(l['line'])}'}',
    ].where((w) => w.trim().isNotEmpty).join(' · '),
  };

  static int? per100(Object? count, Object? support) =>
      count is num && support is num && support > 0
      ? (100 * count / support).round()
      : null;

  Future<void> track() async {
    final readings = widget.readings;
    if (readings == null) return;
    setState(() {
      working = true;
      notes.clear();
    });
    // Saved picks come with the Season Pass: asked once for the whole ticket.
    if (!await seasonPassAllows(
      context,
      reason: 'Saved picks come with the Season Pass.',
    )) {
      if (mounted) setState(() => working = false);
      return;
    }
    var count = 0;
    for (final leg in legs) {
      if (!mounted) return;
      String? why;
      final line = ticketLegAsLine(leg, why: (w) => why = w);
      if (line == null) {
        notes.add('${words(leg)}: ${why ?? 'not kept in Saved picks'}.');
        continue;
      }
      if (isTracked(context, line)) {
        count++;
        continue;
      }
      final reason = await acceptTrackedLine(
        context,
        line,
        readings,
        source: PickSource.ticket,
        passChecked: true,
      );
      if (reason == null) {
        count++;
      } else {
        notes.add(
          '${words(leg)}: ${reason == 'That line is no longer on the game’s reading.' ? 'the game’s reading doesn’t settle this market yet' : reason}',
        );
      }
    }
    if (mounted) {
      setState(() {
        working = false;
        saved = count;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final legs = this.legs;
    if (legs.isEmpty) return const SizedBox.shrink();
    final refused = [
      for (final r in (widget.props['refused'] as List?) ?? const [])
        if (r is Map) r,
    ];
    final joint = widget.props['joint'] is Map
        ? per100(
            (widget.props['joint'] as Map)['count'],
            (widget.props['joint'] as Map)['support'],
          )
        : null;
    return DecoratedBox(
      decoration: elementSurface(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ticket · ${legs.length} ${legs.length == 1 ? 'leg' : 'legs'} tracked',
              style: type.kicker,
            ),
            for (final l in legs)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(words(l), style: type.label)),
                    if (per100(l['count'], l['support']) case final n?)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text('$n in 100', style: type.metadata),
                      ),
                  ],
                ),
              ),
            if (joint != null && legs.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'All ${legs.length} together, on the same sims',
                        style: type.body,
                      ),
                    ),
                    Text('$joint in 100', style: type.label),
                  ],
                ),
              ),
            for (final r in refused)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Not tracked: ${switch (r['leg']) {
                    final Map leg => words(leg),
                    final other => '$other',
                  }}${r['detail'] is String ? ' — ${r['detail']}' : ''}',
                  style: type.caption.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.tonalIcon(
                  key: const ValueKey('ticket-track'),
                  onPressed: working || widget.readings == null ? null : track,
                  icon: const Icon(Icons.playlist_add_check),
                  label: Text(
                    saved == null
                        ? 'Track in Saved picks'
                        : 'Tracked · $saved of ${legs.length} in Saved picks',
                  ),
                ),
              ),
            ),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(n, style: type.caption),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A tracked line with its Accept: into Saved picks on this device.
class _Tracker extends StatefulWidget {
  const _Tracker({super.key, required this.props, required this.readings});
  final Map<String, Object?> props;
  final GameReadingRepository? readings;

  @override
  State<_Tracker> createState() => _TrackerState();
}

class _TrackerState extends State<_Tracker> {
  bool dismissed = false, working = false;
  String? note;

  @override
  Widget build(BuildContext context) {
    final p = widget.props;
    final accepted = isTracked(context, p);
    final blocked =
        trackBlocked(p) ??
        (widget.readings == null
            ? 'Saved picks aren’t open on this page.'
            : null);
    if (dismissed && !accepted) {
      return Text('Not tracked.', style: context.qlType.caption);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Settled and live on this device, by the Saved picks' own path.
        TrackedLineBuilder(
          props: p,
          accepted: accepted,
          readings: widget.readings,
          builder: (context, line) => LineTrackerCard(
            line: line,
            accepted: accepted,
            onAccept: blocked != null || working
                ? null
                : () async {
                    setState(() => working = true);
                    final reason = await acceptTrackedLine(
                      context,
                      p,
                      widget.readings!,
                    );
                    if (mounted) {
                      setState(() {
                        working = false;
                        note = reason;
                      });
                    }
                  },
            onDismiss: () => setState(() => dismissed = true),
          ),
        ),
        if (!accepted && (note ?? blocked) != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text((note ?? blocked)!, style: context.qlType.caption),
            ),
          ),
      ],
    );
  }
}

/// A proposed task with its Accept: set up on the reader's account.
class _Task extends StatefulWidget {
  const _Task({super.key, required this.props, required this.create});
  final Map<String, Object?> props;
  final Future<TaskOutcome> Function(Map<String, Object?> props)? create;

  @override
  State<_Task> createState() => _TaskState();
}

class _TaskState extends State<_Task> {
  late TaskProposalState state = widget.props['status'] == 'created'
      ? TaskProposalState.accepted
      : TaskProposalState.proposed;
  bool dismissed = false;
  String? message;

  Future<void> accept() async {
    final create = widget.create;
    if (create == null) return;
    setState(() => state = TaskProposalState.working);
    final outcome = await create(widget.props);
    if (!mounted) return;
    final account = QuantlayAccountScope.maybeOf(context);
    switch (outcome) {
      case TaskMade():
        setState(() => state = TaskProposalState.accepted);
      case TaskNeedsSignIn():
        setState(() {
          state = TaskProposalState.failed;
          message = 'Tasks belong to an account: sign in, then accept again.';
        });
        if (account?.provider case final RedirectAccountProvider provider) {
          await provider.signInWithRedirect();
        } else if (account != null) {
          await showSeasonPass(
            context,
            account,
            reason: 'Sign in to set up Desk tasks.',
          );
        }
      case TaskNeedsPass():
        setState(() {
          state = TaskProposalState.failed;
          message = 'Desk tasks come with the Season Pass.';
        });
        if (account != null) {
          await showSeasonPass(
            context,
            account,
            reason: 'Desk tasks come with the Season Pass.',
          );
        }
      case TaskRefused(:final message):
        setState(() {
          state = TaskProposalState.failed;
          this.message = message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.props;
    if (dismissed) return Text('Not set up.', style: context.qlType.caption);
    final scope = p['scope'] is Map ? p['scope'] as Map : const {};
    List<String> words(Object? v) => [
      for (final w in (v as List?) ?? const [])
        if (w is String && w.isNotEmpty) w,
    ];
    return TaskProposalCard(
      title: '${p['title'] ?? p['instruction'] ?? 'A task'}',
      instruction: '${p['instruction'] ?? ''}',
      when: '${p['when'] ?? 'later'}',
      scope: [
        ...words(scope['teams']),
        for (final g in words(scope['games']))
          if (g.split('_') case [_, _, final away, final home])
            '$away at $home'
          else
            g,
        ...words(scope['people']),
      ],
      state: state,
      message: message,
      onAccept: widget.create == null ? null : accept,
      onDismiss: () => setState(() => dismissed = true),
    );
  }
}
