// site_mechanics_test.dart: lines 147-155 (a block inside the case 'layer mechanics keep site colors and typography: dark=$dark', lines 87-162, the case's only use of archived code; the rest of the case stayed in test/)
      final spec = MarketChartSpec(
        kind: 'mass',
        x: const [0, 1],
        all: const [5, 5],
        matching: const [1, 2],
        palette: palette,
        markers: const [(1, .4)],
      );
      expect(jsonDecode(spec.json())['hollowMarketMarker'], !dark);
