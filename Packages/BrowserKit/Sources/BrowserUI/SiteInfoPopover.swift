import BrowserCore
import SwiftUI
import WebEngine

/// The lock at the start of the address. A click shows what Koru knows about the site,
/// instead of opening the address for editing.
struct SiteSecurityButton: View {
    @Bindable var model: BrowserModel
    @State private var hovering = false

    var body: some View {
        let security = model.tabs.selectedID.flatMap(model.state(of:))?.security
            ?? ConnectionSecurity.evaluate(url: model.tabs.selected?.url, hasOnlySecureContent: true, certificateProblem: nil)
        Button {
            model.perform(CommandInvocation(.siteInfo))
        } label: {
            HStack(spacing: 4) {
                Image(systemName: security.symbol).font(.system(size: 10, weight: .semibold))
                if security == .notSecure || security == .certificateError {
                    Text(security == .notSecure ? LocalizedStringKey("Not Secure") : LocalizedStringKey("Not Private"))
                        .font(.system(size: 11, weight: .medium))
                        .fixedSize()
                }
            }
            .foregroundStyle(security.tint)
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(.primary.opacity(hovering ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Text("Site Information"))
        .accessibilityLabel(Text(security.title))
        .popover(isPresented: $model.isSiteInfoShown, arrowEdge: .bottom) {
            if let id = model.tabs.selectedID {
                SiteInfoView(model: model, tabID: id)
            }
        }
    }
}

/// The popover: connection, certificate, cookies and per-site switches, like Safari's and Arc's.
struct SiteInfoView: View {
    let model: BrowserModel
    let tabID: Tab.ID
    @State private var info: SiteInfo?
    @State private var adBlock: AdBlockState?
    /// How many elements were hidden on this site with Hide an Element.
    @State private var hiddenCount = 0
    @State private var confirmingClear = false

    /// What `adblock.status` says about this site.
    struct AdBlockState: Decodable {
        var isEnabled: Bool
        var isBlockingOnSite: Bool?
    }

    /// What `site.hiddenElements` says about this site.
    struct HiddenElementsState: Decodable {
        var selectors: [String]
    }

    var body: some View {
        // Plain sections and dividers: the popover is already glass, so no boxes inside it.
        VStack(alignment: .leading, spacing: 12) {
            if let info {
                header(info)
                Divider()
                connection(info)
                if info.certificate != nil || info.certificateProblem != nil {
                    Divider()
                    certificate(info)
                }
                if info.cookieCount != nil || adBlock?.isEnabled == true || info.usesCamera || info.usesMicrophone
                    || permissionSite(info) != nil || hiddenCount > 0 {
                    Divider()
                    siteSettings(info)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .padding(14)
        .frame(width: 320)
        .task(id: tabID) { await load() }
        .alert("Clear data for \(info?.host.map(SiteAddress.site(of:)) ?? "")?", isPresented: $confirmingClear) {
            Button("Clear Data", role: .destructive) {
                Task {
                    if let result = try? await model.run(CommandInvocation(.siteClearData)) { model.showToast(result.text) }
                    await load()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its cookies and stored data in this profile are deleted. You'll be signed out of it.")
        }
    }

    private func load() async {
        info = await model.siteInfo(for: tabID)
        // Fails quietly when the ad blocker isn't built in.
        if let text = try? await model.run(CommandInvocation(.adblockStatus)).text {
            adBlock = try? JSONDecoder().decode(AdBlockState.self, from: Data(text.utf8))
        }
        // Fails quietly without a website, in private windows and when the feature isn't built in.
        let hidden = (try? await model.run(CommandInvocation(.siteHiddenElements)).text)
            .flatMap { try? JSONDecoder().decode(HiddenElementsState.self, from: Data($0.utf8)) }
        hiddenCount = hidden?.selectors.count ?? 0
    }

    // MARK: Sections

    private func header(_ info: SiteInfo) -> some View {
        HStack(spacing: 10) {
            FaviconView(url: info.url, size: 20, keepsOnDisk: !model.isPrivate)
            Text(info.url.map(AddressDisplay.text(for:)) ?? String(localized: "No page"))
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.head)
        }
    }

    private func connection(_ info: SiteInfo) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: info.connection.symbol)
                .font(.system(size: 15))
                .foregroundStyle(info.connection.tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(info.connection.title).font(.system(size: 13, weight: .medium))
                Text(info.certificateProblem.map { LocalizedStringKey($0.explanation) } ?? info.connection.explanation)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func certificate(_ info: SiteInfo) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.seal").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text("Certificate").font(.system(size: 13, weight: .medium))
                if let certificate = info.certificate {
                    Group {
                        Text("Issued to \(certificate.subject)")
                        if let issuer = certificate.issuer { Text("By \(issuer)") }
                        if let until = certificate.validUntil {
                            Text("Valid until \(until.formatted(date: .abbreviated, time: .omitted))")
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                }
                Button("Show Certificate") { model.perform(CommandInvocation(.siteCertificate)) }
                    .controlSize(.small)
                    .padding(.top, 4)
                    .disabled(model.selectedPage?.serverTrust == nil)
            }
        }
    }

    private func siteSettings(_ info: SiteInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let adBlock, adBlock.isEnabled, let blocking = adBlock.isBlockingOnSite {
                Toggle(isOn: Binding(get: { blocking }, set: { on in
                    self.adBlock?.isBlockingOnSite = on
                    Task { try? await model.run(CommandInvocation(.adblockToggleForSite, ["enabled": .boolean(on)])) }
                })) {
                    Label("Block Ads and Trackers", systemImage: "shield.lefthalf.filled")
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            if let site = permissionSite(info) {
                SitePermissionsList(model: model, host: site)
            }
            if info.usesCamera { Label("Using your camera", systemImage: "video.fill").foregroundStyle(.green) }
            if info.usesMicrophone { Label("Using your microphone", systemImage: "mic.fill").foregroundStyle(.orange) }
            if hiddenCount > 0 {
                HStack {
                    Label(hiddenCount == 1 ? String(localized: "1 hidden element") : String(localized: "\(hiddenCount) hidden elements"),
                          systemImage: "eye.slash")
                    Spacer()
                    Button("Show All") {
                        Task {
                            if let result = try? await model.run(CommandInvocation(.siteUnhideAll)) { model.showToast(result.text) }
                            await load()
                        }
                    }
                    .controlSize(.small)
                    .help(Text("Shows what you hid on this site with Hide an Element"))
                }
            }
            if let count = info.cookieCount {
                HStack {
                    Label(count == 1 ? String(localized: "1 cookie") : String(localized: "\(count) cookies"), systemImage: "list.bullet.rectangle")
                    Spacer()
                    Button("Clear Site Data…") { confirmingClear = true }
                        .controlSize(.small)
                }
            }
        }
        .font(.system(size: 13))
        .labelStyle(SiteLabelStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The name site permissions are remembered under, like Settings › Websites uses.
    private func permissionSite(_ info: SiteInfo) -> String? {
        SitePermissionStore.site(of: info.url)
    }
}

private struct SiteLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.frame(width: 20).foregroundStyle(.secondary)
            configuration.title
        }
    }
}

extension ConnectionSecurity {
    var tint: Color {
        switch self {
        case .secure, .local, .noPage: .secondary
        case .mixedContent, .notSecure, .writtenByPage: .orange
        case .certificateError, .certificateBypassed: .red
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .secure: "Connection is secure"
        case .mixedContent: "Connection is partly secure"
        case .notSecure: "Connection is not secure"
        case .certificateError: "Certificate isn't valid"
        case .certificateBypassed: "Opened despite an invalid certificate"
        case .local: "Page on this Mac or network"
        case .writtenByPage: "Page without an address"
        case .noPage: "No page"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .secure: "What you send and see on this site is private to it."
        case .mixedContent: "Some images or scripts on this page came over plain HTTP and could be changed on the way."
        case .notSecure: "Anyone on your network could see or change this page. Don't enter passwords or card numbers."
        case .certificateError: "Koru didn't open this site, so nothing was sent to it."
        case .certificateBypassed: "You chose Visit Anyway until Koru quits. Someone may be reading or changing this page. Don't enter passwords or card numbers."
        case .local: "This page doesn't come from the internet."
        case .writtenByPage: "Another page wrote this one, so Koru can't tell who made it. Don't enter passwords or card numbers here."
        case .noPage: "Open a site to see its information."
        }
    }
}
