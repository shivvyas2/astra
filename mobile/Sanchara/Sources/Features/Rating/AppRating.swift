import Foundation

/// Asks for an App Store rating once, from the 10th launch on.
///
/// The asking itself is Apple's own rating sheet (`requestReview`): stars are
/// tapped in place, without leaving the app, and Apple decides whether it
/// actually appears (at most three times a year). App Review rejects custom
/// rating prompts and anything given in return for a rating, and the app is
/// never told whether someone rated, so nothing here depends on it.
enum AppRating {
    static let askFromLaunch = 10
    /// The listing's "Write a Review" page, for Profile's rate row.
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6805243295?action=write-review")!

    private static let launchesKey = "sanchara.rating.launches"
    private static let askedKey = "sanchara.rating.asked"

    static func shouldAsk(launches: Int, alreadyAsked: Bool) -> Bool {
        !alreadyAsked && launches >= askFromLaunch
    }

    /// Called once per launch, from the app's init.
    static func recordLaunch(in defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: launchesKey) + 1, forKey: launchesKey)
    }

    /// After the picture step (people updating from a version without
    /// pictures choose one at launch): the first main screen after it asks
    /// at once instead of waiting for the 10th launch. Still once ever.
    static func shouldAskAfterPicture(alreadyAsked: Bool) -> Bool {
        !alreadyAsked
    }

    /// True once, for the main screen that follows the picture step.
    static func takeTurnAfterPicture(in defaults: UserDefaults = .standard) -> Bool {
        let due = shouldAskAfterPicture(alreadyAsked: defaults.bool(forKey: askedKey))
        if due { defaults.set(true, forKey: askedKey) }
        return due
    }

    /// True once: the caller shows the rating sheet now. A launch that never
    /// reaches the main screen (signed out, intake) leaves it for the next one.
    static func takeTurnToAsk(in defaults: UserDefaults = .standard) -> Bool {
        let due = shouldAsk(launches: defaults.integer(forKey: launchesKey), alreadyAsked: defaults.bool(forKey: askedKey))
        if due { defaults.set(true, forKey: askedKey) }
        return due
    }
}
