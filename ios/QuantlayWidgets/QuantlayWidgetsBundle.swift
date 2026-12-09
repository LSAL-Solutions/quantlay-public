import SwiftUI
import WidgetKit

/// Quantlay outside the app: a followed game on the Lock Screen and in the Dynamic Island, and the week on the Home
/// Screen and the Lock Screen.
@main
struct QuantlayWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        GameLiveActivity()
    }
}
