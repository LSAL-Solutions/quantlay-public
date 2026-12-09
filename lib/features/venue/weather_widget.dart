import 'package:flutter/material.dart';

import '../../theme.dart';
import 'venue.dart';

/// The condition codes the weather template defines.
enum WeatherCondition {
  clear,
  partlyCloudy,
  cloudy,
  fog,
  drizzle,
  rain,
  heavyRain,
  thunderstorm,
  snow,
  heavySnow,
  sleet,
  hail,
  windy;

  IconData get icon => switch (this) {
    clear => Icons.wb_sunny_outlined,
    partlyCloudy => Icons.cloud_queue,
    cloudy => Icons.cloud_outlined,
    fog => Icons.foggy,
    drizzle => Icons.grain,
    rain => Icons.water_drop_outlined,
    heavyRain => Icons.umbrella_outlined,
    thunderstorm => Icons.thunderstorm_outlined,
    snow => Icons.ac_unit,
    heavySnow => Icons.snowing,
    sleet => Icons.severe_cold,
    hail => Icons.grain_outlined,
    windy => Icons.air,
  };

  /// The icon after dark, as the scene's stage chips draw the sky then (a
  /// moon for any night that is not rain, snow, fog or wind; owner
  /// 2026-10-15: "the game is at 8:15 it cannot be sunny … it should get it
  /// from the scene icon"). By day it is [icon].
  IconData iconAt({bool night = false}) => switch (this) {
    clear || partlyCloudy || cloudy when night => Icons.dark_mode_outlined,
    _ => icon,
  };

  /// Whether [iconAt] is the moon, which keeps the surrounding ink.
  bool moonAt({bool night = false}) =>
      night && (this == clear || this == partlyCloudy || this == cloudy);

  /// The condition a weather reading names by its code ("partly-cloudy");
  /// none for a code the template does not define.
  static WeatherCondition? fromCode(Object? code) => switch (code) {
    'clear' => clear,
    'partly-cloudy' => partlyCloudy,
    'cloudy' || 'overcast' => cloudy,
    'fog' => fog,
    'drizzle' => drizzle,
    'rain' => rain,
    'heavy-rain' => heavyRain,
    'thunderstorm' => thunderstorm,
    'snow' => snow,
    'sleet' => sleet,
    'hail' => hail,
    'windy' => windy,
    _ => null,
  };

  /// The condition's own colour for its icon (owner 2026-10-13: "sun -
  /// yellowish/orange, rain - light blue"), a deeper shade on a light ground
  /// and a lighter one on a dark ground so the mark holds 3:1; none for the
  /// grey conditions, which keep the surrounding ink.
  Color? tint(Brightness ground) {
    final light = ground == Brightness.light;
    return switch (this) {
      clear => light ? const Color(0xffc77d12) : const Color(0xfff2b33d),
      partlyCloudy => light ? const Color(0xffa8783a) : const Color(0xffe0b36a),
      cloudy || fog => null,
      drizzle || rain =>
        light ? const Color(0xff3a7fc0) : const Color(0xff8cc4f0),
      heavyRain => light ? const Color(0xff2a64a6) : const Color(0xff6faee8),
      thunderstorm => light ? const Color(0xff6f52b8) : const Color(0xffb49cf0),
      snow || heavySnow || sleet || hail =>
        light ? const Color(0xff3c8ea3) : const Color(0xffa8dceb),
      windy => light ? const Color(0xff4f7f7c) : QuantlayColors.paleMineral,
    };
  }

  /// The kickoff's sky in a word for the header band (owner boards
  /// 2026-10-15: "48° SUNNY"): a clear sky is sunny by day and clear after
  /// dark.
  String bandWord({bool night = false}) => switch (this) {
    clear => night ? 'CLEAR' : 'SUNNY',
    partlyCloudy => 'PARTLY CLOUDY',
    cloudy => 'CLOUDY',
    fog => 'FOG',
    drizzle => 'DRIZZLE',
    rain => 'RAIN',
    heavyRain => 'HEAVY RAIN',
    thunderstorm => 'STORMS',
    snow => 'SNOW',
    heavySnow => 'HEAVY SNOW',
    sleet => 'SLEET',
    hail => 'HAIL',
    windy => 'WINDY',
  };

  String get label => switch (this) {
    clear => 'Clear',
    partlyCloudy => 'Partly cloudy',
    cloudy => 'Cloudy',
    fog => 'Fog',
    drizzle => 'Drizzle',
    rain => 'Rain',
    heavyRain => 'Heavy rain',
    thunderstorm => 'Thunderstorm',
    snow => 'Snow',
    heavySnow => 'Heavy snow',
    sleet => 'Sleet',
    hail => 'Hail',
    windy => 'Windy',
  };
}

enum WeatherUnits {
  celsius,
  fahrenheit;

  String get suffix => this == celsius ? '°C' : '°F';
}

/// The current conditions region.
@immutable
class CurrentWeather {
  const CurrentWeather({
    required this.temperature,
    required this.tempMin,
    required this.tempMax,
    required this.conditionCode,
    this.windSpeed,
    this.precipitationLevel,
    this.visibility,
  });
  final double temperature, tempMin, tempMax;
  final WeatherCondition conditionCode;

