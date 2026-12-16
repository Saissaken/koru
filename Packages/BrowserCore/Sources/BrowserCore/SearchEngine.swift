import Foundation

public struct SearchEngine: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// Base address, for example `https://www.google.com/search`.
    public var baseURL: String
    public var queryParameter: String

    public init(id: String, name: String, baseURL: String, queryParameter: String = "q") {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.queryParameter = queryParameter
    }

    public func url(for query: String) -> URL? {
        guard var components = URLComponents(string: baseURL) else { return nil }
        components.queryItems = [URLQueryItem(name: queryParameter, value: query)]
        // "+" is a space in query strings: encode it so "c++" survives.
        let encoded = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedQuery = encoded
        return components.url
    }

    public static let google = SearchEngine(id: "google", name: "Google", baseURL: "https://www.google.com/search")
    public static let duckDuckGo = SearchEngine(id: "duckduckgo", name: "DuckDuckGo", baseURL: "https://duckduckgo.com/")
    public static let builtIn: [SearchEngine] = [.google, .duckDuckGo]
}
