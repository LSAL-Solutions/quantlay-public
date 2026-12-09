/// Whether the field is exposed to the weather.
enum VenueRoof {
  /// Open air: the forecast affects play.
  open,

  /// A fixed roof: the forecast is context, not a playing condition.
  fixed,

  /// A roof that may be open or closed at kickoff.
  retractable,
}

/// A home venue: static published geography, not model output.
///
/// Coordinates are approximate venue centroids, enough to place a marker and
/// draw the trip between two cities. Nothing here is a forecast.
class Venue {
  const Venue({
    required this.stadium,
    required this.city,
    required this.timeZone,
    required this.lat,
    required this.lng,
    required this.roof,
  });
  final String stadium, city;

  /// IANA zone for the stadium, including daylight-saving rules.
  final String timeZone;
  final double lat, lng;
  final VenueRoof roof;

  /// How the roof bears on a forecast.
  String get exposure => switch (roof) {
    VenueRoof.open => 'Open air',
    VenueRoof.fixed => 'Fixed roof',
    VenueRoof.retractable => 'Retractable roof',
  };
}

/// Venues keyed by the team name the fixtures and bundles use.
abstract final class Venues {
  static const table = <String, Venue>{
    'Arizona': Venue(
      stadium: 'State Farm Stadium',
      city: 'Glendale, AZ',
      timeZone: 'America/Phoenix',
      lat: 33.5276,
      lng: -112.2626,
      roof: VenueRoof.retractable,
    ),
    'Atlanta': Venue(
      stadium: 'Mercedes-Benz Stadium',
      city: 'Atlanta, GA',
      timeZone: 'America/New_York',
      lat: 33.7554,
      lng: -84.4008,
      roof: VenueRoof.retractable,
    ),
    'Baltimore': Venue(
      stadium: 'M&T Bank Stadium',
      city: 'Baltimore, MD',
      timeZone: 'America/New_York',
      lat: 39.2780,
      lng: -76.6227,
      roof: VenueRoof.open,
    ),
    'Buffalo': Venue(
      stadium: 'Highmark Stadium',
      city: 'Orchard Park, NY',
      timeZone: 'America/New_York',
      lat: 42.7738,
      lng: -78.7870,
      roof: VenueRoof.open,
    ),
    'Carolina': Venue(
      stadium: 'Bank of America Stadium',
      city: 'Charlotte, NC',
      timeZone: 'America/New_York',
      lat: 35.2258,
      lng: -80.8528,
      roof: VenueRoof.open,
    ),
    'Chicago': Venue(
      stadium: 'Soldier Field',
      city: 'Chicago, IL',
      timeZone: 'America/Chicago',
      lat: 41.8623,
      lng: -87.6167,
      roof: VenueRoof.open,
    ),
    'Cincinnati': Venue(
      stadium: 'Paycor Stadium',
      city: 'Cincinnati, OH',
      timeZone: 'America/New_York',
      lat: 39.0955,
      lng: -84.5161,
      roof: VenueRoof.open,
    ),
    'Cleveland': Venue(
      stadium: 'Huntington Bank Field',
      city: 'Cleveland, OH',
      timeZone: 'America/New_York',
      lat: 41.5061,
      lng: -81.6995,
      roof: VenueRoof.open,
    ),
    'Dallas': Venue(
      stadium: 'AT&T Stadium',
      city: 'Arlington, TX',
      timeZone: 'America/Chicago',
      lat: 32.7473,
      lng: -97.0945,
      roof: VenueRoof.retractable,
    ),
    'Denver': Venue(
      stadium: 'Empower Field at Mile High',
      city: 'Denver, CO',
      timeZone: 'America/Denver',
      lat: 39.7439,
      lng: -105.0201,
      roof: VenueRoof.open,
    ),
    'Detroit': Venue(
      stadium: 'Ford Field',
      city: 'Detroit, MI',
      timeZone: 'America/Detroit',
      lat: 42.3400,
      lng: -83.0456,
      roof: VenueRoof.fixed,
    ),
    'Green Bay': Venue(
      stadium: 'Lambeau Field',
      city: 'Green Bay, WI',
      timeZone: 'America/Chicago',
      lat: 44.5013,
      lng: -88.0622,
      roof: VenueRoof.open,
    ),
    'Houston': Venue(
      stadium: 'NRG Stadium',
      city: 'Houston, TX',
      timeZone: 'America/Chicago',
      lat: 29.6847,
      lng: -95.4107,
      roof: VenueRoof.retractable,
    ),
    'Indianapolis': Venue(
      stadium: 'Lucas Oil Stadium',
      city: 'Indianapolis, IN',
      timeZone: 'America/Indiana/Indianapolis',
      lat: 39.7601,
      lng: -86.1639,
      roof: VenueRoof.retractable,
    ),
    'Jacksonville': Venue(
      stadium: 'EverBank Stadium',
      city: 'Jacksonville, FL',
      timeZone: 'America/New_York',
      lat: 30.3239,
      lng: -81.6373,
      roof: VenueRoof.open,
    ),
    'Kansas City': Venue(
      stadium: 'Arrowhead Stadium',
      city: 'Kansas City, MO',
      timeZone: 'America/Chicago',
      lat: 39.0489,
      lng: -94.4839,
      roof: VenueRoof.open,
    ),
    'Las Vegas': Venue(
      stadium: 'Allegiant Stadium',
      city: 'Paradise, NV',
      timeZone: 'America/Los_Angeles',
      lat: 36.0909,
      lng: -115.1833,
      roof: VenueRoof.fixed,
    ),
    'Los Angeles': Venue(
      stadium: 'SoFi Stadium',
      city: 'Inglewood, CA',
      timeZone: 'America/Los_Angeles',
      lat: 33.9535,
      lng: -118.3392,
      roof: VenueRoof.fixed,
    ),
    'Los Angeles Chargers': Venue(
      stadium: 'SoFi Stadium',
      city: 'Inglewood, CA',
      timeZone: 'America/Los_Angeles',
      lat: 33.9535,
      lng: -118.3392,
      roof: VenueRoof.fixed,
    ),
    'Miami': Venue(
      stadium: 'Hard Rock Stadium',
      city: 'Miami Gardens, FL',
      timeZone: 'America/New_York',
      lat: 25.9580,
      lng: -80.2389,
      roof: VenueRoof.open,
    ),
    'Minnesota': Venue(
      stadium: 'U.S. Bank Stadium',
      city: 'Minneapolis, MN',
      timeZone: 'America/Chicago',
      lat: 44.9738,
      lng: -93.2578,
      roof: VenueRoof.fixed,
    ),
    'New England': Venue(
      stadium: 'Gillette Stadium',
      city: 'Foxborough, MA',
      timeZone: 'America/New_York',
      lat: 42.0909,
      lng: -71.2643,
      roof: VenueRoof.open,
    ),
    'New Orleans': Venue(
      stadium: 'Caesars Superdome',
      city: 'New Orleans, LA',
      timeZone: 'America/Chicago',
      lat: 29.9511,
      lng: -90.0812,
      roof: VenueRoof.fixed,
    ),
    'New York Giants': Venue(
      stadium: 'MetLife Stadium',
      city: 'East Rutherford, NJ',
      timeZone: 'America/New_York',
      lat: 40.8135,
      lng: -74.0745,
      roof: VenueRoof.open,
    ),
    'New York Jets': Venue(
      stadium: 'MetLife Stadium',
      city: 'East Rutherford, NJ',
      timeZone: 'America/New_York',
      lat: 40.8135,
      lng: -74.0745,
      roof: VenueRoof.open,
    ),
    'Philadelphia': Venue(
      stadium: 'Lincoln Financial Field',
      city: 'Philadelphia, PA',
      timeZone: 'America/New_York',
      lat: 39.9008,
      lng: -75.1675,
      roof: VenueRoof.open,
    ),
    'Pittsburgh': Venue(
      stadium: 'Acrisure Stadium',
      city: 'Pittsburgh, PA',
      timeZone: 'America/New_York',
      lat: 40.4468,
      lng: -80.0158,
      roof: VenueRoof.open,
    ),
    'San Francisco': Venue(
      stadium: 'Levi\'s Stadium',
      city: 'Santa Clara, CA',
      timeZone: 'America/Los_Angeles',
      lat: 37.4033,
      lng: -121.9694,
      roof: VenueRoof.open,
    ),
    'Seattle': Venue(
      stadium: 'Lumen Field',
      city: 'Seattle, WA',
      timeZone: 'America/Los_Angeles',
      lat: 47.5952,
      lng: -122.3316,
      roof: VenueRoof.open,
    ),
    'Tampa Bay': Venue(
      stadium: 'Raymond James Stadium',
      city: 'Tampa, FL',
      timeZone: 'America/New_York',
      lat: 27.9759,
      lng: -82.5033,
      roof: VenueRoof.open,
    ),
    'Tennessee': Venue(
      stadium: 'Nissan Stadium',
      city: 'Nashville, TN',
      timeZone: 'America/Chicago',
      lat: 36.1665,
      lng: -86.7713,
      roof: VenueRoof.open,
    ),
    'Washington': Venue(
      stadium: 'Northwest Stadium',
      city: 'Landover, MD',
      timeZone: 'America/New_York',
      lat: 38.9076,
      lng: -76.8645,
      roof: VenueRoof.open,
    ),
  };

