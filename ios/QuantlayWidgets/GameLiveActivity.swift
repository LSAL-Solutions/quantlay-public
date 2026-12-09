import ActivityKit
import SwiftUI
import WidgetKit

/// A followed game on the Lock Screen and in the Dynamic Island: the score in the two teams' fields, where the game
/// stands, Quantlay's live count for who wins, and the last play. A tap opens the game.
struct GameLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameActivityAttributes.self) { context in
            GameLockScreen(attributes: context.attributes, state: context.state, stale: context.isStale)
                .widgetURL(QuantlayShared.gameURL(context.attributes.gameId))
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandSide(team: a.away, score: s.awayScore, ball: s.possession == a.away.code, end: false)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandSide(team: a.home, score: s.homeScore, ball: s.possession == a.home.code, end: true)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(s.detail)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    GameFoot(attributes: a, state: s, tones: Tones(a.palette, .dark), stale: context.isStale)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    TeamChip(team: a.away, size: 11)
                    CompactScore(score: s.awayScore)
                }
            } compactTrailing: {
                HStack(spacing: 4) {
                    CompactScore(score: s.homeScore)
                    TeamChip(team: a.home, size: 11)
                }
            } minimal: {
                Text("\(s.awayScore)–\(s.homeScore)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
            .widgetURL(QuantlayShared.gameURL(a.gameId))
            .keylineTint(Color(argb: a.palette.dark.accent))
        }
    }
}

/// One side in the expanded island: its chip and its score, the ball beside the side that has it.
private struct IslandSide: View {
    let team: TeamMark
    let score: Int
    let ball: Bool
    let end: Bool
    var body: some View {
        VStack(alignment: end ? .trailing : .leading, spacing: 4) {
            HStack(spacing: 4) {
                if ball && end { Ball() }
                TeamChip(team: team, size: 12)
                if ball && !end { Ball() }
            }
            Text("\(score)")
                .font(.system(size: 30, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: end ? .trailing : .leading)
    }
}

/// A score beside the island's camera, held on one line however tight the island is.
private struct CompactScore: View {
    let score: Int
    var body: some View {
        Text("\(score)")
            .font(.system(size: 14, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
    }
}

private struct Ball: View {
    var body: some View {
        Image(systemName: "football.fill").font(.system(size: 10)).foregroundStyle(.secondary)
    }
}

/// The Lock Screen: both sides and the score across, where the game stands between, the count and the last play.
private struct GameLockScreen: View {
    @Environment(\.colorScheme) private var scheme
    let attributes: GameActivityAttributes
    let state: GameActivityAttributes.ContentState
    let stale: Bool

    var body: some View {
        let tones = Tones(attributes.palette, scheme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                LockSide(team: attributes.away, score: state.awayScore, ball: state.possession == attributes.away.code,
                         end: false, tones: tones)
                Spacer(minLength: 8)
                Text(state.detail)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(tones.quiet)
                    .lineLimit(1)
                Spacer(minLength: 8)
                LockSide(team: attributes.home, score: state.homeScore, ball: state.possession == attributes.home.code,
                         end: true, tones: tones)
            }
            GameFoot(attributes: attributes, state: state, tones: tones, stale: stale)
        }
        .padding(16)
        .activityBackgroundTint(tones.ground)
        .activitySystemActionForegroundColor(tones.ink)
    }
}

private struct LockSide: View {
    let team: TeamMark
    let score: Int
    let ball: Bool
    let end: Bool
    let tones: Tones
    var body: some View {
        HStack(spacing: 8) {
            if end {
                Text("\(score)").font(.system(size: 34, weight: .semibold).monospacedDigit()).foregroundStyle(tones.ink)
                    .contentTransition(.numericText())
            }
            // The ball's place is kept on both sides, so the two chips stand level.
            VStack(alignment: end ? .trailing : .leading, spacing: 2) {
                TeamChip(team: team)
                Ball().opacity(ball ? 1 : 0)
            }
            if !end {
                Text("\(score)").font(.system(size: 34, weight: .semibold).monospacedDigit()).foregroundStyle(tones.ink)
                    .contentTransition(.numericText())
            }
        }
    }
}

/// Under the score: who wins now, by Quantlay's count, and the last play; once the score is old, a word that it is.
private struct GameFoot: View {
    let attributes: GameActivityAttributes
    let state: GameActivityAttributes.ContentState
    let tones: Tones
    let stale: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let homeWin = state.homeWin, state.state != "post" {
                let leader = homeWin >= 50 ? attributes.home : attributes.away
                HStack {
                    Kicker(text: "Who wins now", color: tones.quiet)
                    Spacer()
                    Text("\(leader.code) \(max(homeWin, 100 - homeWin)) in 100")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(tones.ink)
                }
                WinBar(away: attributes.away, home: attributes.home, homeWin: homeWin)
            }
            if stale {
                Text("Open Quantlay for the latest").font(.system(size: 12)).foregroundStyle(tones.quiet)
            } else if let play = state.lastPlay, !play.isEmpty {
                Text(play).font(.system(size: 12)).foregroundStyle(tones.quiet).lineLimit(1)
            }
        }
    }
}
