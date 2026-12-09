String playerMeasure(String species) => switch (species) {
  'RECEPTIONS' => 'Catches',
  'RECEIVING_YARDS' => 'Receiving yards',
  'RUSH_YARDS' => 'Rushing yards',
  'PASS_YARDS' => 'Passing yards',
  'ANYTIME_TD' => 'A touchdown',
  _ => species.replaceAll('_', ' ').toLowerCase(),
};
String routeName(String family) => switch (family) {
  'OUT_FLAT' => 'Out to the flat',
  'HITCH_CURL' => 'Hitch and curl',
  'IN_DIG' => 'In and dig',
  'GO' => 'Go routes',
  'SCREEN' => 'Screens',
  'CROSS_DRAG' => 'Cross and drag',
  'SLANT' => 'Slants',
  'POST_CORNER' => 'Post and corner',
  'OTHER' => 'Other routes',
  _ => family.replaceAll('_', ' ').toLowerCase(),
};
String shellName(String shell) => switch (shell) {
  '2_MAN' => '2-Man',
  'COMBO' => 'Mixed',
  _ => shell.replaceFirst('COVER_', 'Cover '),
};
