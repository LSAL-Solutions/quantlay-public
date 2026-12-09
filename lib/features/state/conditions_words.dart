/// The conditions line (the board "Conditions over the game — Say whether it
/// holds, not how long we looked"). One sentence, always answering one
/// question: does this hold? It names the moment, never the window, and
/// never grades the weather: no good, bad, ideal or tough.
abstract final class ConditionsWords {
  /// Where the game is played, the line's first words.
  static const openAir = 'Open air';
  static const roofClosed = 'Roof closed';

  /// A retractable roof with no sourced status: the weather is outside's.
  static const roofUnconfirmed = 'Roof unconfirmed · Outside';

  /// Enclosed: "Roof closed · nothing to change". Indoors, weather is not a
  /// variable.
  static const nothingToChange = 'nothing to change';

  /// Where an enclosed game is played, the closed roof's scene's one large
  /// word in place of a temperature.
  static const indoors = 'Indoors';

  /// No reading to answer with.
  static const roofStatusUnconfirmed = 'Roof status unconfirmed';
  static const checking = 'Checking kickoff weather';
  static const unavailable = 'Weather unavailable';

  /// Steady: one word, no time named. "clear throughout".
  static String throughout(String sky) => '$sky throughout';

  /// A wind that holds strong rides on the steady word, "drizzle and 24 mph
  /// wind throughout", or holds on its own beside a change.
  static String wind(int mph) => '$mph mph wind';
  static String andWind(String sky, int mph) => '$sky and ${wind(mph)}';

  /// One change: "clear at kickoff, rain from the second half". The part
  /// after the comma is the transition.
  static String atKickoff(String sky) => '$sky at kickoff';
  static const changeJoin = ', ';
  static String from(String sky, String moment) => '$sky from $moment';

  /// A spell that comes and goes: "rain from the second quarter until the
  /// second half".
  static String until(String sky, String from, String until) =>
      '$sky from $from until $until';

  /// A spell inside one moment: "rain in the second quarter".
  static String within(String sky, String moment) => '$sky in $moment';

  /// More than one change: "drizzle on and off from the first quarter", or,
  /// when it was already falling at kickoff, "on and off from the first
  /// quarter".
  static String onAndOff(String? sky, String moment) =>
      '${sky == null ? '' : '$sky '}on and off from $moment';

  /// Drifting: the two ends, never a midpoint. "70°F at kickoff, 58°F by the
  /// final", "wind 8 to 19 mph".
  static String temperatureEnds(String kickoff, String last) =>
      '$kickoff at kickoff, $last by the final';
  static String windEnds(int kickoff, int last) => 'wind $kickoff to $last mph';

  /// Window short, the only state where the window appears: it does not
  /// cover the game, so the line says what is unknown. "forecast covers the
  /// first 2 hours".
  static String covers(Duration covered) {
    final minutes = covered.inMinutes;
    if (minutes < 5) return 'forecast covers kickoff only';
    final hours = minutes ~/ 60;
    return 'forecast covers the first ${switch (hours) {
      0 => '${minutes - minutes % 5} minutes',
      1 => 'hour',
      _ => '$hours hours',
    }}';
  }

  /// The moments of a game, as a reader names them.
  static const firstQuarter = 'the first quarter';
  static const secondQuarter = 'the second quarter';
  static const secondHalf = 'the second half';
  static const thirdQuarter = 'the third quarter';
  static const fourthQuarter = 'the fourth quarter';

  /// The sky, in the line's lower case: "clear", "heavy rain".
  static String sky(String code) => switch (code) {
    'clear' => 'clear',
    'partly-cloudy' => 'partly cloudy',
    'cloudy' => 'cloudy',
    'overcast' => 'overcast',
    'fog' => 'fog',
    'drizzle' => 'drizzle',
    'rain' => 'rain',
    'heavy-rain' => 'heavy rain',
    'thunderstorm' => 'thunderstorms',
    'snow' => 'snow',
    'sleet' => 'sleet',
    'hail' => 'hail',
    'windy' => 'windy',
    _ => code,
  };

  /// A sky that holds while its words change: cloud coming and going stays
  /// "dry", drizzle turning to rain stays "rain".
  static const dry = 'dry';
  static const rain = 'rain';
  static const snow = 'snow';
}
