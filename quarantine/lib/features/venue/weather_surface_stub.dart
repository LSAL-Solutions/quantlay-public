import 'package:flutter/material.dart';

import '../../theme.dart';
import 'kickoff_weather.dart';

class WeatherSurface extends StatelessWidget {
  const WeatherSurface({super.key, required this.reading, this.active = true});
  final KickoffWeather reading;
  final bool active;
  @override
  Widget build(BuildContext context) => WeatherFallback(reading: reading);
}

class WeatherFallback extends StatelessWidget {
  const WeatherFallback({super.key, required this.reading});
  final KickoffWeather reading;
  @override
  Widget build(BuildContext context) {
    final p = reading.payload, c = p['current'];
    final unit = p['units']['temperature'] == 'fahrenheit' ? '°F' : '°C';
    return Container(
      padding: const EdgeInsets.all(18),
      color: context.qlScheme.surfaceContainerHigh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            p['location']['name'] as String,
            style: context.qlText.titleMedium,
          ),
          Text(
            '${(c['temperature'] as num).round()}$unit',
            style: context.qlText.displaySmall,
          ),
          Text(
            '${c['conditionCode']} · H ${c['tempMax']}° / L ${c['tempMin']}°',
            style: context.qlText.bodySmall,
          ),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final day in p['forecast'] as List)
                Text(
                  '${day['label']}\n${day['tempMax']}° / ${day['tempMin']}°',
                  style: context.qlText.labelMedium,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
