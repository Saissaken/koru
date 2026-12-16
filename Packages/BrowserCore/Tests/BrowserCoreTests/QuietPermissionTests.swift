import Foundation
import Testing
@testable import BrowserCore

struct QuietPermissionTests {
    @Test func onlyLocationAndNotificationsWithoutAClickAreQuiet() {
        let store = SitePermissionStore()
        let location = PermissionRequest(site: "maps.example", permissions: [.location], isVisible: true, hasUserGesture: false)
        #expect(location.outcome(in: store) == .quiet)
        let notifications = PermissionRequest(site: "news.example", permissions: [.notifications], isVisible: true, hasUserGesture: false)
        #expect(notifications.outcome(in: store) == .quiet)
        let clicked = PermissionRequest(site: "maps.example", permissions: [.location], isVisible: true, hasUserGesture: true)
        #expect(clicked.outcome(in: store) == .ask, "a click gets the prompt")
        let camera = PermissionRequest(site: "meet.example", permissions: [.camera], isVisible: true, hasUserGesture: false)
        #expect(camera.outcome(in: store) == .ask, "the camera always asks")
        let hidden = PermissionRequest(site: "maps.example", permissions: [.location], isVisible: false, hasUserGesture: false)
        #expect(hidden.outcome(in: store) == .decided(false), "background pages are still refused")
    }

    @Test func aRememberedChoiceWinsOverQuiet() {
        var store = SitePermissionStore()
        let request = PermissionRequest(site: "maps.example", permissions: [.location], isVisible: true, hasUserGesture: false)
        store.set(.location, .allow, for: "maps.example")
        #expect(request.outcome(in: store) == .decided(true))
        store.set(.location, .deny, for: "maps.example")
        #expect(request.outcome(in: store) == .decided(false))
    }

    @Test func userActivationLastsFiveSeconds() {
        let now = Date()
        #expect(UserActivation.isActive(lastInput: now.addingTimeInterval(-1), now: now))
        #expect(UserActivation.isActive(lastInput: now.addingTimeInterval(-5), now: now))
        #expect(!UserActivation.isActive(lastInput: now.addingTimeInterval(-6), now: now))
        #expect(!UserActivation.isActive(lastInput: nil, now: now))
        #expect(!UserActivation.isActive(lastInput: now.addingTimeInterval(10), now: now), "a clock that went back doesn't count")
    }

    @Test func requestsWaitPerTabAndJoin() throws {
        var queue = QuietPermissionQueue()
        let tab = UUID(), other = UUID()
        let request = PermissionRequest(site: "news.example", permissions: [.notifications], isVisible: true, hasUserGesture: false)
        let added = queue.add(request, tab: tab, pageSite: "news.example")
        let first = try #require(added)
        let again = queue.add(request, tab: tab, pageSite: "news.example")
        #expect(again == first, "asking again joins the one waiting")
        #expect(queue.waiting(in: tab)?.id == first)
        #expect(queue.waiting(in: other) == nil)
        let location = PermissionRequest(site: "news.example", permissions: [.location], isVisible: true, hasUserGesture: false)
        let addedLocation = queue.add(location, tab: tab, pageSite: "news.example")
        let second = try #require(addedLocation)
        #expect(queue.waiting(in: tab)?.id == second, "the icon shows the latest")
        let removed = queue.remove(second)
        #expect(removed?.request == location)
        #expect(queue.waiting(in: tab)?.id == first)
    }

    @Test func aTabCantPileUpRequests() {
        var queue = QuietPermissionQueue()
        let tab = UUID()
        for index in 0..<QuietPermissionQueue.limitPerTab {
            let request = PermissionRequest(site: "spam\(index).example", permissions: [.notifications], isVisible: true, hasUserGesture: false)
            let added = queue.add(request, tab: tab, pageSite: "spam.example")
            #expect(added != nil)
        }
        let more = PermissionRequest(site: "more.example", permissions: [.notifications], isVisible: true, hasUserGesture: false)
        let refused = queue.add(more, tab: tab, pageSite: "spam.example")
        #expect(refused == nil)
    }

    @Test func leavingTheSiteEndsItsRequests() {
        var queue = QuietPermissionQueue()
        let tab = UUID()
        let request = PermissionRequest(site: "news.example", permissions: [.notifications], isVisible: true, hasUserGesture: false)
        _ = queue.add(request, tab: tab, pageSite: "news.example")
        let sameSite = queue.leave(tab, to: "news.example")
        #expect(sameSite.isEmpty, "another page of the same site keeps it")
        let otherSite = queue.leave(tab, to: "other.example")
        #expect(otherSite.count == 1)
        #expect(queue.entries.isEmpty)
        _ = queue.add(request, tab: tab, pageSite: "news.example")
        let closed = queue.leave(tab, to: nil)
        #expect(closed.count == 1, "closing the tab ends it")
    }

    @Test func choosingInSettingsAnswersWaitingRequests() {
        var queue = QuietPermissionQueue()
        let tab = UUID()
        let request = PermissionRequest(site: "maps.example", permissions: [.location], isVisible: true, hasUserGesture: false)
        _ = queue.add(request, tab: tab, pageSite: "maps.example")
        var store = SitePermissionStore()
        let unanswered = queue.settled(by: store)
        #expect(unanswered.isEmpty, "no choice yet: it keeps waiting")
        store.set(.location, .allow, for: "maps.example")
        let answered = queue.settled(by: store)
        #expect(answered.count == 1 && answered.first?.allowed == true)
        #expect(queue.entries.isEmpty)
    }
}
