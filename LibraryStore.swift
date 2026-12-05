import Foundation
import Combine

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var anime: [AnimeItem] = []
    @Published private(set) var folders: [String] = ["Смотрю", "Запланировано", "Просмотрено"]
    private let animeKey = "aniwave.local.anime.v1"
    private let foldersKey = "aniwave.local.folders.v1"

    init() { load() }

    func add(_ result: AnimeSearchResult) {
        guard !anime.contains(where: { $0.remoteID == result.id }) else { return }
        anime.insert(AnimeItem(remoteID: result.id, title: result.title,
                               totalEpisodes: result.totalEpisodes), at: 0)
        save()
    }

    func remove(_ item: AnimeItem) {
        anime.removeAll { $0.id == item.id }
        save()
    }

    func toggleEpisode(_ number: Int, for item: AnimeItem) {
        guard let index = anime.firstIndex(where: { $0.id == item.id }) else { return }
        if anime[index].watchedEpisodes.contains(number) {
            anime[index].watchedEpisodes.remove(number)
        } else {
            anime[index].watchedEpisodes.insert(number)
        }
        save()
    }

    func setFolder(_ folder: String, enabled: Bool, for item: AnimeItem) {
        guard let index = anime.firstIndex(where: { $0.id == item.id }) else { return }
        if enabled { anime[index].folders.insert(folder) }
        else { anime[index].folders.remove(folder) }
        save()
    }

    func addFolder(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !folders.contains(clean) else { return }
        folders.append(clean)
        save()
    }

    func deleteFolder(_ name: String) {
        folders.removeAll { $0 == name }
        for index in anime.indices { anime[index].folders.remove(name) }
        save()
    }

    func items(in folder: String?) -> [AnimeItem] {
        guard let folder else { return anime }
        return anime.filter { $0.folders.contains(folder) }
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: animeKey),
           let decoded = try? JSONDecoder().decode([AnimeItem].self, from: data) { anime = decoded }
        if let data = defaults.data(forKey: foldersKey),
           let decoded = try? JSONDecoder().decode([String].self, from: data) { folders = decoded }
    }

    private func save() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(anime) { UserDefaults.standard.set(data, forKey: animeKey) }
        if let data = try? encoder.encode(folders) { UserDefaults.standard.set(data, forKey: foldersKey) }
    }
}
