import SwiftUI
import WebKit

private enum AppTab: Hashable { case library, search, watch, folders, account }

struct ContentView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var tab: AppTab = .library

    var body: some View {
        TabView(selection: $tab) {
            LibraryView().tabItem { Label("Библиотека", systemImage: "books.vertical") }.tag(AppTab.library)
            SearchView().tabItem { Label("Поиск", systemImage: "magnifyingglass") }.tag(AppTab.search)
            AnimeLibBrowserView().tabItem { Label("Смотреть", systemImage: "play.rectangle") }.tag(AppTab.watch)
            FoldersView().tabItem { Label("Папки", systemImage: "folder") }.tag(AppTab.folders)
            AnimeLibAccountView().tabItem { Label("Аккаунт", systemImage: "person.crop.circle") }.tag(AppTab.account)
        }
        .tint(Color(red: 0.72, green: 0.48, blue: 1.0))
    }
}


// Открывает сам AnimeLib внутри приложения. Воспроизведение, дорожки и субтитры
// предоставляет сайт; AniWave не извлекает и не копирует видеопотоки.
private struct AnimeLibBrowserView: View {
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var isLoading = true
    @State private var reloadID = UUID()
    @State private var webView: WKWebView?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ZStack {
                    AnimeLibWebView(
                        webView: $webView,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward,
                        isLoading: $isLoading
                    )
                    if isLoading {
                        ProgressView("Загрузка AnimeLib…")
                            .padding(14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                HStack(spacing: 0) {
                    Button { webView?.goBack() } label: {
                        Image(systemName: "chevron.left").frame(maxWidth: .infinity)
                    }.disabled(!canGoBack)
                    Button { webView?.goForward() } label: {
                        Image(systemName: "chevron.right").frame(maxWidth: .infinity)
                    }.disabled(!canGoForward)
                    Button { webView?.reload() } label: {
                        Image(systemName: "arrow.clockwise").frame(maxWidth: .infinity)
                    }
                    Button {
                        webView?.load(URLRequest(url: URL(string: "https://v5.animelib.org/")!))
                    } label: {
                        Image(systemName: "house").frame(maxWidth: .infinity)
                    }
                }
                .font(.title3)
                .buttonStyle(.plain)
                .padding(.vertical, 12)
                .background(Color.black)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("AnimeLib")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

private struct AnimeLibWebView: UIViewRepresentable {
    @Binding var webView: WKWebView?
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var isLoading: Bool

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        self.webView = view
        view.load(URLRequest(url: URL(string: "https://v5.animelib.org/")!))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let parent: AnimeLibWebView
        init(_ parent: AnimeLibWebView) { self.parent = parent }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = true; self.updateNavigation(webView) }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = false; self.updateNavigation(webView) }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.parent.isLoading = false; self.updateNavigation(webView) }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.parent.isLoading = false; self.updateNavigation(webView) }
        }
        private func updateNavigation(_ view: WKWebView) {
            parent.canGoBack = view.canGoBack
            parent.canGoForward = view.canGoForward
        }
    }
}



// Авторизация выполняется на официальном сайте AnimeLib. Пароль приложение не читает.
private struct AnimeLibAccountView: View {
    @StateObject private var auth = AuthManager.shared
    @State private var webView: WKWebView?
    @State private var statusText = "Войди в аккаунт AnimeLib в окне ниже, затем нажми «Подключить аккаунт»."
    @State private var isSaving = false

