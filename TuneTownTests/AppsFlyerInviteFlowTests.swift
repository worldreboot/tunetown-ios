import XCTest
@testable import TuneTown

final class AppsFlyerInviteFlowTests: XCTestCase {
    private let pendingReferrerKey = "pending_referrer_id"
    private let primaryReferrerId = "11111111-1111-4111-8111-111111111111"
    private let fallbackReferrerId = "22222222-2222-4222-8222-222222222222"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: pendingReferrerKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: pendingReferrerKey)
        super.tearDown()
    }

    func testExtractReferrerIdUsesDeepLinkValueFirst() {
        let referrerId = AppsFlyerService.shared.extractReferrerId(from: [
            "deep_link_value": primaryReferrerId,
            "af_sub1": fallbackReferrerId
        ])

        XCTAssertEqual(referrerId, primaryReferrerId)
    }

    func testExtractReferrerIdFallsBackToAfSub1() {
        let referrerId = AppsFlyerService.shared.extractReferrerId(from: [
            "af_sub1": fallbackReferrerId
        ])

        XCTAssertEqual(referrerId, fallbackReferrerId)
    }

    func testExtractReferrerIdSupportsLegacyReferrerId() {
        let referrerId = AppsFlyerService.shared.extractReferrerId(from: [
            "referrerId": primaryReferrerId
        ])

        XCTAssertEqual(referrerId, primaryReferrerId)
    }

    func testExtractReferrerIdSupportsLegacyQueryStringValue() {
        let referrerId = AppsFlyerService.shared.extractReferrerId(from: [
            "deep_link_value": "invite?referrerId=\(primaryReferrerId)&source=sms"
        ])

        XCTAssertEqual(referrerId, primaryReferrerId)
    }

    func testExtractReferrerIdRejectsInvalidUuidValues() {
        let referrerId = AppsFlyerService.shared.extractReferrerId(from: [
            "deep_link_value": "not-a-user-id",
            "af_sub1": ""
        ])

        XCTAssertNil(referrerId)
    }

    func testOrganicConversionDoesNotStorePendingReferrer() {
        let processedReferrerId = AppsFlyerService.shared.processConversionAttribution([
            "af_status": "Organic",
            "deep_link_value": primaryReferrerId
        ], shouldLogEvent: false)

        XCTAssertNil(processedReferrerId)
        XCTAssertNil(UserDefaults.standard.string(forKey: pendingReferrerKey))
    }

    func testNonOrganicInviteConversionStoresPendingReferrer() {
        let processedReferrerId = AppsFlyerService.shared.processConversionAttribution([
            "af_status": "Non-organic",
            "media_source": "af_app_invites",
            "campaign": "referral_2025",
            "deep_link_value": primaryReferrerId
        ], shouldLogEvent: false)

        XCTAssertEqual(processedReferrerId, primaryReferrerId)
        XCTAssertEqual(UserDefaults.standard.string(forKey: pendingReferrerKey), primaryReferrerId)
    }
}
