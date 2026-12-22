import Observation
import WebEngine

/// One tab's live page state, observed on its own (AR-05): a view that reads it redraws when this
/// page changes, not when any other page does. Load progress ticks dozens of times a load, so it
/// is kept apart in `progress`, which only the loading bar reads.
@MainActor
@Observable
public final class PageModel {
    /// Everything about the page but its load progress: `state.progress` is always 0 here.
    public private(set) var state: PageState
    /// How far the page has loaded, from 0 to 1.
    public private(set) var progress: Double

    init(_ state: PageState) {
        progress = state.progress
        self.state = Self.withoutProgress(state)
    }

    /// Writes only what changed, so a progress tick doesn't touch `state`.
    func update(_ new: PageState) {
        let rest = Self.withoutProgress(new)
        if rest != state { state = rest }
        if new.progress != progress { progress = new.progress }
    }

    private static func withoutProgress(_ state: PageState) -> PageState {
        var state = state
        state.progress = 0
        return state
    }
}
