import Foundation

/// What the menu bar needs to know about the browser to show only what can run now.
/// A plain snapshot, taken each time macOS validates a menu item.
public struct MenuContext: Sendable, Equatable {
    public var canGoBack: Bool
    public var canGoForward: Bool
    /// The selected tab's page is loading.
    public var isLoading: Bool
    /// A split view exists, on screen or not.
    public var isSplitOpen: Bool
    /// The selected tab is one side of the split, so the split is on screen.
    public var isSplitOnScreen: Bool
    public var tabCount: Int
    /// Every profile's name, in ⌃1…⌃9 order.
    public var profileNames: [String]
    public var activeProfileIndex: Int?
    public var isSidebarVisible: Bool
    /// Develop › Disable Caches is on.
    public var areCachesDisabled: Bool
    /// The selected tab is in responsive design mode.
    public var isResponsive: Bool

    public init(
        canGoBack: Bool = false,
        canGoForward: Bool = false,
        isLoading: Bool = false,
        isSplitOpen: Bool = false,
        isSplitOnScreen: Bool = false,
        tabCount: Int = 0,
        profileNames: [String] = [],
        activeProfileIndex: Int? = nil,
        isSidebarVisible: Bool = true,
        areCachesDisabled: Bool = false,
        isResponsive: Bool = false
    ) {
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.isLoading = isLoading
        self.isSplitOpen = isSplitOpen
        self.isSplitOnScreen = isSplitOnScreen
        self.tabCount = tabCount
        self.profileNames = profileNames
        self.activeProfileIndex = activeProfileIndex
        self.isSidebarVisible = isSidebarVisible
        self.areCachesDisabled = areCachesDisabled
        self.isResponsive = isResponsive
    }
}

/// How one menu item looks: enabled or not, its title and its checkmark.
public struct MenuItemState: Sendable, Equatable {
    /// A new title for the item. English text goes through the String Catalog; a name is shown as is.
    public enum Title: Sendable, Equatable {
        case english(String)
        case name(String)
    }

    public var isEnabled: Bool
    /// Nil keeps the title the menu was built with.
    public var title: Title?
    public var isChecked: Bool

    public init(isEnabled: Bool = true, title: Title? = nil, isChecked: Bool = false) {
        self.isEnabled = isEnabled
        self.title = title
        self.isChecked = isChecked
    }

    /// The state of the menu item that runs `invocation`. Commands without a rule stay enabled.
    public static func state(for invocation: CommandInvocation, in context: MenuContext) -> MenuItemState {
        switch invocation.id {
        case .pageBack:
            return MenuItemState(isEnabled: context.canGoBack)
        case .pageForward:
            return MenuItemState(isEnabled: context.canGoForward)
        case .pageStop:
            return MenuItemState(isEnabled: context.isLoading)
        case .splitClose, .splitSwap:
            return MenuItemState(isEnabled: context.isSplitOpen)
        case .splitFocusOther, .splitResize:
            return MenuItemState(isEnabled: context.isSplitOnScreen)
        case .sidebarToggle:
            return MenuItemState(title: .english(context.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar"))
        case .tabsSelectPosition:
            return tabState(position: invocation.integer("position"), tabCount: context.tabCount)
        case .profilesSwitchPosition:
            return profileState(position: invocation.integer("position"), context: context)
        case .devDisableCaches:
            return MenuItemState(isChecked: context.areCachesDisabled)
        case .devResponsive:
            return MenuItemState(isChecked: context.isResponsive)
        default:
            return MenuItemState()
        }
    }

    /// Tab 1…8 need that many tabs; 9 is the last tab, so any tab will do.
    private static func tabState(position: Int?, tabCount: Int) -> MenuItemState {
        guard let position, (1...9).contains(position) else { return MenuItemState(isEnabled: false) }
        let needed = position == 9 ? 1 : position
        return MenuItemState(isEnabled: tabCount >= needed)
    }

    /// Profile N shows that profile's name and a checkmark when it is the active one.
    /// Without that profile it is disabled and goes back to "Profile N".
    private static func profileState(position: Int?, context: MenuContext) -> MenuItemState {
        guard let position else { return MenuItemState(isEnabled: false) }
        guard context.profileNames.indices.contains(position - 1) else {
            return MenuItemState(isEnabled: false, title: .english("Profile \(position)"))
        }
        return MenuItemState(
            title: .name(context.profileNames[position - 1]),
            isChecked: context.activeProfileIndex == position - 1
        )
    }
}
