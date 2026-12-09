import 'dart:convert';
import 'dart:io';

import 'package:quantlay/features/forecasts/current_forecasts.dart';
import 'package:quantlay/features/forecasts/current_forecast_binding.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2 || args.length > 3) {
    throw const FormatException(
      'Usage: verify_current_forecasts.dart binding.json web/current_forecasts [--check-source-binding]',
    );
  }
  final binding = Map<String, Object?>.from(
    jsonDecode(await File(args[0]).readAsString()) as Map,
  );
  if (args.length == 3 &&
      jsonEncode(binding) != jsonEncode(currentForecastBinding)) {
    throw const FormatException(
      'The compiled source binding differs from the published directory binding.',
    );
  }
  final repo = CurrentForecastRepository(
    binding: binding,
    read: (path) => File('${args[1]}/$path').readAsBytes(),
  );
  final values = await repo.load();
  stdout.writeln(
    jsonEncode({
      'status': 'PASS',
      'games': values.map((v) => v.gameId).toList(),
      'originalPopulationAccounting': true,
      'sourceBindingChecked': args.length == 3,
    }),
  );
}
