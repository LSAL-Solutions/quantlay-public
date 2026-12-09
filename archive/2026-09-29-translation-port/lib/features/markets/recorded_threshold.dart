import '../../widgets/control_overlay.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'market_contract.dart';
import 'market_population.dart';

/// Whole-point questions within the retained range, plus half-point lines
/// actually present in this market's saved references or current catalog.
class RecordedThresholdScale {
  RecordedThresholdScale(
    MarketPopulation population,
    MarketDefinition definition, {
    Iterable<MarketOffer> offers = const [],
  }) {
    final measurable = definition.at(0);
    final values = [
      for (var i = 0; i < population.paths.length; i++)
        population.value(measurable, i),
    ].nonNulls.toList();
    if (values.isEmpty) {
      steps = const [];
      return;
    }
    final low = values.reduce(math.min), high = values.reduce(math.max);
    final lines = <double>{for (var n = low; n <= high; n++) n.toDouble()};
    void add(num? line) {
      if (line != null &&
          line >= low &&
          line <= high &&
          line * 2 == (line * 2).round()) {
        lines.add(line.toDouble());
      }
    }

    for (final reference in population.references) {
      if (reference['entity'] == definition.entity &&
          reference['species'] == definition.species &&
          (reference['period'] ?? MarketPeriod.fullGame.name) ==
              definition.period.name) {
        add(reference['line'] as num?);
      }
    }
    if (definition.species == 'TOTAL' &&
        definition.period == MarketPeriod.fullGame) {
      add(population.bundle.sourceLine);
    }
    for (final offer in offers) {
      final d = offer.definition;
      if (d.gameId == definition.gameId &&
          d.entity == definition.entity &&
          d.species == definition.species &&
          d.period == definition.period) {
        add(d.line);
      }
    }
    steps = lines.toList()..sort();
  }
  late final List<double> steps;
  bool contains(double? value) =>
      value != null && value.isFinite && steps.contains(value);
  int nearest(double value) {
    var index = 0;
    for (var i = 1; i < steps.length; i++) {
      if ((steps[i] - value).abs() < (steps[index] - value).abs()) index = i;
    }
    return index;
  }

  String? error(double? value) => contains(value)
      ? null
      : steps.isEmpty
      ? 'No recorded outcomes for this market.'
      : 'Choose ${marketNumber(steps.first)}–${marketNumber(steps.last)} in whole points, or a saved market line.';
}

class RecordedThresholdControl extends StatelessWidget {
  const RecordedThresholdControl({
    super.key,
    required this.scale,
    required this.value,
    required this.onChanged,
  });
  final RecordedThresholdScale scale;
  final double? value;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) {
    final values = scale.steps;
    if (values.isEmpty) return const SizedBox.shrink();
    final index = scale.nearest(value ?? values.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ControlOverlay(
          child: Slider(
            key: const ValueKey('recorded-threshold-slider'),
            min: 0,
            max: math.max(1, values.length - 1).toDouble(),
            divisions: math.max(1, values.length - 1),
            value: index.toDouble(),
            label: marketNumber(values[index]),
            semanticFormatterCallback: (index) =>
                marketNumber(values[index.round()]),
            onChanged: values.length < 2
                ? null
                : (index) => onChanged(values[index.round()]),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(marketNumber(values.first), style: context.qlType.caption),
            Flexible(
              child: Text(
                'Recorded range',
                textAlign: TextAlign.center,
                style: context.qlType.caption,
              ),
            ),
            Text(marketNumber(values.last), style: context.qlType.caption),
          ],
        ),
      ],
    );
  }
}

/// Keep typed input focused while external slider changes update its value.
class RecordedThresholdInput extends StatefulWidget {
  const RecordedThresholdInput({
    super.key,
    required this.scale,
    required this.value,
    required this.onChanged,
  });
  final RecordedThresholdScale scale;
  final double? value;
  final ValueChanged<String> onChanged;
  @override
  State<RecordedThresholdInput> createState() => _RecordedThresholdInputState();
}

class _RecordedThresholdInputState extends State<RecordedThresholdInput> {
  late final input = TextEditingController(
    text: marketNumber(widget.value ?? 0),
  );
  @override
  void didUpdateWidget(covariant RecordedThresholdInput old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value &&
        double.tryParse(input.text) != widget.value) {
      final text = marketNumber(widget.value ?? 0);
      input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: input,
    decoration: const InputDecoration(
      labelText: 'Exact custom threshold',
      helperText: 'No sportsbook price',
    ),
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (v) => widget.scale.error(double.tryParse(v ?? '')),
    onChanged: widget.onChanged,
  );
}
