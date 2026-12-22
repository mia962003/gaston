import SwiftUI

/// App-wide UI state that screens can change: which tab is shown, and whether
/// the floating tab bar is hidden (select mode, the New word screen…).
@MainActor @Observable
final class AppChrome {
    var tab: AppTab
    var hideTabBar = false
    /// Set by Home's search button: the Words tab focuses its search field when it sees it.
    var focusWordsSearch = false

    init(tab: AppTab) { self.tab = tab }
}