    private let tokenExtractionScript = """
    (() => {
      const jwt = /(?:^|\\s|\\")((?:eyJ)[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+)(?:$|\\s|\\")/;
      const candidates = [];
      const scan = (value, key, depth) => {
        if (depth > 4 || value == null) return;
        if (typeof value === 'string') {
          const match = value.match(jwt);
          if (match) candidates.push({key: String(key || ''), token: match[1]});
          try { if (value.startsWith('{') || value.startsWith('[')) scan(JSON.parse(value), key, depth + 1); } catch (_) {}
        } else if (typeof value === 'object') {
          Object.keys(value).forEach(k => scan(value[k], k, depth + 1));
        }
      };
      for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i);
        scan(localStorage.getItem(key), key, 0);
      }
      candidates.sort((a,b) => (/auth|token|access/i.test(b.key) ? 1 : 0) - (/auth|token|access/i.test(a.key) ? 1 : 0));
      return candidates.length ? candidates[0].token : null;
    })();
    """

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: auth.isConnected ? "checkmark.shield.fill" : "person.crop.circle")
                        .font(.title2).foregroundStyle(auth.isConnected ? .green : .purple)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(auth.isConnected ? "AnimeLib подключён" : "Подключение AnimeLib").font(.headline)
                        Text(auth.isConnected ? "Токен хранится в Keychain iOS" : "Войди через официальный сайт ниже").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if auth.isConnected { Button("Выйти", role: .destructive) { auth.disconnect(); statusText = "Аккаунт отключён на этом устройстве." } }
                }
                .padding(12)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

                Text(statusText).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)

                AnimeLibLoginWebView(webView: $webView)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                Button {
                    guard let webView else { statusText = "Сайт ещё загружается."; return }
                    isSaving = true
                    webView.evaluateJavaScript(tokenExtractionScript) { result, error in
                        DispatchQueue.main.async {
                            isSaving = false
                            if let error { statusText = "Не удалось проверить вход: \(error.localizedDescription)"; return }
                            guard let token = result as? String, !token.isEmpty else {
                                statusText = "Токен не найден. Проверь, что ты вошёл в AnimeLib, и попробуй ещё раз."
                                return
                            }
                            do {
                                try auth.saveToken(token)
                                statusText = "Аккаунт AnimeLib подключён. Токен сохранён только на этом iPhone."
                            } catch { statusText = error.localizedDescription }
                        }
                    }
                } label: {
                    HStack { if isSaving { ProgressView().tint(.white) }; Text("Подключить аккаунт") }
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent).tint(.purple).disabled(isSaving)
            }
            .padding(12)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Аккаунт AnimeLib")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

private struct AnimeLibLoginWebView: UIViewRepresentable {
    @Binding var webView: WKWebView?
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.load(URLRequest(url: URL(string: "https://v5.animelib.org/")!))
        webView = view
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct EmptyStateView: View {
    let title: String
    let systemImage: String
    let message: String?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var selected: AnimeItem?
    @State private var filter = "Все"

    private var filtered: [AnimeItem] {
        switch filter {
        case "Смотрю": return store.anime.filter { !$0.isCompleted && !$0.watchedEpisodes.isEmpty }
        case "Не начато": return store.anime.filter { $0.watchedEpisodes.isEmpty }
        case "Завершено": return store.anime.filter { $0.isCompleted }
        default: return store.anime
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Picker("Фильтр", selection: $filter) {
                    ForEach(["Все", "Смотрю", "Не начато", "Завершено"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented).padding(.horizontal)
                if filtered.isEmpty {
                    EmptyStateView(title: "Пока пусто", systemImage: "books.vertical", message: "Найди аниме во вкладке «Поиск» и добавь его в библиотеку.")
                } else {
                    List {
                        ForEach(filtered) { item in
                            Button { selected = item } label: { AnimeRow(item: item) }
                                .listRowBackground(Color.white.opacity(0.035))
                                .swipeActions { Button(role: .destructive) { store.remove(item) } label: { Label("Удалить", systemImage: "trash") } }
                        }
                    }.listStyle(.plain)
                }
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("AniWave")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Text("\(store.anime.count) тайтлов").font(.caption).foregroundStyle(.secondary) } }
            .sheet(item: $selected) { item in AnimeDetailView(itemID: item.id) }
        }
    }
}

struct AnimeRow: View {
    let item: AnimeItem
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(item.title).font(.headline).foregroundStyle(.white).lineLimit(2)
            HStack(spacing: 10) {
                Text("\(item.watchedEpisodes.count) / \(item.totalEpisodes > 0 ? String(item.totalEpisodes) : "?") серий")
                if item.isCompleted { Text("Завершено").foregroundStyle(.green) }
                Spacer()
                Text(item.folders.sorted().joined(separator: ", ")).lineLimit(1)
            }.font(.caption).foregroundStyle(.secondary)
            if item.totalEpisodes > 0 {
                ProgressView(value: Double(item.watchedEpisodes.count), total: Double(item.totalEpisodes)).tint(.purple)
            }
        }.padding(.vertical, 5)
    }
}

