import Foundation
import Observation
import os

/// The language the app's own words are shown in: English, Hindi or Gujarati.
///
/// One setting drives it, the person's language chip in Profile, which is also
/// the language readings are written in (`ReadingLanguage`). Hindi shows the
/// app in Hindi, Gujarati in Gujarati, and English and "Sanskrit terms" both
/// show it in English. Until someone has chosen, the app follows the language
/// iOS gives it (Settings › Astrya › Language, or the device's own), when that
/// is Hindi or Gujarati.
///
/// The switch is live. `RootView` puts `locale` into the environment, which is
/// what `Text("…")` looks its catalog entry up with, and `L10n.string` reads
/// `code` while a view's body runs, so Observation redraws every view that
/// built a string from it. Nothing waits for a relaunch.
///
/// Compiled into the widget extension too. The extension cannot read the
/// app's own defaults, so the app mirrors the code into the App Group and the
/// widget reads it from there.
@Observable
final class AppLanguage {
    static let shared = AppLanguage()

    /// The languages the app's catalog is written in.
    static let supported = ["en", "hi", "gu"]

    /// Where the app leaves the code for the widget extension.
    static let mirrorKey = "ui.language"

    /// "en", "hi" or "gu".
    private(set) var code: String

    /// The phone's own locale (Settings › General › Language & Region), whose
    /// region decides how dates are written. Settable so tests can stand in
    /// for a phone set to another region.
    var device: Locale = .autoupdatingCurrent {
        didSet { forget() }
    }

    /// Counts region changes. `locale` reads it, so a change of region
    /// redraws every view that wrote a date, the same way a change of
    /// language does through `code`.
    private var regionChanges = 0

    /// What dates, numbers and catalog lookups use: the app's language with
    /// the phone's region. Hindi and Gujarati keep Western digits, so degrees,
    /// times and figures read the same as they do in the readings.
    ///
    /// Built once and kept, because every string lookup reads it. Kept behind
    /// a lock rather than on the main actor: the widget's timelines and the
    /// intents read it off the main thread.
    var locale: Locale {
        let code = code
        let device = device
        _ = regionChanges
        return kept.withLock { kept in
            if let kept, kept.code == code { return kept.locale }
            let made = builder(code, device)
            kept = (code, made)
            return made
        }
    }

    /// Makes the locale from a language and the phone's locale. Replaceable
    /// so tests can count how often it runs.
    @ObservationIgnored var builder: (String, Locale) -> Locale = { AppLanguage.locale(for: $0, device: $1) }

    @ObservationIgnored private let kept = OSAllocatedUnfairLock<(code: String, locale: Locale)?>(initialState: nil)

