import AppKit
import BrowserCore
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Developer mode's tools by the address of a page served from this Mac: its console errors,
/// device sizes and a QR code that opens it on a phone. Each one runs a command.
struct DeveloperModeBar: View {
    let model: BrowserModel
    @State private var showsQRCode = false

    var body: some View {
        HStack(spacing: 2) {
            let errors = model.selectedConsoleErrors
            if errors > 0 {
                Button { model.perform(CommandInvocation(.devShowConsole)) } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
                        Text(errors, format: .number).font(.system(size: 11)).monospacedDigit()
                    }
                    .foregroundStyle(.red)
                    .padding(.horizontal, 4)
                    .frame(height: 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Text("\(errors) console errors. Show the console."))
                .accessibilityLabel(Text("\(errors) console errors"))
            }
            Menu {
                ForEach(DeveloperMode.devices, id: \.self) { device in
                    Button(device.displayName) { responsive(device.rawValue) }
                }
                Divider()
                Button("Full Window") { responsive("off") }
            } label: {
                Image(systemName: "iphone").font(.system(size: 11))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("Device sizes"))
            Button { showsQRCode = true } label: {
                Image(systemName: "qrcode").font(.system(size: 11)).frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Open on your phone"))
            .accessibilityLabel(Text("Open on your phone"))
            .popover(isPresented: $showsQRCode, arrowEdge: .bottom) { PhoneQRCode(url: model.selectedPhoneURL) }
        }
        .foregroundStyle(.secondary)
    }

    private func responsive(_ device: String) {
        model.perform(CommandInvocation(.devResponsive, ["device": .string(device)]))
    }
}

/// The page's address for a phone on the same Wi-Fi, as a QR code to scan with the camera.
private struct PhoneQRCode: View {
    let url: URL?

    var body: some View {
        VStack(spacing: 10) {
            if let url, let image = Self.image(for: url.absoluteString) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 180, height: 180)
                    .accessibilityLabel(Text("QR code for \(url.absoluteString)"))
                Text(url.absoluteString).font(.system(size: 12).monospaced()).textSelection(.enabled)
                Text("Scan with your phone's camera on the same Wi-Fi. The dev server must listen on the network, not only on localhost.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: 220)
            } else {
                Text("Connect this Mac to Wi-Fi to open the page on your phone.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 220)
            }
        }
        .padding(16)
    }

    static func image(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let representation = NSCIImageRep(ciImage: output)
        let image = NSImage(size: representation.size)
        image.addRepresentation(representation)
        return image
    }
}
