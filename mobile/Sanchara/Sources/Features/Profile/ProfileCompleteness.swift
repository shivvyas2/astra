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
/// is asked here, and the smaller prompt on Today no longer applies to them.
enum PicturePrompt {
    /// Never while the profile is loading, never signed out, never when there
    /// is a picture, and once finished (saved, or "Continue for now") not
    /// again in this launch. The next launch starts unfinished.
    static func shows(isSignedIn: Bool, profileLoaded: Bool, hasPicture: Bool, finishedThisLaunch: Bool) -> Bool {
        isSignedIn && profileLoaded && !hasPicture && !finishedThisLaunch
    }

    static func needsPicture(_ details: BirthProfileDetails?) -> Bool {
        !ProfileCompleteness(details: details).isComplete
    }

    /// The form the step saves through: the saved details, unchanged, and the
    /// chosen picture. An account from before last names were required has
    /// none, and must not be stuck for it.
    @MainActor
    static func form(for details: BirthProfileDetails) -> IntakeStore {
        let form = IntakeStore()
        form.prefill(from: details)
        form.requiresLastName = !details.lastName.isEmpty
        return form
    }
}
