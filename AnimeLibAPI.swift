import Foundation

final class AnimeLibAPI {
    static let shared = AnimeLibAPI()
    private let baseURL = URL(string: "https://api.cdnlibs.org/api/anime")!
    private init() {}

    func search(_ query: String) async throws -> [AnimeSearchResult] {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "site_id[]", value: "5")
        ]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue("5", forHTTPHeaderField: "Site-Id")
        request.setValue("https://v5.animelib.org/", forHTTPHeaderField: "Referer")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await AuthManager.shared.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("Mozilla/5.0 AniWave-iOS/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.badResponse
        }
        let root = try JSONSerialization.jsonObject(with: data)
        let rows = Self.findRows(in: root)
        return rows.compactMap { row in
            let id = Self.string(row["id"]) ?? Self.string(row["slug"])
            let title = Self.string(row["rus_name"]) ?? Self.string(row["name"]) ?? Self.string(row["eng_name"])
            guard let id, let title, !title.isEmpty else { return nil }
            let count = Self.int(row["episodes_count"]) ?? Self.int(row["episodes_count_total"]) ?? 0
            return AnimeSearchResult(id: id, title: title, totalEpisodes: count)
        }
    }

    private static func findRows(in value: Any) -> [[String: Any]] {
        if let array = value as? [[String: Any]] { return array }
        if let dict = value as? [String: Any] {
            for key in ["data", "items", "results"] {
                if let nested = dict[key] {
                    let found = findRows(in: nested)
                    if !found.isEmpty { return found }
                }
            }
        }
        return []
    }

    private static func string(_ value: Any?) -> String? {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }
    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? String { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    enum APIError: LocalizedError {
        case badResponse
        var errorDescription: String? { "AnimeLib API вернул ошибку. Попробуй позже." }
    }
}