struct SearchView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var query = ""
    @State private var results: [AnimeSearchResult] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Название аниме", text: $query).submitLabel(.search).onSubmit { Task { await runSearch() } }
                    if !query.isEmpty { Button { query = ""; results = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) } }
                }.padding(13).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13)).padding(.horizontal)
                if loading { ProgressView("Ищем в AnimeLib…").padding(.top, 30) }
                else if let error { EmptyStateView(title: "Не удалось выполнить поиск", systemImage: "wifi.exclamationmark", message: error) }
                else if results.isEmpty { EmptyStateView(title: "Найди аниме", systemImage: "magnifyingglass", message: "Поиск идёт по публичному каталогу AnimeLib. Авторизация пока не нужна.") }
                else {
                    List(results) { result in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(result.title).font(.headline)
                                Text(result.totalEpisodes > 0 ? "\(result.totalEpisodes) серий" : "Количество серий не указано").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if store.anime.contains(where: { $0.remoteID == result.id }) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Button { store.add(result) } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                                    .buttonStyle(.plain).foregroundStyle(.purple)
                            }
                        }.listRowBackground(Color.white.opacity(0.035))
                    }.listStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Поиск AnimeLib")
        }
    }

    private func runSearch() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        loading = true; error = nil; results = []
        defer { loading = false }
        do { results = try await AnimeLibAPI.shared.search(term) }
        catch { self.error = error.localizedDescription }
    }
}

struct AnimeDetailView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    let itemID: UUID
    @State private var showingFolders = false

    private var item: AnimeItem? { store.anime.first(where: { $0.id == itemID }) }

    var body: some View {
        NavigationStack {
            if let item {
                List {
                    Section("Прогресс") {
                        HStack {
                            Text("Просмотрено")
                            Spacer()
                            Text("\(item.watchedEpisodes.count) из \(item.totalEpisodes > 0 ? String(item.totalEpisodes) : "?")")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        if item.totalEpisodes > 0 {
                            ProgressView(value: Double(item.watchedEpisodes.count), total: Double(item.totalEpisodes)).tint(.purple)
                            Button("Отметить всё просмотренным") {
                                for n in 1...item.totalEpisodes where !item.watchedEpisodes.contains(n) { store.toggleEpisode(n, for: item) }
                            }
                        }
                    }
                    if item.totalEpisodes > 0 {
                        Section("Серии") {
                            ForEach(1...min(item.totalEpisodes, 300), id: \.self) { number in
                                Button { store.toggleEpisode(number, for: item) } label: {
                                    HStack {
                                        Text("Серия \(number)").foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: item.watchedEpisodes.contains(number) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(item.watchedEpisodes.contains(number) ? .green : .secondary)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    } else {
                        Section("Серии") { Text("Количество серий пока неизвестно. Оно появится, когда каталог вернёт эти данные.").foregroundStyle(.secondary) }
                    }
                    Section("Папки") {
                        ForEach(store.folders, id: \.self) { folder in
                            Toggle(folder, isOn: Binding(
                                get: { item.folders.contains(folder) },
                                set: { store.setFolder(folder, enabled: $0, for: item) }
                            ))
                        }
                    }
                }
                .navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Готово") { dismiss() } } }
            } else { EmptyStateView(title: "Аниме не найдено", systemImage: "questionmark", message: nil) }
        }
    }
}

struct FoldersView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var newFolder = ""
    @State private var selectedFolder: String?
    @State private var isFolderNavigationActive = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Название новой папки", text: $newFolder)
                        Button("Добавить") { store.addFolder(newFolder); newFolder = "" }.disabled(newFolder.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Мои папки") {
                    ForEach(store.folders, id: \.self) { folder in
                        Button { selectedFolder = folder; isFolderNavigationActive = true } label: {
                            HStack {
                                Label(folder, systemImage: "folder")
                                Spacer()
                                Text("\(store.items(in: folder).count)").foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }.foregroundStyle(.primary)
                        .swipeActions { Button(role: .destructive) { store.deleteFolder(folder) } label: { Label("Удалить", systemImage: "trash") } }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black.ignoresSafeArea())
            .navigationTitle("Папки")
            .navigationDestination(isPresented: $isFolderNavigationActive) {
                if let folder = selectedFolder { FolderContentsView(folder: folder) }
            }
        }
    }
}

struct FolderContentsView: View {
    @EnvironmentObject private var store: LibraryStore
    let folder: String
    @State private var selected: AnimeItem?
    var body: some View {
        List(store.items(in: folder)) { item in
            Button { selected = item } label: { AnimeRow(item: item) }.listRowBackground(Color.white.opacity(0.035))
        }
        .listStyle(.plain).navigationTitle(folder)
        .sheet(item: $selected) { item in AnimeDetailView(itemID: item.id) }
    }
}
