import SwiftUI

/// A place the person has lived, newest first, from `/api/residence`.
struct HomePlace: Decodable, Identifiable, Hashable {
    let id: String
    let placeName: String
    let sinceYear: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case placeName = "place_name"
        case sinceYear = "since_year"
    }
}

extension SancharaAPI {
    private struct Residences: Decodable { let residences: [HomePlace] }

    /// Where they live now and before. Mirrors `GET /api/residence`.
    static func residences() async throws -> [HomePlace] {
        let req = try await request("api/residence", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(Residences.self, from: data).residences
    }

    /// A new current home. Mirrors `POST /api/residence`.
    static func saveResidence(_ place: GeoResult, sinceYear: Int?) async throws -> [HomePlace] {
        var req = try await request("api/residence", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["place_name": place.name, "lat": place.lat, "lng": place.lng, "timezone": place.timezone]
        if let sinceYear { body["since_year"] = sinceYear }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(Residences.self, from: data).residences
    }

    /// Removes one place. Mirrors `DELETE /api/residence?id=`.
    static func deleteResidence(id: String) async throws -> [HomePlace] {
        guard var components = URLComponents(
            url: AppConfig.apiBaseURL.appendingPathComponent("api/residence"),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.badURL }
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        guard let url = components.url else { throw APIError.badURL }
        var req = try await request("api/residence", method: "DELETE")
        req.url = url
        let (data, response) = try await URLSession.shared.data(for: req)
        try check(response, data)
        return try JSONDecoder().decode(Residences.self, from: data).residences
    }
}

/// "Where you live now": the city today's sky, muhurat and the reading times
/// are worked out for. The birth chart never moves. The native counterpart of
/// `components/HomePlacePicker.tsx`. Pushed from the profile's stack.
struct HomePlaceView: View {
    @State private var places: [HomePlace] = []
    @State private var query = ""
    @State private var results: [GeoResult] = []
    @State private var picked: GeoResult?
    @State private var year = ""
    @State private var isSearching = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Atmosphere(mood: .dusk)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(
                        eyebrow: L10n.string("Profile"),
                        title: L10n.string("Where you live now"),
                        blurb: L10n.string("Your chart stays where you were born. Today's sky, muhurat and the time of your daily readings are worked out for where you live. Only the city is kept."),
                        titleSize: 34
                    )

                    if let errorMessage { BrutNotice(text: errorMessage) }

                    Text(currentLine)
                        .font(.brutBody(15))
                        .foregroundStyle(Theme.fg)

                    search

                    SancharaField(
                        placeholder: L10n.string("Year (optional)"),
                        text: $year,
                        keyboard: .numberPad,
                        label: L10n.string("Living there since")
                    )

                    SancharaPrimaryButton(title: L10n.string("Save"), isLoading: isSaving) {
                        Task { await save() }
                    }
                    .disabled(picked == nil || isSaving)
                    .opacity(picked == nil ? 0.5 : 1)

                    history
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .tint(Theme.fg)
        .task { await load() }
        .onChange(of: query) { _, _ in scheduleSearch() }
    }

    private var currentLine: String {
        guard let now = places.first else { return L10n.string("Not set. Today is read at your birthplace.") }
        if let since = now.sinceYear {
            return String(format: L10n.string("Now: %@, since %@"), now.placeName, String(since))
        }
        return String(format: L10n.string("Now: %@"), now.placeName)
    }

    @ViewBuilder
    private var search: some View {
        VStack(alignment: .leading, spacing: 0) {
            SancharaField(placeholder: L10n.string("Search your city"), text: $query, label: L10n.string("City"))
            if let picked, picked.name == query {
                Text(picked.timezone)
                    .font(.brutMono(11))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
            }
            if isSearching {
                Text("Searching…")
                    .font(.brutMono(11))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 10)
            }
            ForEach(results) { result in
                Button {
                    picked = result
                    results = []
                    searchTask?.cancel()
                    query = result.name
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(result.name).font(.brutBody(15)).foregroundStyle(Theme.fg)
                        Text(result.timezone).font(.brutMono(11, weight: .medium)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                BrutDivider()
            }
        }
    }

    @ViewBuilder
    private var history: some View {
        if !places.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if places.count > 1 {
                    Text("Before that").eyebrow().padding(.bottom, 4)
                }
                BrutDivider()
                ForEach(Array(places.enumerated()), id: \.element.id) { index, place in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(place.placeName).font(.brutBody(15)).foregroundStyle(Theme.fg)
                            if index == 0 {
                                Text("Now").font(.brutMono(11)).foregroundStyle(Theme.muted)
                            } else if let since = place.sinceYear {
                                Text(String(since)).font(.brutMono(11)).foregroundStyle(Theme.muted)
                            }
                        }
                        Spacer(minLength: 8)
                        Button(L10n.string("Remove")) {
                            Task { await remove(place) }
                        }
                        .buttonStyle(BrutButtonStyle(kind: .quiet, fullWidth: false))
                        .frame(minHeight: 44)
                        .accessibilityLabel(String(format: L10n.string("Remove %@"), place.placeName))
                    }
                    .padding(.vertical, 6)
                    BrutDivider()
                }
            }
        }
    }

    private func load() async {
        do { places = try await SancharaAPI.residences() } catch { errorMessage = error.localizedDescription }
    }

    private func save() async {
        guard let picked else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            places = try await SancharaAPI.saveResidence(picked, sinceYear: Int(year))
            self.picked = nil
            query = ""
            year = ""
        } catch {
            errorMessage = L10n.string("Could not save where you live. Please try again.")
        }
    }

    private func remove(_ place: HomePlace) async {
        errorMessage = nil
        do { places = try await SancharaAPI.deleteResidence(id: place.id) } catch { errorMessage = error.localizedDescription }
    }

    /// Debounced, like the birthplace search, so a typed city is one request.
    private func scheduleSearch() {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if let picked, picked.name == query { return }
        picked = nil
        guard trimmed.count >= 2 else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let found = (try? await SancharaAPI.geocode(trimmed)) ?? []
            guard !Task.isCancelled else { return }
            results = found
            isSearching = false
        }
    }
}
