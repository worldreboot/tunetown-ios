import Foundation
import AdSupport
import AppTrackingTransparency

/// Service for retrieving IDFA (Identifier for Advertisers)
/// Used for attribution tracking with services like AppsFlyer
class IDFAService {
    static let shared = IDFAService()
    
    private init() {}
    
    /// Request tracking authorization and get IDFA
    /// - Returns: The IDFA string, or nil if not available/authorized
    /// - Note: On iOS 14.5+, this will prompt the user for permission
    func requestIDFA() async -> String? {
        // Check if tracking authorization is available (iOS 14+)
        if #available(iOS 14, *) {
            // Request authorization from user
            let status = await ATTrackingManager.requestTrackingAuthorization()
            
            switch status {
            case .authorized:
                // User authorized tracking, get IDFA
                let idfa = ASIdentifierManager.shared().advertisingIdentifier
                
                // Check if IDFA is valid (not all zeros)
                if idfa.uuidString != "00000000-0000-0000-0000-000000000000" {
                    print("✅ [IDFAService] IDFA retrieved: \(idfa.uuidString)")
                    return idfa.uuidString
                } else {
                    print("⚠️ [IDFAService] IDFA is not available (all zeros)")
                    return nil
                }
                
            case .denied, .restricted:
                print("⚠️ [IDFAService] Tracking authorization denied or restricted")
                return nil
                
            case .notDetermined:
                print("⚠️ [IDFAService] Tracking authorization not determined")
                return nil
                
            @unknown default:
                print("⚠️ [IDFAService] Unknown tracking authorization status")
                return nil
            }
        } else {
            // iOS < 14: IDFA available without permission
            let idfa = ASIdentifierManager.shared().advertisingIdentifier
            
            if idfa.uuidString != "00000000-0000-0000-0000-000000000000" {
                print("✅ [IDFAService] IDFA retrieved (iOS < 14): \(idfa.uuidString)")
                return idfa.uuidString
            } else {
                print("⚠️ [IDFAService] IDFA is not available")
                return nil
            }
        }
    }
    
    /// Get IDFA without requesting authorization (if already authorized)
    /// - Returns: The IDFA string, or nil if not available/authorized
    func getIDFA() -> String? {
        if #available(iOS 14, *) {
            let status = ATTrackingManager.trackingAuthorizationStatus
            
            guard status == .authorized else {
                print("⚠️ [IDFAService] Tracking not authorized. Status: \(status.rawValue)")
                return nil
            }
        }
        
        let idfa = ASIdentifierManager.shared().advertisingIdentifier
        
        if idfa.uuidString != "00000000-0000-0000-0000-000000000000" {
            return idfa.uuidString
        }
        
        return nil
    }
    
    /// Get tracking authorization status
    /// - Returns: The current authorization status
    @available(iOS 14, *)
    func getTrackingAuthorizationStatus() -> ATTrackingManager.AuthorizationStatus {
        return ATTrackingManager.trackingAuthorizationStatus
    }
    
    /// Check if IDFA is available (not all zeros and tracking authorized)
    var isIDFAAvailable: Bool {
        return getIDFA() != nil
    }
}

