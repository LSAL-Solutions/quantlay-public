import 'dart:math' as math;

import '../features/matchup_signature/matchup_signature.dart';

/// Isolated development contract; none of these coordinates or attributions
/// are eligible for a production forecast or saved-answer context.
MatchupSignature illustrativeMatchupSignature() {
  const labels = [
    'Touchdown',
    'Field goal',
    'Missed field goal',
    'Punt',
    'Turnover',
    'Turnover on downs',
    'Opponent touchdown',
    'Safety',
    'End of half',
  ];
  const base = [.20, .15, .03, .40, .10, .05, .02, .005, .045];
  double radius(double value, double ref) {
    final x = math.exp(2 * math.log(value / ref) / .9);
    return 4 + 2.6 * (x - 1) / (x + 1);
  }

  Map<String, Object> direction(
    String id,
    List<double> values,
    List<int> axes,
  ) {
    final home = id == 'home';
    return {
      'id': id,
      'offense': {
        'code': home ? 'KC' : 'DEN',
        'name': home ? 'Kansas City' : 'Denver',
      },
      'defense': {
        'code': home ? 'DEN' : 'KC',
        'name': home ? 'Denver' : 'Kansas City',
      },
      'conditionedId': 'study:$id:conditioned',
      'frameId': 'study-nine-v1',
      'values': values,
      'radii': [for (var i = 0; i < 9; i++) radius(values[i], base[i])],
      'interpretation': 'illustrative comparison',
      'defenseBody': [4.0, 3.4, 4.7, 3.0, 4.5, 4.1, 3.8, 4.6, 3.2],
      'attributions': [
        for (final axis in axes)
          {
            'axis': axis,
            'headline':
                '${values[axis] > base[axis] ? 'More' : 'Fewer'} ${labels[axis].toLowerCase()} endings.',
            'explanation':
                'In this fictional comparison, the selected defensive interaction changes the ${labels[axis].toLowerCase()} input weight. All other displayed regions remain in the saved conditioned shape.',
            'method': 'Illustrative controlled-comparison fixture only. No real defensive attribution is claimed.',
            'records': ['study:$id:interaction:$axis'],
          },
      ],
    };
  }

  return MatchupSignature.fromJson(
    {
      'gameId': 'ILLUSTRATIVE_KC_DEN',
      'forecastDigest': 'illustrative-only',
      'worldRef': 'study-world',
      'populationRef': 'study-population',
      'generation': 'study-v1',
      'issueAt': 'Illustrative study',
      'inputCutoff': null,
      'inputCutoffNote': 'No observations or real forecast used.',
      'representation': 'nine-coordinate illustrative input signature',
      'law': 'Fictional mechanism fixture; identical display ruler and axis correspondence.',
      'claimLimit': 'All geometry, mechanisms and trajectories in this study are illustrative.',
      'axes': [
        for (final label in labels) {'label': label},
      ],
      'frame': {
        'id': 'study-nine-v1',
        'r0': 4,
        'span': 2.6,
        'k': .9,
        'projection': 'Bounded log-ratio ruler, fixed across both bodies',
        'transform': 'Identity; identical frame, topology and ordering',
      },
      'reference': {
        'id': 'study-reference',
        'meaning': 'Illustrative matched reference',
        'frameId': 'study-nine-v1',
        'values': base,
      },
      'directions': [
        direction(
          'home',
          [.18, .19, .03, .36, .12, .045, .02, .005, .05],
          [1, 3, 0],
        ),
        direction(
          'away',
          [.23, .13, .03, .37, .12, .05, .02, .005, .045],
          [0, 3, 4],
        ),
      ],
      'sources': [
        {
          'path': 'lib/dev/matchup_signature_fixture.dart',
          'sha256': 'Development fixture, not an accepted record',
        },
      ],
    },
    snapshotKey: 'illustrative-matchup-study',
    sample: true,
  );
}
