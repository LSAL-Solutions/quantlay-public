import ActivityKit
import Flutter
import Foundation
import WidgetKit

/// The app's side of the Lock Screen, the Dynamic Island and the Home Screen (owner 2026-10-16, "lets do it": the
/// Live Activity and the widgets). One channel, `quantlay/apple`; every call carries its JSON as a string, decoded
/// into the shapes the widgets read (QuantlayShared.swift).
enum AppleSurfaces {
    static func register(with messenger: FlutterBinaryMessenger) {
        FlutterMethodChannel(name: "quantlay/apple", binaryMessenger: messenger).setMethodCallHandler { call, result in
            let json = (call.arguments as? String)?.data(using: .utf8)
            switch call.method {
            case "week":
                result(writeWeek(json))
            case "followed":
                if #available(iOS 16.2, *) {
                    result(followed())
                } else {
                    result([String]())
                }
            case "follow", "update", "end":
                guard #available(iOS 16.2, *), let json else { return result(false) }
                Task { @MainActor in result(await live(call.method, json)) }
            case "unfollow":
                guard #available(iOS 16.2, *), let json,
                      let game = try? QuantlayShared.decoder.decode(Game.self, from: json)
                else { return result(false) }
                Task { @MainActor in result(await unfollow(game.gameId)) }
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    /// The week for the Home Screen: kept in the app group, and every widget asked to read it again.
    private static func writeWeek(_ json: Data?) -> Bool {
        guard let json, (try? QuantlayShared.decoder.decode(WeekSnapshot.self, from: json)) != nil,
              let defaults = UserDefaults(suiteName: QuantlayShared.appGroup)
        else { return false }
        defaults.set(json, forKey: QuantlayShared.weekKey)
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    @available(iOS 16.2, *)
    private static func followed() -> [String] {
        Activity<GameActivityAttributes>.activities
            .filter { $0.activityState == .active || $0.activityState == .stale }
            .map(\.attributes.gameId)
    }

    private struct Game: Decodable {
        var gameId: String
    }

    @available(iOS 16.2, *)
    private struct Follow: Decodable {
        var attributes: GameActivityAttributes
        var state: GameActivityAttributes.ContentState
    }

    /// A game in play goes stale two minutes after its last word, so the Lock Screen never passes an old score off
    /// as the current one; one not in play holds.
    @available(iOS 16.2, *)
    private static func content(_ state: GameActivityAttributes.ContentState) -> ActivityContent<GameActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.state == "in" ? Date().addingTimeInterval(120) : nil)
    }

    @available(iOS 16.2, *)
    @MainActor
    private static func live(_ method: String, _ json: Data) async -> Bool {
        guard let follow = try? QuantlayShared.decoder.decode(Follow.self, from: json) else { return false }
        let id = follow.attributes.gameId
        let mine = Activity<GameActivityAttributes>.activities.filter { $0.attributes.gameId == id }
        switch method {
        case "follow" where mine.isEmpty:
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
            do {
                _ = try Activity.request(attributes: follow.attributes, content: content(follow.state), pushType: nil)
                return true
            } catch {
                return false
            }
        case "follow", "update":
            for activity in mine { await activity.update(content(follow.state)) }
            return !mine.isEmpty
        default:
            // The final stays on the Lock Screen a while, as a game's last word should.
            for activity in mine { await activity.end(content(follow.state), dismissalPolicy: .default) }
            return !mine.isEmpty
        }
    }

    /// Off the Lock Screen at once: the reader asked.
    @available(iOS 16.2, *)
    @MainActor
    private static func unfollow(_ id: String) async -> Bool {
        let mine = Activity<GameActivityAttributes>.activities.filter { $0.attributes.gameId == id }
        for activity in mine { await activity.end(nil, dismissalPolicy: .immediate) }
        return !mine.isEmpty
    }
}
