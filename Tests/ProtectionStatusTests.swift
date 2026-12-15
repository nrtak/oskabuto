import XCTest
@testable import PrivacyGuardCore

final class ProtectionStatusTests: XCTestCase {
    func testReminderKeepsOpenCheckerAndPreventsDuplicateReviews() {
        XCTAssertEqual(ProtectionRoute.openingReview(from: []), [.review])
        for tool in [ProtectionRoute.quickCheck, .qr] {
            let path = ProtectionRoute.openingReview(from: [tool])
            XCTAssertEqual(path, [tool, .review])
            XCTAssertEqual(ProtectionRoute.openingReview(from: path), path)
            XCTAssertEqual(ProtectionRoute.openingReview(from: path + [.guided(.web)]), path)
        }
    }

    func testCallProtectionOnlyShowsVerifiedForEnabledReadableRulesWithoutOutstandingUpdates() {
        for directory in CallDirectoryState.allCases {
            for reload in CallDirectoryState.Reload.allCases {
                for readable in [true, false] {
                    for hasRules in [true, false] {
                        let status = directory.status(reload: reload, readable: readable, hasRules: hasRules)
                        let verified: Bool
                        if case .verified = status { verified = true } else { verified = false }
                        XCTAssertEqual(verified, directory == .enabled && reload == .idle && readable && hasRules,
                                       "\(directory), \(reload), readable \(readable), rules \(hasRules)")
                    }
                }
            }
        }
    }

    func testFailedRemovalStillNeedsRetryAfterLastRuleWasDeleted() {
        XCTAssertEqual(CallDirectoryState.enabled.status(reload: .retryNeeded, readable: true, hasRules: false),
                       .unverified("Retry loading your call rules"))
    }

    func testTurningDirectoryOffRemainsVisibleEvenIfNumbersCannotBeRead() {
        XCTAssertEqual(CallDirectoryState.disabled.status(reload: .idle, readable: false, hasRules: true),
                       .attention("Call Protection is off"))
    }
}
