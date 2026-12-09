import 'package:flutter/material.dart';

import 'market_chart_spec.dart';

class MarketChartSurface extends StatelessWidget {
  const MarketChartSurface({super.key, required this.spec});
  final MarketChartSpec spec;
  @override
  Widget build(BuildContext context) => MarketChartFallback(spec: spec);
}