  static Venue? of(String team) => table[team];

  /// Where a game is played: the stadium its schedule names. That is the home
  /// club's own ground, the same ground under an older name, or a neutral
  /// site abroad. A stadium this table does not know is no venue at all:
  /// weather is taken where the game is, never at the home club's address in
  /// its place.
  static Venue? at(String? stadium, String home) {
    final own = table[home];
    if (stadium == null || stadium.isEmpty || own?.stadium == stadium) {
      return own;
    }
    final alias = aliases[stadium];
    if (alias != null) return table[alias];
    return sites[stadium];
  }

  /// Home grounds under the names the schedule still gives them.
  static const aliases = <String, String>{
    'Reliant Stadium': 'Houston',
    'GEHA Field at Arrowhead Stadium': 'Kansas City',
  };

  /// Neutral sites the season visits, by the stadium name the schedule uses.
  static const sites = <String, Venue>{
    'Bernabeu': Venue(
      stadium: 'Bernabeu',
      city: 'Madrid, Spain',
      timeZone: 'Europe/Madrid',
      lat: 40.4531,
      lng: -3.6883,
      roof: VenueRoof.retractable,
    ),
    'Estadio Banorte': Venue(
      stadium: 'Estadio Banorte',
      city: 'Mexico City, Mexico',
      timeZone: 'America/Mexico_City',
      lat: 19.3029,
      lng: -99.1505,
      roof: VenueRoof.open,
    ),
    'FC Bayern Munich Stadium': Venue(
      stadium: 'FC Bayern Munich Stadium',
      city: 'Munich, Germany',
      timeZone: 'Europe/Berlin',
      lat: 48.2188,
      lng: 11.6247,
      roof: VenueRoof.open,
    ),
    'Maracana Stadium': Venue(
      stadium: 'Maracana Stadium',
      city: 'Rio de Janeiro, Brazil',
      timeZone: 'America/Sao_Paulo',
      lat: -22.9121,
      lng: -43.2302,
      roof: VenueRoof.open,
    ),
    'Melbourne Cricket Ground': Venue(
      stadium: 'Melbourne Cricket Ground',
      city: 'Melbourne, Australia',
      timeZone: 'Australia/Melbourne',
      lat: -37.8200,
      lng: 144.9834,
      roof: VenueRoof.open,
    ),
    'Stade de France': Venue(
      stadium: 'Stade de France',
      city: 'Saint-Denis, France',
      timeZone: 'Europe/Paris',
      lat: 48.9245,
      lng: 2.3602,
      roof: VenueRoof.open,
    ),
    'Tottenham Hotspur Stadium': Venue(
      stadium: 'Tottenham Hotspur Stadium',
      city: 'London, UK',
      timeZone: 'Europe/London',
      lat: 51.6043,
      lng: -0.0664,
      roof: VenueRoof.open,
    ),
    'Wembley Stadium': Venue(
      stadium: 'Wembley Stadium',
      city: 'London, UK',
      timeZone: 'Europe/London',
      lat: 51.5560,
      lng: -0.2795,
      roof: VenueRoof.open,
    ),
  };
}
