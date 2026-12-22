//
//  SearchView.swift
//  Trop
//
//  Created by 686udjie on 03/07/2026.
//

import SwiftUI

struct SearchView: View {
    let onExitSearch: () -> Void
    @Environment(SettingsStore.self) private var settings
    @State private var viewModel = SearchViewModel()
    @ObservedObject private var router = AppRouter.shared
    @FocusState private var fieldFocused: Bool

    @State private var pendingRoute: DetailRoute?
    @State private var showRecognizer = false
    @State private var offlineOnly = false
    @ObservedObject private var downloadManager = DownloadManager.shared

    init(onExitSearch: @escaping () -> Void = {}) {
        self.onExitSearch = onExitSearch
    }

    var body: some View {
        NavigationStack(path: $router.searchPath) {
            VStack(spacing: 0) {
                searchTopBar

                content
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .themedBackground()
            .toolbar(.hidden, for: .navigationBar)
            .simultaneousGesture(searchBackSwipeGesture)
            .detailRouteDestinations()
            .sheet(isPresented: $showRecognizer) {
                SongRecognizerSheet { query in
                    viewModel.fieldText = query
                    submit(nil)
                }
            }
            .onChange(of: downloadManager.isOffline) { _, isOffline in
                if isOffline {
                    offlineOnly = true
                }
            }
            .onChange(of: pendingRoute) { _, route in
                if let route {
                    router.searchPath.append(route)
                    pendingRoute = nil
                }
            }
            .onAppear {
                if downloadManager.isOffline {
                    offlineOnly = true
                }
                viewModel.loadSearchHistory()
                focusIfSearchTab()
            }
            .onChange(of: router.selectedTabIndex) { _, _ in
                focusIfSearchTab()
            }
            .task(id: viewModel.results.count) {
                let urls = viewModel.results
                    .flatMap(\.items)
                    .compactMap(\.thumbnailUrl)
                    .compactMap(URL.init)
                await ImagePreloader.shared.preload(urls)
            }
        }
    }

    // MARK: - Top bar

    /// Search field + sort menu pinned above the filter chips.
    private var searchTopBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(settings.accentColor)
                TextField("Search", text: $viewModel.fieldText)
                    .focused($fieldFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { submit(nil) }
                if !viewModel.fieldText.isEmpty {
                    Button {
                        viewModel.fieldText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .tropCapsuleSurface(interactive: true)

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    offlineOnly.toggle()
                }
            } label: {
                Group {
                    if offlineOnly {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(settings.accentColor))
                    } else {
                        Image(systemName: "arrow.down.circle")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .tropCapsuleSurface(interactive: true)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Offline only search")

            Button {
                showRecognizer = true
            } label: {
                Image(systemName: "waveform")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .tropCapsuleSurface(interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Recognize song")

            if !offlineOnly {
                sortMenu
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var sortMenu: some View {
        Menu {
            ForEach(SearchSort.allCases, id: \.self) { option in
                Button {
                    viewModel.sort = option
                } label: {
                    if viewModel.sort == option {
                        Label(LocalizedStringKey(option.title), systemImage: "checkmark")
                    } else {
                        Text(LocalizedStringKey(option.title))
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .tropCapsuleSurface(interactive: true)
        }
        .accessibilityLabel("Sort results")
    }

    /// Focuses the field (raising the keyboard) whenever the Search tab
    /// becomes active.
    private func focusIfSearchTab() {
        if AppRouter.shared.selectedTabIndex == 3,
           viewModel.phase == .idle,
           viewModel.submittedQuery.isEmpty {
            fieldFocused = true
        }
    }

    /// Keeps the tab-level back gesture available while the search field has
    /// focus. The keyboard otherwise consumes the edge drag before the
    /// NavigationStack can pop its current result route.
    private var searchBackSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                let isHorizontal = abs(value.translation.width) > abs(value.translation.height)
                guard value.startLocation.x <= 28,
                      isHorizontal,
                      value.translation.width > 80 else { return }
                fieldFocused = false
                if !router.searchPath.isEmpty {
                    router.searchPath.removeLast()
                } else {
                    onExitSearch()
                }
            }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if offlineOnly {
            offlineSearchResultsView
        } else {
        switch viewModel.phase {
        case .idle:
            if !viewModel.suggestedItems.isEmpty || !viewModel.suggestions.isEmpty {
                suggestionsView
            } else if viewModel.searchHistory.isEmpty {
                noRecentSearchesView
            } else {
                searchHistoryView
            }
        case .loading:
            loadingView
        case .results:
            searchResultsList
        case .noResults:
            noResultsView
        case .failed:
            errorView(viewModel.error)
        }
        }
    }

    private var filteredOfflineSongs: [SongItem] {
        let query = viewModel.fieldText.trimmingCharacters(in: .whitespacesAndNewlines)
        let songs = downloadManager.tracks.map { SongItem(entity: $0) }
        guard !query.isEmpty else { return songs }
        return songs.filter { song in
            song.title.localizedCaseInsensitiveContains(query)
                || song.artists.map(\.name).joined(separator: ", ").localizedCaseInsensitiveContains(query)
                || (song.album?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    @ViewBuilder
    private var offlineSearchResultsView: some View {
        let matches = filteredOfflineSongs
        if matches.isEmpty {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 38))
                    .foregroundStyle(.secondary)
                Text(downloadManager.tracks.isEmpty ? "No downloaded songs" : "No offline matches")
                    .font(.headline)
                Text("Searching downloaded and imported local tracks.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 24)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    HStack {
                        Label("Offline Only (\(matches.count))", systemImage: "arrow.down.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(settings.accentColor)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 2)

                    ForEach(matches, id: \.videoId) { song in
                        SongRowView(
                            song: song,
                            onTap: { playOfflineSong(song, in: matches) }
                        )
                        .songBubbleCard(
                            isPlaying: NowPlaying.shared.videoId == song.videoId,
                            accent: settings.accentColor
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 100)
            }
            .miniPlayerTracksScroll()
        }
    }

    private func playOfflineSong(_ song: SongItem, in list: [SongItem]) {
        if let index = list.firstIndex(where: { $0.videoId == song.videoId }) {
            NowPlaying.shared.setQueue(list, startIndex: index)
        } else {
            NowPlaying.shared.setQueue([song], startIndex: 0)
        }
        NowPlaying.shared.update(with: song)
        Task {
            guard let localURL = await downloadManager.localURL(for: song.videoId) else { return }
            let artists = song.artists
            let displayArtist = artists.map(\.name).joined(separator: ", ")
            await PlayerController.shared.play(
                url: localURL.absoluteString,
                title: song.title,
                artist: displayArtist,
                videoId: song.videoId,
                duration: TimeInterval(song.duration),
                artists: artists
            )
            await MainActor.run {
                NowPlaying.shared.updateVideoAvailability(
                    videoId: song.videoId,
                    hasVideo: downloadManager.videoURL(for: song.videoId) != nil
                )
            }
        }
    }

    private var loadingView: some View {
        VStack {
            Spacer()
            ShimmerLoadingView()
            Spacer()
        }
    }

    // MARK: - Submission

    private func submit(_ text: String? = nil) {
        if let text {
            viewModel.fieldText = text
        }
        fieldFocused = false
        if let link = YouTubeLink(viewModel.fieldText) {
            open(link)
            return
        }
        viewModel.submit()
    }

    /// A pasted YouTube or YouTube Music link opens what it points at instead of being searched for
    private func open(_ link: YouTubeLink) {
        switch link {
        case .video(let id):
            PlaybackQueue.playLinkedSong(videoId: id, log: Log.searchView)
        case .playlist(let id):
            pendingRoute = .playlist(playlistId: id)
        case .album(let id) where id.hasPrefix("MPRE"):
            pendingRoute = .album(browseId: id)
        case .album(let id):
            // An OLAK5uy_ album playlist opens as the playlist it is
            pendingRoute = .playlist(playlistId: id)
        case .artist(let channelId):
            pendingRoute = .artist(browseId: channelId)
        }
    }

    /// Live suggestions: direct song/album/artist/playlist matches first,
    /// followed by text query suggestions below a subtle divider.
    private var suggestionsView: some View {
        let items = viewModel.suggestedItems
        let queries = viewModel.suggestions
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !items.isEmpty {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        suggestionItemRow(item)
                        if index < items.count - 1 {
                            Divider()
                                .padding(.leading, 70)
                        }
                    }
                }

                if !items.isEmpty && !queries.isEmpty {
                    Divider()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                }

                if !queries.isEmpty {
                    ForEach(Array(queries.enumerated()), id: \.offset) { index, suggestion in
                        Button {
                            submit(suggestion.query)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "magnifyingglass")
                                    .font(.subheadline)
                                    .foregroundStyle(settings.accentColor)
                                    .frame(width: 20)
                                Text(suggestion.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < queries.count - 1 {
                            Divider()
                                .padding(.leading, 46)
                        }
                    }
                }
            }
            .padding(.vertical, 6)
            .tropSurface(cornerRadius: 20)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.automatic)
        .miniPlayerTracksScroll()
    }

    private func suggestionItemRow(_ item: YTItem) -> some View {
        let isArtist: Bool = {
            if case .artist = item { return true }
            return false
        }()
        let isPlayable: Bool = {
            switch item {
            case .song, .episode: return true
            default: return false
            }
        }()

        return Button {
            fieldFocused = false
            viewModel.recordHistory(item.title)
            handleItemTap(item)
        } label: {
            HStack(spacing: 12) {
                Group {
                    if isArtist {
                        AsyncImageView(url: item.thumbnailUrl)
                            .frame(width: 44, height: 44)
                            .clipShape(Circle())
                    } else {
                        AsyncImageView(url: item.thumbnailUrl)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    let subtitle = suggestionSubtitle(for: item)
                    if !subtitle.isEmpty || item.isExplicit {
                        HStack(spacing: 4) {
                            if item.isExplicit {
                                ExplicitBadgeView()
                            }
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .lineLimit(1)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: isPlayable ? "play.fill" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func suggestionSubtitle(for item: YTItem) -> String {
        switch item {
        case .song(let s):
            let artist = s.artists.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
            let kind = s.isMusicVideo ? "Video" : "Song"
            return artist.isEmpty ? kind : "\(kind) • \(artist)"
        case .album(let a):
            let artist = a.artists.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
            return artist.isEmpty ? "Album" : "Album • \(artist)"
        case .artist:
            return "Artist"
        case .playlist(let p):
            if let author = p.author, !author.isEmpty {
                return "Playlist • \(author)"
            }
            return "Playlist"
        case .podcast(let p):
            if let author = p.author, !author.isEmpty {
                return "Podcast • \(author)"
            }
            return "Podcast"
        case .episode(let e):
            let artist = e.artists.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
            return artist.isEmpty ? "Episode" : "Episode • \(artist)"
        }
    }

    /// Clean text-only search history list inside a unified glass/translucent container.
    private var searchHistoryView: some View {
        let history = viewModel.searchHistory
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Recently searched")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") {
                        viewModel.clearSearchHistory()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(settings.accentColor)
                }
                .padding(.horizontal, 4)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(history.enumerated()), id: \.element.query) { index, entry in
                        HStack(spacing: 12) {
                            Button {
                                submit(entry.query)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                                        .font(.subheadline)
                                        .foregroundStyle(settings.accentColor)
                                        .frame(width: 20)
                                    Text(entry.query)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    viewModel.deleteSearchHistoryEntry(entry)
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(entry.query)")
                        }
                        .padding(.leading, 14)
                        .padding(.trailing, 8)
                        .contextMenu {
                            Button(role: .destructive) {
                                viewModel.deleteSearchHistoryEntry(entry)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }

                        if index < history.count - 1 {
                            Divider()
                                .padding(.leading, 46)
                        }
                    }
                }
                .padding(.vertical, 4)
                .tropSurface(cornerRadius: 20)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.automatic)
        .miniPlayerTracksScroll()
    }

    private var searchResultsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !viewModel.availableFilters.isEmpty {
                    filterChips
                }

                if let hero = viewModel.heroArtist {
                    artistHeroCard(hero, songs: viewModel.heroSongs)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }

                ForEach(viewModel.filteredResults) { section in
                    sectionHeader(section.title)

                    switch section.title {
                    case "Artists":
                        artistCarousel(items: section.items)
                    case "Albums":
                        albumCarousel(items: section.items)
                    default:
                        ForEach(section.items, id: \.id) { item in
                            YouTubeListItemView(item: item, onTap: {
                                handleItemTap(item)
                            }, onNavigate: { pendingRoute = $0 })
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.automatic)
        .miniPlayerTracksScroll()
    }

    /// Section title with chevron — taps drill into (or clear) the filter.
    private func sectionHeader(_ title: String) -> some View {
        Button {
            if viewModel.selectedSectionFilter == title {
                viewModel.selectedSectionFilter = nil
            } else {
                viewModel.selectedSectionFilter = title
                viewModel.isShowingLibrary = false
            }
        } label: {
            HStack(spacing: 4) {
                Text(LocalizedStringKey(title))
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.right")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    /// Artist-first hero: big circular artwork + name, then top songs.
    private func artistHeroCard(_ artist: ArtistItem, songs: [SongItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                router.searchPath.append(DetailRoute.artist(browseId: artist.browseId))
            } label: {
                HStack(spacing: 12) {
                    AsyncImageView(url: artist.thumbnailUrl)
                        .frame(width: 56, height: 56)
                        .clipShape(Circle())
                    Text(artist.name)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(settings.accentColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ForEach(songs, id: \.videoId) { song in
                let item = YTItem.song(song)
                YouTubeListItemView(item: item, onTap: {
                    handleItemTap(item)
                }, onNavigate: { pendingRoute = $0 })
            }
        }
        .tropSurface(cornerRadius: 18)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func artistCarousel(items: [YTItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(items, id: \.id) { item in
                    if case .artist(let artist) = item {
                        Button {
                            router.searchPath.append(DetailRoute.artist(browseId: artist.browseId))
                        } label: {
                            VStack(spacing: 8) {
                                AsyncImageView(url: artist.thumbnailUrl)
                                    .frame(width: 110, height: 110)
                                    .clipShape(Circle())
                                Text(artist.name)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .frame(width: 110)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private func albumCarousel(items: [YTItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(items, id: \.id) { item in
                    if case .album(let album) = item {
                        Button {
                            router.searchPath.append(DetailRoute.album(browseId: album.browseId))
                        } label: {
                            MediaGridCell(
                                thumbnailUrl: album.thumbnailUrl,
                                title: album.title,
                                subtitle: album.artists.map(\.name).joined(separator: ", "),
                                size: 140
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var filterChips: some View {
        FilterChipBar(
            items: ["All Results"] + viewModel.availableFilters,
            id: \.self,
            title: { $0 },
            isSelected: { filter in
                if filter == "All Results" {
                    return viewModel.selectedSectionFilter == nil && !viewModel.isShowingLibrary
                }
                return filter == "Library"
                    ? viewModel.isShowingLibrary
                    : viewModel.selectedSectionFilter == filter
            },
            onTap: { filter in
                if filter == "All Results" {
                    viewModel.selectedSectionFilter = nil
                    viewModel.isShowingLibrary = false
                } else if filter == "Library" {
                    let willShow = !viewModel.isShowingLibrary
                    viewModel.isShowingLibrary = willShow
                    viewModel.selectedSectionFilter = nil
                } else {
                    viewModel.selectedSectionFilter = filter
                    viewModel.isShowingLibrary = false
                }
            }
        )
    }

    private var noResultsView: some View {
        ContentUnavailableView(
            "No Results",
            systemImage: "magnifyingglass",
            description: Text("No results found for \"\(viewModel.submittedQuery)\"")
        )
    }

    private var noRecentSearchesView: some View {
        ContentUnavailableView(
            "No Recent Searches",
            systemImage: "magnifyingglass",
            description: Text("Your recent searches will appear here.")
        )
    }

    private func errorView(_ error: Error?) -> some View {
        ContentUnavailableView(
            "Search failed",
            systemImage: "exclamationmark.triangle",
            description: Text(error?.localizedDescription ?? "Something went wrong.")
        )
    }

    private func handleItemTap(_ item: YTItem) {
        YTItemRouter.route(
            item,
            playSong: { PlaybackQueue.playSingleWithRadio($0, log: Log.searchView) },
            appendRoute: { router.searchPath.append($0) }
        )
    }
}
