import Foundation

/// Something a profile can still be asked for.
enum ProfileItem: String, CaseIterable, Sendable {
    case photo
}

/// What a profile is missing. A missing birth time is not counted: that has
/// its own accuracy card.
struct ProfileCompleteness: Equatable {
    let missing: [ProfileItem]

    /// Nil details means nothing is missing, so nothing shows before the
    /// profile has loaded.
    init(details: BirthProfileDetails?) {
        guard let details else {
            missing = []
            return
        }
        missing = (details.avatarUrl ?? "").isEmpty ? [.photo] : []
    }

    var isComplete: Bool { missing.isEmpty }
}

/// When to say the profile is incomplete. Same rule as the web.
enum ProfilePrompt {
    static let snoozeDays = 14
    static let maxDismissals = 2
    static let dismissalsKey = "profile.prompt.dismissals"
    static let lastDismissedKey = "profile.prompt.lastDismissed"

    static func showsOnToday(_ completeness: ProfileCompleteness, dismissals: Int, lastDismissed: Date?, now: Date) -> Bool {
        if completeness.isComplete { return false }
        if dismissals >= maxDismissals { return false }
        guard dismissals > 0, let lastDismissed else { return true }
        return now.timeIntervalSince(lastDismissed) >= TimeInterval(snoozeDays * 24 * 60 * 60)
    }

    static func recordDismissal(now: Date, defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: dismissalsKey) + 1, forKey: dismissalsKey)
        defaults.set(now, forKey: lastDismissedKey)
    }
}

/// The full-screen "Choose your picture" step for an account that has none.
/// It builds on `ProfileCompleteness`: whoever that says is missing a photo
/// is asked here, unless the server would refuse the save (no first or last
/// name, or it already refused one from this device), which is a job for the
/// profile editor. The smaller card on Today
/// stays as the reminder for whoever the step leaves out or puts off.
enum PicturePrompt {
    /// Never while the profile is loading, never signed out, never with a
    /// picture or without names, never before the time-known flag is merged
    /// from the chart (a save sends it back), and once finished (saved, or
    /// "Continue for now") not again in this launch.
    static func shows(
        isSignedIn: Bool, profileLoaded: Bool, hasPicture: Bool, hasNames: Bool,
        timeFlag: ProfileStore.TimeFlag, finishedThisLaunch: Bool
    ) -> Bool {
        isSignedIn && profileLoaded && !hasPicture && hasNames && timeFlag == .merged && !finishedThisLaunch
    }

    static func needsPicture(_ details: BirthProfileDetails?) -> Bool {
        !ProfileCompleteness(details: details).isComplete
    }

    static func hasNames(_ details: BirthProfileDetails) -> Bool {
        !details.firstName.trimmingCharacters(in: .whitespaces).isEmpty
            && !details.lastName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// How long a person the step covers looks at the loading screen for the
    /// chart's answer, at most, before going into the app.
    static let chartWait: TimeInterval = 8

    /// Waits for `work`, but no longer than `seconds`. `work` is not cancelled:
    /// it carries on and finishes in its own time.
    @MainActor
    @discardableResult
    static func waitUpTo(_ seconds: TimeInterval, for work: @escaping @MainActor () async -> Void) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            var resumed = false
            func resume(_ completed: Bool) {
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: completed)
            }
            Task { @MainActor in
                await work()
                resume(true)
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                resume(false)
            }
        }
    }

    /// The server refused the details themselves (400 or 422): saving again
    /// would be refused again, so the step cannot help this account. Any
    /// other answer may pass and is not remembered.
    static func isRefusal(_ error: Error) -> Bool {
        if case SancharaAPI.APIError.refused = error { return true }
        return false
    }

    enum SaveOutcome: Equatable {
        /// The reload completed and the profile has its picture.
        case stored
        /// The server said ok, the reload completed, and there is still no
        /// picture: the upload did not land. A failed save, not a success.
        case notStored
        /// The reload did not finish in time: the save is taken as done.
        case unknown
    }

    static func outcome(reloadCompleted: Bool, details: BirthProfileDetails?) -> SaveOutcome {
        guard reloadCompleted else { return .unknown }
        return needsPicture(details) ? .notStored : .stored
    }

    /// What `SignedInView` shows.
    enum Route: Equatable {
        case loading, intake, step, app
        case failed(String)
    }

    /// The one decision between "the step" and "the app". A person who has a
    /// picture never waits; one who has none waits (on the loading screen,
    /// never on the app) for the chart's flag, and goes into the app if the
    /// chart fails to load.
    static func route(
        state: ProfileStore.State, details: BirthProfileDetails?, timeFlag: ProfileStore.TimeFlag,
        finishedThisLaunch: Bool, waitedTooLong: Bool, refusedOnDevice: Bool = false
    ) -> Route {
        if refusedOnDevice, case .ready = state { return .app }
        switch state {
        case .loading: return .loading
        case .needsIntake: return .intake
        case .failed(let message): return .failed(message)
        case .ready:
            guard let details else { return .app }
            if shows(isSignedIn: true, profileLoaded: true, hasPicture: !needsPicture(details), hasNames: hasNames(details),
                     timeFlag: timeFlag, finishedThisLaunch: finishedThisLaunch) {
                return .step
            }
            let covered = needsPicture(details) && hasNames(details) && !finishedThisLaunch
            return covered && timeFlag == .pending && !waitedTooLong ? .loading : .app
        }
    }

    /// The sentence under a failed save. The server's own words when it
    /// answered with a refusal; the connection line for no connection, a
    /// timeout or a server fault.
    static func failureMessage(_ error: Error) -> String {
        switch error {
        case SancharaAPI.APIError.server(let body), SancharaAPI.APIError.refused(let body):
            PeopleAPI.serverMessage(Data(body.utf8))
        case SancharaAPI.APIError.unauthorized: SancharaAPI.APIError.unauthorized.localizedDescription
        default: L10n.string("Could not save your picture. Check your connection and try again.")
        }
    }
}

/// What this launch has already settled about the step, per account. Held
/// outside the view so that rebuilding `SignedInView` does not bring the step
/// back, and keyed by account so another person signing in is still asked.
///
/// The step belongs to launch. Once it was finished (saved, or "Continue for
/// now"), or once the app has been shown to the account, it is not shown
/// again until the next launch, whatever a later reload does to the flag, the
/// details or the chart.
@Observable
@MainActor
final class PicturePromptLaunch {
    static let shared = PicturePromptLaunch()
    private var finished: Set<String> = []
    private var shownApp: Set<String> = []

    /// True when the step must not show: finished, app already shown, or no
    /// account id to key it by.
    func isSettled(_ account: String) -> Bool {
        account.isEmpty || finished.contains(account) || shownApp.contains(account)
    }
    func finish(_ account: String) { finished.insert(account) }
    /// Called when the app's screen appears, never from a view's `body`.
    func appShown(_ account: String) { if !account.isEmpty { shownApp.insert(account) } }
}

/// Which accounts the server has refused a picture save for, kept on the
/// device so the step does not ask them again on later launches.
protocol PictureRefusalMemory {
    func contains(_ account: String) -> Bool
    func insert(_ account: String)
}

struct UserDefaultsPictureRefusals: PictureRefusalMemory {
    static let key = "picture.step.refused"
    var defaults: UserDefaults = .standard
    func contains(_ account: String) -> Bool { (defaults.stringArray(forKey: Self.key) ?? []).contains(account) }
    func insert(_ account: String) {
        var ids = Set(defaults.stringArray(forKey: Self.key) ?? [])
        ids.insert(account)
        defaults.set(Array(ids).sorted(), forKey: Self.key)
    }
}
