import Foundation
import GymModels
import SkipSQLPlus

public protocol PaymentStorageProtocol: Sendable {
    /// Payments of `gymId` that are not deleted, newest first.
    func getPayments(gymId: String) async throws -> [Payment]
    /// Payments of one member that are not deleted, newest first.
    func getPayments(memberId: String) async throws -> [Payment]
    func getPayment(id: String) async throws -> Payment?
    func savePayment(_ payment: Payment) async throws
    /// Soft delete: sets `deletedAt` so a later sync can propagate it.
    func markAsDeleted(id: String) async throws
}

public final actor PaymentLocalStorage: PaymentStorageProtocol {
    private let database: GymDatabase
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (Payment) -> Void)?
    /// Deletes wait for Firestore first (see `saveDeletion`). Nil keeps them local.
    private let remoteWrite: (@Sendable (Payment) async -> RemoteWriteResult)?

    public init(database: GymDatabase, onSave: (@Sendable (Payment) -> Void)? = nil, remoteWrite: (@Sendable (Payment) async -> RemoteWriteResult)? = nil) {
        self.database = database
        self.onSave = onSave
        self.remoteWrite = remoteWrite
    }

    public func getPayments(gymId: String) async throws -> [Payment] {
        let payments: [Payment] = try await database.withContext { context in
            try context.fetchAll(Payment.self, where: Payment.gymIdCol.equals(SQLValue(gymId)))
        }
        return payments.filter { !$0.isDeleted }.sorted { $0.paidOn > $1.paidOn }
    }

    public func getPayments(memberId: String) async throws -> [Payment] {
        let payments: [Payment] = try await database.withContext { context in
            try context.fetchAll(Payment.self, where: Payment.memberIdCol.equals(SQLValue(memberId)))
        }
        return payments.filter { !$0.isDeleted }.sorted { $0.paidOn > $1.paidOn }
    }

    public func getPayment(id: String) async throws -> Payment? {
        try await database.withContext { context in
            try context.fetch(Payment.self, primaryKeys: [.text(id)])
        }
    }

    public func savePayment(_ payment: Payment) async throws {
        _ = try await database.withContext { context in
            try context.save(payment)
        }
        onSave?(payment)
    }

    public func markAsDeleted(id: String) async throws {
        guard var payment = try await getPayment(id: id) else { return }
        let now = Date().timeIntervalSince1970
        payment.deletedAt = now
        payment.updatedAt = now
        try await saveDeletion(payment)
    }

    /// Firestore first, then the local copy: a delete the server refuses changes nothing here, and one it accepts (or
    /// holds for when we're back online) is applied locally without a second push.
    private func saveDeletion(_ payment: Payment) async throws {
        guard let remoteWrite else { return try await savePayment(payment) }
        if case .rejected(let message) = await remoteWrite(payment) { throw RemoteWriteError.rejected(message) }
        _ = try await database.withContext { context in
            try context.save(payment)
        }
    }
}