  /// Optional metrics the template allows.
  final double? windSpeed, precipitationLevel, visibility;
}

/// One card in the multi-day forecast region.
@immutable
class ForecastDay {
  const ForecastDay({
    required this.label,
    required this.tempMin,
    required this.tempMax,
    required this.conditionCode,
  });
  final String label;
  final double tempMin, tempMax;
  final WeatherCondition conditionCode;
}

/// A complete reading, matching the template's props.
@immutable
class WeatherReading {
  const WeatherReading({
    required this.id,
    required this.location,
    required this.units,
    required this.current,
    required this.forecast,
    required this.time,
    required this.updatedAt,
  });
  final String id, location;
  final WeatherUnits units;
  final CurrentWeather current;

  /// One to seven days.
  final List<ForecastDay> forecast;

  /// Time of day on a 0..1 scale, which the template uses for scene
  /// rendering. This implementation reads it for the day or night mark only.
  final double time;
  final DateTime updatedAt;
}

/// The weather widget template: a header with the location and the current
/// temperature, the current conditions, a multi-day forecast strip, and the
/// reading's own metadata.
///
/// Pass [reading] to fill it. With no reading it keeps every region and says
/// no forecast is connected, because a kickoff forecast is not something this
/// product can invent. The venue's exposure is shown either way, since a
/// fixed roof decides whether a forecast bears on play at all.
class QuantlayWeather extends StatelessWidget {
  const QuantlayWeather({
    super.key,
    required this.venue,
    this.reading,
    this.kickoff,
  });
  final Venue? venue;
  final WeatherReading? reading;

  /// The kickoff label the forecast would be read for.
  final String? kickoff;

  String _degrees(double value, WeatherUnits units) =>
      '${value.round()}${units.suffix}';

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final scheme = context.qlScheme;
    final r = reading;
    return Semantics(
      container: true,
      label: 'Weather at ${venue?.stadium ?? 'the venue'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header: location, then the current reading.
          Text('Weather', style: text.labelSmall),
          const SizedBox(height: 6),
          Text(
            venue?.stadium ?? 'Venue not known',
            style: text.titleSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              if (venue != null) venue!.city,
              if (venue != null) venue!.exposure,
            ].join(' · '),
            style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          if (r == null)
            Text(
              venue?.roof == VenueRoof.fixed
                  ? 'No forecast connected. Under a fixed roof it would be '
                        'context, not a playing condition.'
                  : 'No forecast connected for this kickoff.',
              style: text.bodySmall,
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  r.current.conditionCode.icon,
                  size: 32,
                  color: scheme.onSurface,
                ),
                const SizedBox(width: 12),
                Text(
                  _degrees(r.current.temperature, r.units),
                  style: QuantlayTypography.number(text.headlineSmall!),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${r.current.conditionCode.label}\n'
                    '${_degrees(r.current.tempMax, r.units)} / '
                    '${_degrees(r.current.tempMin, r.units)}',
                    style: text.bodySmall!.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (r.current.windSpeed != null ||
                r.current.precipitationLevel != null ||
                r.current.visibility != null) ...[
              const SizedBox(height: 8),
              Text(
                [
                  if (r.current.windSpeed case final double wind)
                    'Wind ${wind.round()}',
                  if (r.current.precipitationLevel case final double rain)
                    'Precipitation ${(rain * 100).round()}%',
                  if (r.current.visibility case final double far)
                    'Visibility ${far.round()}',
                ].join(' · '),
                style: text.labelSmall,
              ),
            ],
            if (r.forecast.isNotEmpty) ...[
              const SizedBox(height: 12),
              Semantics(
                explicitChildNodes: true,
                label: 'Forecast, ${r.forecast.length} days',
                child: Row(
                  children: [
                    for (final day in r.forecast.take(7))
                      Expanded(
                        child: Semantics(
                          label:
                              '${day.label}, high '
                              '${_degrees(day.tempMax, r.units)}, low '
                              '${_degrees(day.tempMin, r.units)}, '
                              '${day.conditionCode.label}',
                          child: ExcludeSemantics(
                            child: Column(
                              children: [
                                Text(day.label, style: text.labelSmall),
                                const SizedBox(height: 4),
                                Icon(
                                  day.conditionCode.icon,
                                  size: 18,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${day.tempMax.round()}°',
                                  style: QuantlayTypography.number(
                                    text.bodySmall!,
                                  ),
                                ),
                                Text(
                                  '${day.tempMin.round()}°',
                                  style: QuantlayTypography.number(
                                    text.bodySmall!.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          // Metadata: what this reading is and when it was taken.
          Text(
            r == null
                ? [
                    if (kickoff != null) 'Kickoff $kickoff',
                    'no source',
                  ].join(' · ')
                : 'Updated ${r.updatedAt.toIso8601String().substring(0, 16)}'
                      ' UTC · ${r.units == WeatherUnits.celsius ? 'Celsius' : 'Fahrenheit'}',
            style: text.labelSmall,
          ),
        ],
      ),
    );
  }
}
