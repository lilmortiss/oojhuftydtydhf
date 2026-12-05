import Foundation

struct AnimeItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var remoteID: String
    var title: String
    var totalEpisodes: Int
    var watchedEpisodes: Set<Int> = []
    var folders: Set<String> = []
    var addedAt: Date = Date()

    var isCompleted: Bool {
        totalEpisodes > 0 && watchedEpisodes.count >= totalEpisodes
    }
}

struct AnimeSearchResult: Identifiable, Hashable {
    let id: String
    let title: String
    let totalEpisodes: Int
}
