import BrowserCore
import UniformTypeIdentifiers
import WebKit

/// The open panel shows only the files a page's file input accepts (`accept="image/*,.pdf"`),
/// like Safari. WKOpenPanelParameters has no public property for it, so the types are read by
/// selector, the ones Safari uses, and skipped when this WebKit doesn't have them: then every file
/// shows, as before.
extension PageController {
    static func acceptedTypes(of parameters: WKOpenPanelParameters) -> [UTType]? {
        let kinds = FileAcceptFilter.kinds(
            mimeTypes: strings(parameters, "_acceptedMIMETypes"),
            fileExtensions: strings(parameters, "_acceptedFileExtensions")
        )
        guard let kinds else { return nil }
        var types: [UTType] = []
        for kind in kinds {
            // One type Koru can't name and the filter could hide the file you want: show them all.
            guard let type = contentType(for: kind) else { return nil }
            types.append(type)
        }
        return types
    }

    private static func contentType(for kind: FileAcceptFilter.Kind) -> UTType? {
        switch kind {
        case .anyOf("image"): .image
        case .anyOf("audio"): .audio
        case .anyOf("video"): .audiovisualContent
        case .anyOf: nil
        case .mimeType(let type): UTType(mimeType: type)
        case .fileExtension(let name): UTType(filenameExtension: name)
        }
    }

    private static func strings(_ parameters: WKOpenPanelParameters, _ name: String) -> [String] {
        let selector = NSSelectorFromString(name)
        guard parameters.responds(to: selector) else { return [] }
        return parameters.perform(selector)?.takeUnretainedValue() as? [String] ?? []
    }
}
