import Foundation
import SkipFuse
import Observation
import GymModels
import GymServices
import ManiLogger

private let logger = AppLogger(category: .auth)

public enum GymSetupState: Equatable {
    case loading
    /// Signed in, but the profile has no `assignedGymIds`.
    case needsGym
    case ready(gymIds: [String])
    case failed(String)
}

/// Decides whether a signed-in user can enter the app: they need at least one gym.
@MainActor
@Observable
public final class GymSetupViewModel {
    public private(set) var state: GymSetupState = .loading
    /// The active gym, loaded after sign-in.
    public private(set) var gym: Gym?
    /// Currency of the active gym; amounts everywhere are in this.
    public var currency: String { gym?.currency ?? "INR" }
    var gymName = ""
    var isWorking = false
    var errorMessage: String?

    private let gymService: GymServiceProtocol

    public init(gymService: GymServiceProtocol) {
        self.gymService = gymService
    }

    var canCreate: Bool {
        !gymName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    public func load(for account: AuthAccount) async {
        state = .loading
        do {
            let ids = try await gymService.assignedGymIds(for: account.uid)
            if let first = ids.first {
                gym = try? await gymService.fetchGym(id: first)
            }
            state = ids.isEmpty ? .needsGym : .ready(gymIds: ids)
        } catch {
            logger.error("Loading gyms for \(account.uid) failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    func createGym(for account: AuthAccount) {
        guard canCreate else { return }
        let name = gymName.trimmingCharacters(in: .whitespaces)
        errorMessage = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let gym = try await gymService.createGym(name: name, owner: account)
                gymName = ""
                self.gym = gym
                state = .ready(gymIds: [gym.id])
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Saves edited details. Returns true on success so the form can close.
    func updateGym(name: String, currency: String, phone: String, address: String) async -> Bool {
        guard var updated = gym else { return false }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Enter the gym's name."
            return false
        }
        updated.name = trimmedName
        updated.currency = currency
        updated.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.updatedTimestamp = Date().timeIntervalSince1970
        errorMessage = nil
        do {
            try await gymService.updateGym(updated)
            gym = updated
            return true
        } catch {
            logger.error("Updating gym failed: \(error.localizedDescription)")
            errorMessage = "Could not save the gym."
            return false
        }
    }
}
