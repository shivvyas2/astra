import Foundation

/// Which chart: the one list the Charts tab, the picker and the ask-about
/// action all read from.
enum ChartID: Hashable, Sendable {
    case birth, moon, sun
    case varga(String)
    case sarva
    case bhinna(String)
    case sudarshan, chalit, transit, dasha
}

/// What a person is told about one chart.
struct ChartEntry: Sendable {
    let id: ChartID
    /// English text, and the key in the string catalogue. For a Bhinna chart
    /// this is the planet's English name.
    let titleKey: String
    /// The classical name. Not translated.
    let traditional: String
    let aboutKey: String
    let needsBirthTime: Bool
    let canAsk: Bool

    var title: String {
        if case .bhinna(let planet) = id {
            return ChartPlanet.name(english: planet, in: .followingLanguage)
        }
        return Self.localised(titleKey)
    }

    var about: String { Self.localised(aboutKey) }

    private static func localised(_ key: String) -> String {
        L10n.string(LocalizedStringResource(String.LocalizationValue(key)))
    }
}

enum ChartCatalogue {
    static let main: [ChartID] = [.birth, .moon, .varga("D9")]

    static let divisional = ["D2", "D3", "D4", "D7", "D10", "D12", "D16", "D20", "D24", "D27", "D30", "D40", "D45", "D60"]

    enum ExploreRow: Hashable { case divisional, chart(ChartID) }

    static let explore: [ExploreRow] = [
        .divisional, .chart(.sarva), .chart(.sudarshan), .chart(.chalit),
        .chart(.sun), .chart(.transit), .chart(.dasha),
    ]

    /// Charts that failed the independent reference check. Empty: all passed.
    static var withheld: Set<ChartID> = []

    private static let vargas: [String: (title: String, about: String)] = [
        "D2": ("Hora", "Wealth, and how it comes."),
        "D3": ("Drekkana", "Siblings, and courage."),
        "D4": ("Chaturthamsa", "Home and property."),
        "D7": ("Saptamsa", "Children."),
        "D9": ("Navamsa", "Marriage, the partner, and the inner strength of each planet."),
        "D10": ("Dasamsa", "Career and standing."),
        "D12": ("Dwadasamsa", "Parents."),
        "D16": ("Shodasamsa", "Vehicles and comforts."),
        "D20": ("Vimsamsa", "Spiritual practice."),
        "D24": ("Chaturvimsamsa", "Education."),
        "D27": ("Saptavimsamsa", "Strengths and weaknesses."),
        "D30": ("Trimsamsa", "Difficulties."),
        "D40": ("Khavedamsa", "The mother's line."),
        "D45": ("Akshavedamsa", "The father's line."),
        "D60": ("Shashtiamsa", "The past behind the present."),
    ]

    static func entry(_ id: ChartID) -> ChartEntry {
        func make(_ title: String, _ traditional: String, _ about: String,
                  time: Bool, ask: Bool) -> ChartEntry {
            ChartEntry(id: id, titleKey: title, traditional: traditional, aboutKey: about,
                       needsBirthTime: time, canAsk: ask)
        }
        switch id {
        case .birth:
            return make("Birth chart", "Lagna, D1",
                        "The sky at your birth, counted from the sign that was rising.", time: true, ask: true)
        case .moon:
            return make("Moon chart", "Chandra lagna",
                        "The same sky counted from your Moon: how life feels from the inside.", time: false, ask: true)
        case .sun:
            return make("Sun chart", "Surya lagna",
                        "The same sky counted from your Sun: your standing and vitality.", time: false, ask: false)
        case .varga(let code):
            let words = vargas[code] ?? (code, code)
            return make(words.title, code, words.about, time: true, ask: true)
        case .sarva:
            return make("Ashtakavarga", "Sarvashtakavarga",
                        "Points each sign earns from all the planets. More points, more support.", time: true, ask: true)
        case .bhinna(let planet):
            return make(planet, "Bhinnashtakavarga",
                        "The points one planet gives each sign.", time: true, ask: true)
        case .sudarshan:
            return make("Sudarshan Chakra", "Sudarshana",
                        "Each house read three ways at once: from the Lagna, the Moon and the Sun.", time: true, ask: false)
        case .chalit:
            return make("Bhava Chalit", "Bhava Chalit",
                        "Houses measured from the exact rising degree, so a planet near an edge can change house.", time: true, ask: false)
        case .transit:
            return make("Transits on any date", "Gochara",
                        "Where the planets are on a chosen day, laid over your birth chart.", time: false, ask: false)
        case .dasha:
            return make("Dasha timeline", "Vimshottari",
                        "Your life in planetary periods.", time: false, ask: true)
        }
    }

    enum Availability: Equatable { case open, needsBirthTime, needsConnection, withheld }

    static func availability(_ id: ChartID, timeKnown: Bool, hasSet: Bool) -> Availability {
        if withheld.contains(id) { return .withheld }
        if entry(id).needsBirthTime && !timeKnown { return .needsBirthTime }
        if needsSet(id) && !hasSet { return .needsConnection }
        return .open
    }

    /// The charts only the server's chart set can draw.
    private static func needsSet(_ id: ChartID) -> Bool {
        switch id {
        case .varga, .sarva, .bhinna, .chalit: true
        default: false
        }
    }
}
