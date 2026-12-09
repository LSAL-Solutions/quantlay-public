import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// What the Quantlay app and its widgets share: the app group both read, and the shapes the app writes into it.
/// The app sends its own colours (its theme's light and dark tones, each team's field), so nothing on this side
/// names a colour of its own.
enum QuantlayShared {
    static let appGroup = "group.world.quantlay.quantlay"
    static let weekKey = "quantlay.week"

    /// A game's page in the app (the router reads the path and the query).
    static func gameURL(_ id: String) -> URL {
        var parts = URLComponents()
        parts.scheme = "quantlay"
        parts.host = ""
        parts.path = "/games"
        parts.queryItems = [URLQueryItem(name: "game", value: id)]
        return parts.url!
    }

    /// The app's JSON: dates as milliseconds since the epoch, as Dart writes them.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }()
}

/// A colour as the app sends it: 0xAARRGGBB.
typealias ARGB = UInt32

/// A side as the app draws it: its code, its name and its team field (QuantlayTeamFields), the ink on it.
struct TeamMark: Codable, Hashable {
    var code: String
    var name: String
    var field: ARGB
    var ink: ARGB
}

/// The app's theme, light and dark, as the widgets draw with it.
struct SitePalette: Codable, Hashable {
    struct Tones: Codable, Hashable {
        var ground: ARGB
        var surface: ARGB
        var ink: ARGB
        var quiet: ARGB
        var accent: ARGB
        var rule: ARGB
    }

    var light: Tones
    var dark: Tones
}

#if canImport(ActivityKit)
/// A game followed on the Lock Screen and in the Dynamic Island: the two sides and the app's palette, which hold,
/// and where the game stands, which moves.
@available(iOS 16.1, *)
struct GameActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var awayScore: Int
        var homeScore: Int
        /// ESPN's word for where the game stands: "1:43 - 2nd", "Halftime", "Final".
        var detail: String
        /// "pre", "in" or "post".
        var state: String
        /// The side with the ball, by code.
        var possession: String?
        /// Quantlay's live count for the home side, in 100.
        var homeWin: Int?
        var lastPlay: String?
    }

    var gameId: String
    var away: TeamMark
    var home: TeamMark
    var palette: SitePalette
}
#endif

/// The week as the app last read it: the Home Screen widgets' whole world.
struct WeekSnapshot: Codable {
    struct Game: Codable, Hashable, Identifiable {
        var id: String
        var kickoff: Date
        var away: TeamMark
        var home: TeamMark
        /// The side the sims favour, by code, and how many of 100 it wins.
        var leader: String?
        var win: Int?
    }

    var season: Int
    var week: Int
    var games: [Game]
    var palette: SitePalette
}
