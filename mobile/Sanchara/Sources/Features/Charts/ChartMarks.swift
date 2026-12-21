import SwiftUI

/// Something a chart says about one planet beyond where it is.
///
/// On the diagram a mark is text in the slot the retrograde R has always used,
/// at a label's top trailing corner, or (vargottama) a thin rule under the
/// label. Own sign and combust are never drawn; they are written in words in
/// the planet table and the house sheet.
enum ChartMark: String, CaseIterable, Sendable {
    case retrograde, exalted, debilitated, own, vargottama, combust, moved

    /// What goes in the superscript slot, or nil when the mark is not a superscript.
    var symbol: String? {
        switch self {
        case .retrograde: "R"
        case .exalted: "↑"
        case .debilitated: "↓"
        case .moved: "→"
        case .own, .vargottama, .combust: nil
        }
    }

    /// The symbol as drawn: the R follows the app's language (it is "व" in
    /// Hindi), as the chart's R always has; the arrows are the same everywhere.
    var drawnSymbol: String? {
        self == .retrograde ? L10n.string("R") : symbol
    }

    /// Vargottama is a rule under the label, the label's own width.
    var underlines: Bool { self == .vargottama }

    /// Own sign and combust are words in the table, not marks on the diagram.
    var onChart: Bool { self != .own && self != .combust }

    var tint: Color { self == .debilitated ? Theme.ember : Theme.accent }

    /// The string catalogue key for what the mark means.
    var meaningKey: String {
        switch self {
        case .retrograde: "Retrograde"
        case .exalted: "Exalted"
        case .debilitated: "Debilitated"
        case .own: "In its own sign"
        case .vargottama: "Same sign as the birth chart"
        case .combust: "Too close to the Sun"
        case .moved: "Changes house"
        }
    }

    /// The meaning in the app's language.
    var meaning: String {
        L10n.string(LocalizedStringResource(String.LocalizationValue(meaningKey)))
    }

    /// The order marks share the superscript slot in: the arrow, then R.
    static let superscriptOrder: [ChartMark] = [.exalted, .debilitated, .moved, .retrograde]

    /// The order "How to read this chart" lists them in.
    static let keyOrder: [ChartMark] = [.retrograde, .exalted, .debilitated, .moved, .vargottama]
}

/// The marks each planet carries in one chart, keyed by English planet name.
/// A planet with no marks has no entry.
enum ChartMarks {
    /// Rahu and Ketu move backward always, so the server never calls them
    /// retrograde, and neither does the chart.
    private static func retrograde(_ name: String, _ flag: Bool) -> Bool {
        flag && name != "Rahu" && name != "Ketu"
    }

    /// The birth chart: dignity and combustion from `derived`, retrograde from
    /// the planet itself. `moolatrikona` is a stretch of a planet's own sign and
    /// reads as own.
    static func birth(_ chart: NatalChart) -> [String: [ChartMark]] {
        var marks: [String: [ChartMark]] = [:]
        for planet in chart.planets {
            var list: [ChartMark] = []
            if retrograde(planet.name, planet.retrograde) { list.append(.retrograde) }
            if let d = chart.derived?.planet(named: planet.name) {
                list += dignity(d.dignity)
                if d.combust { list.append(.combust) }
            }
            if !list.isEmpty { marks[planet.name] = list }
        }
        return marks
    }

    static func varga(_ varga: VargaChart) -> [String: [ChartMark]] {
        var marks: [String: [ChartMark]] = [:]
        for planet in varga.planets {
            var list: [ChartMark] = []
            if retrograde(planet.name, planet.retrograde) { list.append(.retrograde) }
            list += dignity(planet.dignity)
            if planet.vargottama { list.append(.vargottama) }
            if !list.isEmpty { marks[planet.name] = list }
        }
        return marks
    }

    static func chalit(_ chalit: Chalit) -> [String: [ChartMark]] {
        var marks: [String: [ChartMark]] = [:]
        for planet in chalit.planets where planet.moved {
            marks[planet.name] = [.moved]
        }
        return marks
    }

    private static func dignity(_ dignity: String?) -> [ChartMark] {
        switch dignity {
        case "exalted": [.exalted]
        case "debilitated": [.debilitated]
        case "own", "moolatrikona": [.own]
        default: []
        }
    }
}
