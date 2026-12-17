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
    public static let brave = SearchEngine(id: "brave", name: "Brave Search", baseURL: "https://search.brave.com/search")
    /// Paid: without an account Kagi asks you to sign in.
    public static let kagi = SearchEngine(id: "kagi", name: "Kagi", baseURL: "https://kagi.com/search")
    public static let startpage = SearchEngine(id: "startpage", name: "Startpage", baseURL: "https://www.startpage.com/sp/search", queryParameter: "query")
    public static let ecosia = SearchEngine(id: "ecosia", name: "Ecosia", baseURL: "https://www.ecosia.org/search")
    public static let builtIn: [SearchEngine] = [.google, .duckDuckGo, .brave, .kagi, .startpage, .ecosia]
}
