import Foundation

/// A single analytics parameter value. A closed `Sendable` type (not `Any`), so call sites never see the provider's SDK types.
public enum AnalyticsParameterValue: Sendable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
}

/// A provider-neutral analytics event. Events never carry member names, phone numbers or amounts (docs/04).
public struct AnalyticsEvent: Sendable {
    public let name: String
    public let parameters: [String: AnalyticsParameterValue]

    public init(name: String, parameters: [String: AnalyticsParameterValue] = [:]) {
        self.name = name
        self.parameters = parameters
    }
}

public extension AnalyticsEvent {
    /// `method`: password or google. `isNewAccount` is true on a first sign-in.
    static func signIn(method: String, isNewAccount: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "sign_in_method", parameters: ["method": .string(method), "is_new": .bool(isNewAccount)])
    }

    /// The main thread was unresponsive for `durationMs` (iOS only; Android reports ANRs itself).
    static func appHang(durationMs: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "app_hang", parameters: ["duration_ms": .int(durationMs)])
    }

    static let memberAdded = AnalyticsEvent(name: "member_added")

    /// `mode`: cash, upi, and so on. `months` is how many monthly payments were saved at once. The amount is never sent.
    static func paymentRecorded(mode: String, months: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "payment_recorded", parameters: ["mode": .string(mode), "months": .int(months)])
    }

    /// `channel`: whatsapp or sms.
    static func reminderSent(channel: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "reminder_sent", parameters: ["channel": .string(channel)])
    }

    /// `report`: revenue or dues.
    static func reportViewed(report: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "report_viewed", parameters: ["report": .string(report)])
    }

    static func syncCompleted(durationMs: Int, changedCount: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "sync_completed", parameters: ["duration_ms": .int(durationMs), "changed_count": .int(changedCount)])
    }

    /// `collection` is the Firestore collection name, e.g. "members".
    static func syncFailed(collection: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "sync_failed", parameters: ["collection": .string(collection)])
    }
}

public protocol AnalyticsServicing: Sendable {
    func log(_ event: AnalyticsEvent)
    func setUserProperty(_ value: String?, forName name: String)
    func setUserId(_ id: String?)
    func setAnalyticsCollectionEnabled(_ enabled: Bool)
}

public extension AnalyticsServicing {
    func logScreenView(_ screenName: String) {
        log(AnalyticsEvent(name: "screen_view", parameters: ["screen_name": .string(screenName)]))
    }
}
