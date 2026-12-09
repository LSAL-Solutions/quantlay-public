import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../loading/loading_surface.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_repository.dart';
import '../explorer/explorer_controller.dart';
import 'mechanical_archive_repository.dart';
import 'mechanical_space_data.dart';

export 'mechanical_space_data.dart';

enum MechanicalView { shape, field, bars, numbers }

class MechanicalSpace extends StatefulWidget {
  const MechanicalSpace({
    super.key,
    required this.gameId,
    required this.home,
    this.repository,
    this.controller,
  });

  /// The room the field holds while it loads, and the least it takes once
  /// loaded where a card keeps its place (the phone's attack pager).
  static const footprint = 380.0;
  final String gameId;
  final bool home;
  final ExplorerRepository? repository;
  final ExplorerController? controller;
  @override
  State<MechanicalSpace> createState() => _MechanicalSpaceState();
}

class _MechanicalSpaceState extends State<MechanicalSpace> {
  late Future<MechanicalArchive> source;
  MechanicalArchive? _archive;
  MechanicalSpaceData? _data;
  String? _selection;
  late MechanicalView view;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant MechanicalSpace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.controller != widget.controller ||
        oldWidget.gameId != widget.gameId) {
      load();
    }
  }

  void load() {
    final repo =
        widget.repository ??
        widget.controller?.repository ??
        ExplorerRepository();
    source = readMechanicalArchive(repo, widget.gameId, widget.controller);
    _archive = null;
    _data = null;
    _selection = null;
    view =
        MechanicalView.values
            .where((v) => v.name == repo.mechanicalView.value)
            .firstOrNull ??
        MechanicalView.shape;
  }

  @override
  Widget build(BuildContext context) => widget.controller == null
      ? content(context)
      : ListenableBuilder(
          listenable: widget.controller!,
          builder: (_, _) => content(context),
        );

  Widget content(BuildContext context) => FutureBuilder<MechanicalArchive>(
    future: source,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        // The field's own shape: the kicker, the finding, the count, then
        // the rendering.
        return const LoadingSurface(
          label: 'The saved mechanical field',
          height: MechanicalSpace.footprint,
          layout: SkeletonLayout.prose,
        );
      }
      if (snapshot.hasError || snapshot.data?.gameId != widget.gameId) {
        return const Text(
          'A saved mechanical field is not available for this game.',
        );
      }
      final c = widget.controller;
      final archive = snapshot.data!;
      final world = archive.source['games'][widget.gameId] as Map;
      // A field must name the saved world the card reads: the saved game's
      // own references.
      final foreign = c != null &&
          (c.bundle?.member.worldRef != world['worldRef'] ||
              c.bundle?.member.populationRef != world['populationRef']);
      if (foreign) {
        if (c.loading) {
          return const LoadingSurface(
            label: 'The saved world',
            height: MechanicalSpace.footprint,
            layout: SkeletonLayout.prose,
          );
        }
        return const Text(
          'The field and question do not share a saved world.',
        );
      }
      // A forecast's question selects its own paths, the field's rows among
      // them (the trajectory model's field is keyed by the same ordinals).
      final filtered = c?.hasFilter == true;
      if (filtered && c!.market.population == null) {
        if (c.market.error == null) {
          return LoadingSurface(
            label: 'The matching games',
            height: MechanicalSpace.footprint,
            layout: SkeletonLayout.prose,
            onRetry: c.market.load,
          );
        }
        return const Text('The matching games are unavailable for this field.');
      }
      final selection =
          '${widget.home}|${c?.question.name}|${c?.market.applied?.contentKey}';
      if (_archive != snapshot.data || _selection != selection) {
        _archive = snapshot.data;
        _selection = selection;
        _data = _archive!.select(
          widget.home,
          ordinals: filtered ? c!.selectableSet : null,
        );
      }
      final data = _data!;
      if (data.count == 0) {
        return const Text(
          'No matching games have a saved interior state for this team at this event.',
        );
      }
      final total = c?.fullCount ?? data.world['populationSize'] as int;
      final palette = QuantlayChartTheme.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            data.lawText('kicker') ??
                'Saved world · Model space · Event ${(data.world['event'] as int) + 1}',
            style: context.qlType.kicker,
          ),
          Text(
            data.finding,
            key: const ValueKey('mechanical-finding'),
            style: context.qlType.finding,
          ),
          Text(
            '${grouped(data.count)} of ${grouped(total)} ${filtered ? 'matching ' : ''}games have a saved interior state here.',
            style: context.qlType.caption,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('How it’s shown', style: context.qlType.kicker),
              for (final v in MechanicalView.values)
                ChoiceChip(
                  key: ValueKey('mechanical-view:${v.name}'),
                  label: Text(v.name[0].toUpperCase() + v.name.substring(1)),
                  avatar: Icon(switch (v) {
                    MechanicalView.shape => Icons.pentagon_outlined,
                    MechanicalView.field => Icons.grid_4x4,
                    MechanicalView.bars => Icons.bar_chart,
                    MechanicalView.numbers => Icons.table_rows_outlined,
                  }, size: 16),
                  selected: view == v,
                  onSelected: (_) => setState(() {
                    view = v;
                    (widget.repository ?? widget.controller?.repository)
                        ?.setMechanicalView(v.name);
                  }),
                ),
            ],
          ),
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 300),
            child: Container(
              key: ValueKey('mechanical-rendering:${view.name}'),
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: QuantlayColors.quietOf(context.qlScheme),
                borderRadius: BorderRadius.circular(12),
              ),
              child: view == MechanicalView.numbers
                  ? _Numbers(data: data)
                  : view == MechanicalView.bars
                  ? _Bars(data: data)
                  : LayoutBuilder(
                      builder: (context, box) => Column(
                        spacing: 12,
                        children: [
                          if (view == MechanicalView.field && data.mesh == null)
                            const SizedBox(
                              height: 240,
                              child: Center(
                                child: Text(
                                  'There are too few paired states to draw a supported spatial grid. The exact response remains in Numbers.',
                                ),
                              ),
                            )
                          else
                            Semantics(
                              label:
                                  '${view == MechanicalView.field ? 'Continuous deformed model-space grid' : '${data.coordinates.length}-coordinate response shape'}. ${data.finding} ${data.count} paired states.',
                              child: SizedBox(
                                height: box.maxWidth < 400 ? 240 : 300,
                                width: double.infinity,
                                child: CustomPaint(
                                  key: ValueKey(
                                    'mechanical-${view.name}-canvas',
                                  ),
                                  painter: MechanicalSpacePainter(
                                    data: data,
                                    view: view,
                                    ink: context.qlScheme.onSurface,
                                    reference: context.qlScheme.outline,
                                    rule: palette.rule,
                                    accent: palette.accent,
                                    labelStyle: context.qlType.caption,
                                  ),
                                ),
                              ),
                            ),
                          Text(
                            view == MechanicalView.field
                                ? data.lawText('field') ??
                                      'Model space · Projection U × V'
                                : data.lawText('coordinates') ??
                                      'Eight native response coordinates',
                            style: context.qlType.kicker,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Text(
                '┄┄ ${data.lawText('reference') ?? 'Reference'}',
                style: context.qlType.kicker,
              ),
              Text(
                '━━ ${data.lawText('current') ?? 'Saved world'}',
                style: context.qlType.kicker,
              ),
            ],
          ),
          Text(
            view == MechanicalView.field && data.mesh != null
                ? 'The grid follows the paired response difference. Display gain ${mechanicalNumber(data.gain)}× · middle 80% of the reference on each axis. Numbers keeps the full response.'
                : data.law == null
                ? 'The same paired states and eight coordinates in every view. Response sizes are RMS.'
                : 'The same paired states and ${data.coordinates.length} coordinates in every view. Sizes are RMS.',
            style: context.qlType.caption,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.info_outline, size: 18),
              label: const Text('World mechanics & source'),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (context) => SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        Text(
                          data.lawText('title') ?? 'The world behind the field',
                          style: context.qlType.finding,
                        ),
                        if (data.law != null) ...[
                          // The trajectory model's field names its own law.
                          SelectableText(data.lawText('equation') ?? ''),
                          for (final paragraph
                              in (data.law!['paragraphs'] as List? ?? const []))
                            Text(
                              paragraph as String,
                              style: context.qlType.body,
                            ),
                        ] else ...[
                          Text(
                            'All seven forces act through the full eight-dimensional inertia before projection: restoring, circulation, damping, gyroscopic, memory, native controls and the affine term.',
                            style: context.qlType.body,
                          ),
                          const SelectableText(
                            'M₀ a = −K ξ + N ξ − C v + Ω v + H w + B u + f',
                          ),
                          Text(
                            'The stored acceleration, reference contrast and next states were checked against this law. These are the selected games’ original rows in the same world as the finding. Only positive-clock rows with this team in possession at native event ${(data.world['event'] as int) + 1} are used; boundary and stopped rows have no invented interior response.',
                            style: context.qlType.body,
                          ),
                          Text(
                            'The reference is the world’s frozen mathematical compensator, not the opposing team or a prior forecast.',
                            style: context.qlType.body,
                          ),
                          Text(
                            'The field is a two-dimensional display interpolation of paired responses, with one gain across the whole mesh. It does not measure player positions, football yards or the location of a pass rush.',
                            style: context.qlType.body,
                          ),
                        ],
                        for (final f in data.side['forces'] as List)
                          Text(
                            '${f['name'].toString().replaceAll('_', ' ')} · ${mechanicalNumber(f['rms'] as num)} ${data.law == null ? 'RMS acceleration contribution' : data.lawText('unit') ?? 'RMS'}',
                            style: context.qlType.caption,
                          ),
                        Text(
                          data.lawText('note') ??
                              'Force magnitudes are not attribution percentages and need not add to the net magnitude.',
                          style: context.qlType.caption,
                        ),
                        SelectableText(
                          '${data.world['gameId']}\n${data.world['worldRef']}\n${data.world['populationRef']}\nRelease ${data.release}\nPaired rows ${data.side['rowDigest']}',
                          style: context.qlType.caption,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.data});
  final MechanicalSpaceData data;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = -1; i < data.coordinates.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  i < 0 ? 'Axis' : data.coordinates[i],
                  style: context.qlType.caption,
                ),
              ),
              for (final value
                  in i < 0
                      ? ['Ref', 'Now', 'Δ']
                      : [
                          mechanicalNumber(data.reference[i]),
                          mechanicalNumber(data.current[i]),
                          '${data.delta(i) > 0 ? '+' : ''}${mechanicalNumber(data.delta(i))}',
                        ])
                Expanded(
                  child: SelectableText(
                    value,
                    textAlign: TextAlign.right,
                    style: context.qlType.data,
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

class _Bars extends StatelessWidget {
  const _Bars({required this.data});
  final MechanicalSpaceData data;
  @override
  Widget build(BuildContext context) {
    final order = List.generate(data.coordinates.length, (i) => i)
      ..sort((a, b) => data.delta(b).abs().compareTo(data.delta(a).abs()));
    final maximum = math.max(
      .000001,
      order.map((i) => data.delta(i).abs()).reduce(math.max),
    );
    return Column(
      spacing: 12,
      children: [
        for (final i in order)
          Row(
            children: [
              SizedBox(
                width: data.law == null ? 35 : 64,
                child: Text(
                  data.coordinates[i],
                  style: context.qlType.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 24,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final d = data.delta(i),
                          w = d.abs() / maximum * box.maxWidth / 2;
                      return Stack(
                        children: [
                          Positioned(
                            left: box.maxWidth / 2,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 1,
                              color: context.qlScheme.outline,
                            ),
                          ),
                          Positioned(
                            left: d < 0
                                ? box.maxWidth / 2 - w
                                : box.maxWidth / 2,
                            top: 6,
                            width: w,
                            height: 12,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: i == data.dominant
                                    ? context.qlScheme.primary
                                    : context.qlScheme.outline,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              SizedBox(
                width: 68,
                child: Text(
                  '${data.delta(i) > 0 ? '+' : ''}${mechanicalNumber(data.delta(i))}',
                  textAlign: TextAlign.right,
                  style: context.qlType.data,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The Field view is one connected mesh. No rectangles or population dots.
class MechanicalSpacePainter extends CustomPainter {
  const MechanicalSpacePainter({
    required this.data,
    required this.view,
    required this.ink,
    required this.reference,
    required this.rule,
    required this.accent,
    required this.labelStyle,
  });
  final MechanicalSpaceData data;
  final MechanicalView view;
  final Color ink, reference, rule, accent;
  final TextStyle labelStyle;
  void dashed(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, m.length)), paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (view == MechanicalView.field) {
      if (data.mesh == null) return;
      final rect = Rect.fromLTWH(18, 24, size.width - 36, size.height - 48);
      Offset place(Offset p) => Offset(
        rect.left + (p.dx + .18) / 1.36 * rect.width,
        rect.bottom - (p.dy + .18) / 1.36 * rect.height,
      );
      Path line(Iterable<Offset> points) {
        final p = Path();
        var first = true;
        for (final v in points) {
          final at = place(v);
          if (first) {
            p.moveTo(at.dx, at.dy);
            first = false;
          } else {
            p.lineTo(at.dx, at.dy);
          }
        }
        return p;
      }

      for (var y = 0; y < data.rows; y += 2) {
        dashed(
          canvas,
          line([
            Offset(0, y / (data.rows - 1)),
            Offset(1, y / (data.rows - 1)),
          ]),
          stroke..color = rule.withValues(alpha: .55),
        );
        canvas.drawPath(
          line([
            for (var x = 0; x < data.columns; x++)
              data.points[y * data.columns + x],
          ]),
          stroke..color = reference.withValues(alpha: .8),
        );
      }
      for (var x = 0; x < data.columns; x += 2) {
        dashed(
          canvas,
          line([
            Offset(x / (data.columns - 1), 0),
            Offset(x / (data.columns - 1), 1),
          ]),
          stroke..color = rule.withValues(alpha: .55),
        );
        canvas.drawPath(
          line([
            for (var y = 0; y < data.rows; y++)
              data.points[y * data.columns + x],
          ]),
          stroke..color = reference.withValues(alpha: .8),
        );
      }
      // The central correspondence is a display anchor, not a player or an
      // inferred pressure source. A short tether keeps that meaning visible.
      final at =
          data.points[(data.rows ~/ 2) * data.columns + data.columns ~/ 2];
      canvas.drawLine(
        place(const Offset(.5, .5)),
        place(at),
        stroke
          ..color = accent
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(place(at), 4, Paint()..color = accent);
    } else {
      final center = Offset(size.width / 2, size.height / 2),
          radius = math.min(size.width, size.height) / 2 - 28;
      final k = data.coordinates.length;
      Offset at(int i, double r) =>
          center +
          Offset(
                math.cos(-math.pi / 2 + i * 2 * math.pi / k),
                math.sin(-math.pi / 2 + i * 2 * math.pi / k),
              ) *
              r;
      for (final fraction in [.333, .666, 1.0]) {
        canvas.drawCircle(center, radius * fraction, stroke..color = rule);
      }
      for (var i = 0; i < k; i++) {
        canvas.drawLine(center, at(i, radius), stroke..color = rule);
        final tp = TextPainter(
          text: TextSpan(
            text: data.coordinates[i],
            style: labelStyle.copyWith(color: reference),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          at(i, radius + 16) - Offset(tp.width / 2, tp.height / 2),
        );
        tp.dispose();
      }
      final peak = math.max(
        .000001,
        [...data.reference, ...data.current].reduce(math.max),
      );
      Path shape(List<double> values) {
        final p = Path();
        for (var i = 0; i < k; i++) {
          final v = at(i, values[i] / peak * radius);
          if (i == 0) {
            p.moveTo(v.dx, v.dy);
          } else {
            p.lineTo(v.dx, v.dy);
          }
        }
        return p..close();
      }

      final current = shape(data.current), baseline = shape(data.reference);
      canvas.drawPath(current, Paint()..color = ink.withValues(alpha: .07));
      dashed(
        canvas,
        baseline,
        stroke
          ..color = reference
          ..strokeWidth = 1,
      );
      canvas.drawPath(
        current,
        stroke
          ..color = ink
          ..strokeWidth = 1.6,
      );
      final i = data.dominant, next = (i + 1) % k;
      final wedge = Path()
        ..moveTo(
          at(i, data.reference[i] / peak * radius).dx,
          at(i, data.reference[i] / peak * radius).dy,
        )
        ..lineTo(
          at(i, data.current[i] / peak * radius).dx,
          at(i, data.current[i] / peak * radius).dy,
        )
        ..lineTo(
          at(next, data.current[next] / peak * radius).dx,
          at(next, data.current[next] / peak * radius).dy,
        )
        ..lineTo(
          at(next, data.reference[next] / peak * radius).dx,
          at(next, data.reference[next] / peak * radius).dy,
        )
        ..close();
      canvas.drawPath(wedge, Paint()..color = accent.withValues(alpha: .22));
    }
  }

  @override
  bool shouldRepaint(covariant MechanicalSpacePainter old) =>
      old.data != data ||
      old.view != view ||
      old.ink != ink ||
      old.rule != rule ||
      old.accent != accent;
}