    init() {
        code = Self.stored()
        NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            self?.regionDidChange()
        }
    }

    /// Reads the choice again. The widget calls this before each timeline:
    /// its process can outlive a change made in the app, of language or of
    /// the phone's region.
    func reload() {
        forget()
        let current = Self.stored()
        if current != code { code = current }
    }

    private func forget() {
        kept.withLock { $0 = nil }
    }

    /// iOS does not restart the app when the region changes: drop the kept
    /// locale, redraw, and have the widgets write their dates again.
    private func regionDidChange() {
        forget()
        if Thread.isMainThread {
            regionChanges += 1
        } else {
            DispatchQueue.main.async { self.regionChanges += 1 }
        }
        if !Bundle.main.bundlePath.hasSuffix(".appex") {
            WidgetRefresh.reloadAll()
        }
    }

    /// The app's own choice, else the one it mirrored for the widget, else
    /// the language iOS offers this bundle.
    private static func stored() -> String {
        let chosen = code(forReading: UserDefaults.standard.string(forKey: readingKey))
            ?? UserDefaults(suiteName: ChartCache.appGroup)?.string(forKey: mirrorKey)
        return resolve(chosen: chosen, preferred: Bundle.main.preferredLocalizations)
    }

    /// Switches the app's language now, and tells iOS so that system strings
    /// and the next launch agree with it.
    func apply(code newCode: String) {
        let resolved = Self.resolve(chosen: newCode, preferred: [])
        code = resolved
        UserDefaults.standard.set([resolved], forKey: "AppleLanguages")
        UserDefaults(suiteName: ChartCache.appGroup)?.set(resolved, forKey: Self.mirrorKey)
    }

    // MARK: - Pure rules, kept separate so tests can check them

    /// The key `ReadingLanguage` is stored under in the app's defaults. Spelled
    /// out here because the widget extension does not compile ReadingLanguage.
    static let readingKey = "reading.language"

    /// A stored reading language's raw value to the UI language it implies.
    /// Nil when nothing has been chosen.
    static func code(forReading raw: String?) -> String? {
        switch raw {
        case "hindi": "hi"
        case "gujarati": "gu"
        case "english", "sanskrit": "en"
        default: nil
        }
    }

    /// A choice wins. Without one, the first preferred localization iOS
    /// offers the app, when it is one the catalog has; English otherwise.
    static func resolve(chosen: String?, preferred: [String]) -> String {
        if let chosen, let match = supportedCode(chosen) { return match }
        for language in preferred {
            if let match = supportedCode(language) { return match }
        }
        return "en"
    }

    /// The app's language written the way the phone's region writes dates:
    /// English on a phone set to India reads "18 December 2026", on one set
    /// to the United States "December 18, 2026". The words come from `code`;
    /// the order, separators, 12 or 24 hour clock and first weekday come from
    /// `device`. Always the Gregorian calendar and Western digits, whatever
    /// the phone uses. A phone with no region gets the language alone.
    static func locale(for code: String, device: Locale = .autoupdatingCurrent) -> Locale {
        guard let region = device.region else {
            return code == "en" ? Locale(identifier: "en") : Locale(identifier: "\(code)@numbers=latn")
        }
        var parts = Locale.Components(locale: device)
        parts.languageComponents = Locale.Language.Components(
            languageCode: Locale.LanguageCode(code), script: nil, region: region)
        parts.calendar = .gregorian
        parts.numberingSystem = Locale.NumberingSystem("latn")
        parts.hourCycle = device.hourCycle
        parts.firstDayOfWeek = device.firstDayOfWeek
        return Locale(components: parts)
    }

    /// "hi-IN", "gu_IN" and "hi" all mean Hindi or Gujarati; "en-GB" is English.
    private static func supportedCode(_ identifier: String) -> String? {
        let base = identifier.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init)
        guard let base, supported.contains(base) else { return nil }
        return base
    }
}

/// UI copy as a `String`, in the app's chosen language, for the places a `Text`
/// cannot go: component parameters, accessibility labels, alerts, errors kept
/// by stores, widget lines.
///
/// The parameter is a `LocalizedStringResource`, so the compiler extracts each
/// literal into `Localizable.xcstrings` the same way it does for `Text`, and
/// interpolations and plural variations work as they do there.
enum L10n {
    static func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = AppLanguage.shared.locale
        return String(localized: resource)
    }

    /// For formatters built by hand (`DateFormatter`, `.formatted(...)`), so
    /// month and weekday names follow the app rather than the device.
    static var locale: Locale { AppLanguage.shared.locale }

    /// "18 December 2026" or "December 18, 2026", by the phone's region.
    /// A template rather than `.long`, which adds an era ("AD") where the
    /// phone's own calendar is not the Gregorian one.
    static func longDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("dMMMMy")
        return formatter.string(from: date)
    }

    /// A date style in the app's locale and on its Gregorian calendar.
    /// `.locale(_:)` alone would keep the phone's calendar, which shows
    /// Buddhist years on a phone set to Thailand.
    static func dateStyle(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> Date.FormatStyle {
        let locale = locale
        return Date.FormatStyle(date: date, time: time, locale: locale, calendar: locale.calendar)
    }

    /// `style` with the app's locale and Gregorian calendar.
    static func dateStyle(_ style: Date.FormatStyle) -> Date.FormatStyle {
        let locale = locale
        var style = style
        style.locale = locale
        style.calendar = locale.calendar
        return style
    }

    /// "yesterday", "2 hours ago", in the app's locale and calendar.
    static func relativeStyle(presentation: Date.RelativeFormatStyle.Presentation) -> Date.RelativeFormatStyle {
        let locale = locale
        return Date.RelativeFormatStyle(presentation: presentation, locale: locale, calendar: locale.calendar)
    }
}
