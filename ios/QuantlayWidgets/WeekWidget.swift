import SwiftUI
import WidgetKit

/// The week on the Home Screen and the Lock Screen: the next games to kick off, each with the side the sims favour
/// and how many of 100 it wins. The app writes the week as it reads it; the timeline moves on at each kickoff, so
/// "next" stays true between visits to the app.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuantlayWeek", provider: WeekProvider()) { entry in
            WeekView(entry: entry)
        }
        .configurationDisplayName("This week")
        .description("The next games to kick off, and who the sims favour.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct WeekEntry: TimelineEntry {
    let date: Date
    let week: WeekSnapshot?

    /// The games still to kick off at this entry's moment, soonest first.
    var next: [WeekSnapshot.Game] {
        (week?.games ?? []).filter { $0.kickoff > date }.sorted { $0.kickoff < $1.kickoff }
    }
}

struct WeekProvider: TimelineProvider {
    private func read() -> WeekSnapshot? {
        guard let data = UserDefaults(suiteName: QuantlayShared.appGroup)?.data(forKey: QuantlayShared.weekKey)
        else { return nil }
        return try? QuantlayShared.decoder.decode(WeekSnapshot.self, from: data)
    }

    func placeholder(in context: Context) -> WeekEntry { WeekEntry(date: Date(), week: nil) }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(WeekEntry(date: Date(), week: read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let now = Date()
        let week = read()
        // Now, and again at each kickoff to come; after the last, wait for the app's next week.
        let stops = [now] + (week?.games ?? []).map(\.kickoff).filter { $0 > now }.sorted()
        completion(Timeline(entries: stops.map { WeekEntry(date: $0, week: week) }, policy: .atEnd))
    }
}

struct WeekView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: WeekEntry

    var body: some View {
        switch family {
        case .accessoryInline:
            inline
        case .accessoryRectangular:
            rectangular
        default:
            board
        }
    }

    private var tones: Tones? { entry.week.map { Tones($0.palette, scheme) } }

    /// The Home Screen: the week's kicker, then the next game (small) or the next three (medium).
    @ViewBuilder
    private var board: some View {
        let tones = tones
        let games = Array(entry.next.prefix(family == .systemSmall ? 1 : 3))
        VStack(alignment: .leading, spacing: family == .systemSmall ? 8 : 6) {
            Kicker(text: entry.week.map { "Week \($0.week)" } ?? "Quantlay", color: tones?.quiet ?? .secondary)
            if games.isEmpty {
                Spacer()
                Text(entry.week == nil ? "Open Quantlay to load the week." : "The week's games have kicked off.")
                    .font(.system(size: 13))
                    .foregroundStyle(tones?.quiet ?? .secondary)
                Spacer()
            } else if family == .systemSmall, let game = games.first {
                SmallGame(game: game, tones: tones)
            } else {
                ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                    if index > 0 { Divider().overlay(tones?.rule ?? .secondary) }
                    Link(destination: QuantlayShared.gameURL(game.id)) {
                        GameRow(game: game, tones: tones)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(entry.next.first.map { QuantlayShared.gameURL($0.id) })
        .widgetGround(tones?.ground ?? Color(.systemBackground))
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let game = entry.next.first {
                Text("\(game.away.code) at \(game.home.code)").font(.headline).widgetAccentable()
                Text(game.kickoff, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.caption)
                if let leader = game.leader, let win = game.win {
                    Text("\(leader) \(win) in 100").font(.caption.monospaced())
                }
            } else {
                Text("Quantlay").font(.headline)
                Text(entry.week == nil ? "Open the app to load the week" : "Every game has kicked off").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(entry.next.first.map { QuantlayShared.gameURL($0.id) })
        .widgetGround(.clear)
    }

    private var inline: some View {
        Group {
            if let game = entry.next.first {
                Text("\(game.away.code) at \(game.home.code) · ") + Text(game.kickoff, format: .dateTime.hour().minute())
            } else {
                Text("Quantlay")
            }
        }
        .widgetGround(.clear)
    }
}

/// The small widget's one game: both chips, the kickoff, the favourite.
private struct SmallGame: View {
    let game: WeekSnapshot.Game
    let tones: Tones?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TeamChip(team: game.away)
                Text("at").font(.system(size: 12)).foregroundStyle(tones?.quiet ?? .secondary)
                TeamChip(team: game.home)
            }
            Text(game.kickoff, format: .dateTime.weekday(.abbreviated).hour().minute())
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tones?.ink ?? .primary)
            Spacer(minLength: 0)
            Favourite(game: game, tones: tones, size: 22)
        }
    }
}

/// The medium widget's row: the chips, the kickoff, the favourite at the end.
private struct GameRow: View {
    let game: WeekSnapshot.Game
    let tones: Tones?
    var body: some View {
        HStack(spacing: 8) {
            TeamChip(team: game.away, size: 12)
            TeamChip(team: game.home, size: 12)
            Text(game.kickoff, format: .dateTime.weekday(.abbreviated).hour().minute())
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tones?.ink ?? .primary)
            Spacer(minLength: 4)
            Favourite(game: game, tones: tones, size: 15)
        }
    }
}

/// The side the sims favour and how many of 100 it wins: the app's figure, its code beside.
private struct Favourite: View {
    let game: WeekSnapshot.Game
    let tones: Tones?
    let size: CGFloat
    var body: some View {
        if let leader = game.leader, let win = game.win {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(leader).font(.system(size: size * 0.6, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tones?.quiet ?? .secondary)
                Text("\(win)").font(.system(size: size, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tones?.accent ?? .primary)
            }
        }
    }
}
