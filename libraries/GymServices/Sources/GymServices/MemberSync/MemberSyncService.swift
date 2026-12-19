import Foundation
import GymModels
import ManiLogger

private let logger = AppLogger(category: .network)

/// Pushes a member to `gyms/{gymId}/members/{id}`. Not async on purpose: Firestore queues the write offline,
/// so saving a member never waits for the network, and a failed push never fails the local save.
public protocol MemberSyncing: Sendable {
    func push(_ member: Member)
}

public final class MemberSyncService: MemberSyncing {
    private let store: FirestoreStoring

    public init(store: FirestoreStoring = FirebaseFirestoreStore()) {
        self.store = store
    }

    public func push(_ member: Member) {
        var data: [String: Any] = [
            "id": member.id,
            "gymId": member.gymId,
            "name": member.name,
            "phone": member.phone,
            "joinedOn": member.joinedOn,
            "billingCycle": member.billingCycle.rawValue,
            "fee": [
                "cardio": member.fee.cardio,
                "strength": member.fee.strength,
                "personal": member.fee.personal
            ] as [String: Any],
            "status": member.status.rawValue,
            "createdAt": member.createdAt,
            "updatedTimestamp": member.updatedAt,
            "isDeleted": member.isDeleted
        ]
        if let planId = member.planId { data["planId"] = planId }
        if let notes = member.notes { data["notes"] = notes }
        if let deletedAt = member.deletedAt { data["deletedAt"] = deletedAt }
        do {
            try store.setData(data, path: "\(String.gyms)/\(member.gymId)/members/\(member.id)", merge: true)
        } catch {
            logger.error("Pushing member \(member.id) failed: \(error.localizedDescription)")
        }
    }
}

/// Used when Firebase isn't configured, and in tests.
public final class NoOpMemberSync: MemberSyncing {
    public init() {}

    public func push(_ member: Member) {}
}
