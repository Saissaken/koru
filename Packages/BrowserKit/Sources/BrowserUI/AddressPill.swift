import AppKit
import BrowserCore
import FeatureKit
import SwiftUI

/// The page's host in the sidebar. The lock shows the site's information; the rest opens the
/// command bar on the current address (`tabs.editAddress`, like ⌘L).
struct AddressPill: View {
    @Bindable var model: BrowserModel
    @State private var hovering = false
    @Environment(\.browserWindow) private var window

    var body: some View {
        let url = model.content(of: window).tabs.selected?.url
        // Developer mode: a page served from this Mac shows its whole address, port and all.
        let developer = model.settings.developerMode && DeveloperMode.isLocalSite(url)
        // A window behind another shows its address only: the buttons act on the window in front.
        let isFront = model.isFront(window)
        HStack(spacing: 0) {
            if url != nil, isFront {
                SiteSecurityButton(model: model).padding(.leading, 4)
            }
            Button { model.perform(CommandInvocation(.tabsEditAddress)) } label: {
                HStack(spacing: 6) {
                    Text((developer ? url.map(DeveloperMode.address) : display(url)) ?? String(localized: "Search or enter address"))
                        .foregroundStyle(url == nil ? .secondary : .primary)
                        .lineLimit(1)
                        // From the start: the end of a host is the part a site can't choose. A local
                        // page keeps its host and port, the point of showing it whole.
                        .truncationMode(developer ? .tail : .head)
                    Spacer(minLength: 0)
                    ForEach(Array((isFront ? model.selectedPageBadges : []).enumerated()), id: \.offset) { _, badge in
                        BadgeLabel(badge: badge)
                    }
                }
                .padding(.leading, url == nil ? 10 : 2)
                .padding(.trailing, 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(url?.absoluteString ?? "")
            if developer, isFront {
                DeveloperModeBar(model: model).padding(.trailing, 6)
            }
            let popUps = isFront ? model.blockedPopUps : []
            if !popUps.isEmpty {
                BlockedPopUpButton(model: model, popUps: popUps)
                    .padding(.trailing, model.waitingPermissionRequest == nil ? 6 : 0)
                    .transition(.tile)
            }
            if isFront, let waiting = model.waitingPermissionRequest {
                QuietPermissionButton(model: model, request: waiting).padding(.trailing, 6)
            }
        }
        .motion(Motion.quick, value: model.blockedPopUps.isEmpty)
        .font(.system(size: 13))
        .frame(height: 32)
        .controlGlass(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), fallback: .primary.opacity(hovering ? 0.09 : 0.05))
        .onHover { hovering = $0 }
    }

    private func display(_ url: URL?) -> String? {
        url.map(AddressDisplay.text(for:))
    }
}

/// A feature's number by the address, like the requests the ad blocker blocked. Quiet: tertiary, small.
private struct BadgeLabel: View {
    let badge: PageBadge

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: badge.symbol).font(.system(size: 10))
            Text(badge.count, format: .number).font(.system(size: 11)).monospacedDigit()
        }
        .foregroundStyle(.tertiary)
        .help(badge.help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.help)
    }
}

/// A site asked for your location or to send notifications without a click: instead of a prompt,
/// this icon waits by the address. Clicking it asks (`permissions.reviewRequest`).
private struct QuietPermissionButton: View {
    let model: BrowserModel
    let request: PermissionRequest

    var body: some View {
        Button { model.perform(CommandInvocation(.permissionsReviewRequest)) } label: {
            Image(systemName: isLocation ? "location.slash" : "bell.slash")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private var isLocation: Bool { request.permissions.contains(.location) }

    private var label: String {
        isLocation
            ? String(localized: "\(request.site) wants to use your location. Click to choose.")
            : String(localized: "\(request.site) wants to send you notifications. Click to choose.")
    }
}

/// The page tried to open a pop-up without a click and Koru kept it closed: this icon by the
/// address lists them, newest first, each with Open (`permissions.openBlockedPopUp`), and can
/// allow the site's pop-ups from now on (`permissions.set popups`).
private struct BlockedPopUpButton: View {
    let model: BrowserModel
    let popUps: [URL]

    var body: some View {
        Menu {
            Section(String(localized: "Pop-up blocked")) {
                ForEach(popUps, id: \.self) { url in
                    Button(String(localized: "Open \(AddressDisplay.text(for: url))")) {
                        model.perform(CommandInvocation(.permissionsOpenBlockedPopUp, ["url": .string(url.absoluteString)]))
                    }
                }
            }
            if let site = model.currentPermissionSite {
                Divider()
                Button(String(localized: "Always Allow Pop-ups on \(site)")) {
                    model.perform(CommandInvocation(.permissionsSet, [
                        "permission": .string(SitePermission.popups.rawValue), "decision": .string("allow"), "site": .string(site),
                    ]))
                }
            }
        } label: {
            Image(systemName: "macwindow.badge.plus")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(label)
        .accessibilityLabel(label)
    }

    private var label: String {
        popUps.count == 1
            ? String(localized: "Pop-up blocked. Click to open it.")
            : String(localized: "\(popUps.count) pop-ups blocked. Click to open one.")
    }
}

/// An empty view behind the address pill, for AppKit popovers to point at. Never takes clicks.
struct AddressAnchor: NSViewRepresentable {
    let chrome: WindowChrome

    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.chrome = chrome
        return view
    }

    func updateNSView(_ view: AnchorView, context: Context) { view.chrome = chrome }

    final class AnchorView: PopoverAnchorView {
        weak var chrome: WindowChrome?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { chrome?.addressAnchor = self } else if chrome?.addressAnchor === self { chrome?.addressAnchor = nil }
            chrome?.addressAnchorMoved?()
        }
    }
}
