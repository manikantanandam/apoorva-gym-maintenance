import Foundation

/// The signed-in Firebase account, as far as the app needs to know.
public struct AuthAccount: Sendable, Equatable {
    public let uid: String
    public let email: String?
    public let isEmailVerified: Bool

    public init(uid: String, email: String?, isEmailVerified: Bool) {
        self.uid = uid
        self.email = email
        self.isEmailVerified = isEmailVerified
    }
}
